#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# ==============================================================================
# Shennong AeroPulse Soft-Thermal Closed-Loop Guardian
# 息屏零唤醒休眠 + 亮屏 3 阶平滑温控（含 2.0°C 迟滞防抖，抢在 mi_thermald 之前稳压降温）
# ==============================================================================

STATE_DIR="/data/adb/shennong_aeropulse"
MODE_FILE="$STATE_DIR/current_mode"
GUARD_PID="$STATE_DIR/guard.pid"
ZONE_FILE="$STATE_DIR/thermal_zone"
TEMP_NODE="/sys/class/power_supply/battery/temp"

mkdir -p "$STATE_DIR" 2>/dev/null
echo $$ > "$GUARD_PID"
echo "0" > "$ZONE_FILE"

w() {
    [ -e "$1" ] || return 0
    chmod 0644 "$1" 2>/dev/null
    echo "$2" > "$1" 2>/dev/null
}

snap_freq() {
    local avail_file="$1" target="$2" freqs="" best="" lowest="" f
    [ -r "$avail_file" ] || { echo "$target"; return; }
    read -r freqs < "$avail_file"
    for f in $freqs; do
        if [ -z "$lowest" ] || [ "$f" -lt "$lowest" ]; then lowest="$f"; fi
        if [ "$f" -le "$target" ]; then
            if [ -z "$best" ] || [ "$f" -gt "$best" ]; then best="$f"; fi
        fi
    done
    if [ -n "$best" ]; then
        echo "$best"
    elif [ -n "$lowest" ]; then
        echo "$lowest"
    else
        echo "$target"
    fi
}

is_screen_on() {
    local b val found=0
    for b in /sys/class/backlight/*/brightness; do
        [ -r "$b" ] || continue
        found=1
        read -r val < "$b"
        [ "${val:-0}" -gt 0 ] && return 0
    done
    # 兜底：若机型未暴露 backlight 节点，默认按亮屏处理
    [ "$found" -eq 0 ] && return 0
    return 1
}

# 启动时一次性识别四丛集路径
P_LITTLE=""
P_BIG_LOW=""
P_BIG_HIGH=""
P_PRIME=""
min_f=99999999; max_f=0; m1=""; m1_f=0; m2=""; m2_f=0
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -r "$p/cpuinfo_max_freq" ] || continue
    read -r f < "$p/cpuinfo_max_freq"
    if [ "$f" -lt "$min_f" ]; then min_f="$f"; P_LITTLE="$p"; fi
    if [ "$f" -gt "$max_f" ]; then max_f="$f"; P_PRIME="$p"; fi
done
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -r "$p/cpuinfo_max_freq" ] || continue
    [ "$p" = "$P_LITTLE" ] && continue
    [ "$p" = "$P_PRIME" ] && continue
    read -r f < "$p/cpuinfo_max_freq"
    if [ -z "$m1" ]; then m1="$p"; m1_f="$f"; else m2="$p"; m2_f="$f"; fi
done
if [ -n "$m2" ]; then
    if [ "$m1_f" -le "$m2_f" ]; then P_BIG_LOW="$m1"; P_BIG_HIGH="$m2"; else P_BIG_LOW="$m2"; P_BIG_HIGH="$m1"; fi
else
    P_BIG_LOW="$m1"; P_BIG_HIGH="$m1"
fi

clamp_policy() {
    local p="$1" target="$2" cur_max=0 f_cap
    [ -n "$p" ] && [ -r "$p/scaling_max_freq" ] || return 0
    f_cap=$(snap_freq "$p/scaling_available_frequencies" "$target")
    read -r cur_max < "$p/scaling_max_freq"
    # 只向下温柔限幅，绝不突破当前 Scene 档位上限
    if [ "${cur_max:-0}" -gt "$f_cap" ]; then
        w "$p/scaling_max_freq" "$f_cap"
    fi
}

clamp_gpu() {
    local target="$1" gdir="/sys/class/kgsl/kgsl-3d0" cur_max=0 f_cap avail
    [ -d "$gdir" ] || return 0
    avail="$gdir/devfreq/available_frequencies"
    [ -r "$avail" ] || avail="$gdir/gpu_available_frequencies"
    f_cap=$(snap_freq "$avail" "$target")
    read -r cur_max < "$gdir/devfreq/max_freq" 2>/dev/null
    if [ "${cur_max:-0}" -gt "$f_cap" ]; then
        w "$gdir/devfreq/max_freq" "$f_cap"
    fi
}

THERMAL_ZONE=0

while true; do
    if ! is_screen_on; then
        sleep 15
        continue
    fi

    temp=300
    [ -r "$TEMP_NODE" ] && read -r temp < "$TEMP_NODE"

    # 2.0°C (20 单位) 迟滞状态机，避免临界点频繁震荡
    new_zone="$THERMAL_ZONE"
    case "$THERMAL_ZONE" in
        0)
            if [ "$temp" -ge 425 ]; then new_zone=3
            elif [ "$temp" -ge 405 ]; then new_zone=2
            elif [ "$temp" -ge 380 ]; then new_zone=1
            fi
            ;;
        1)
            if [ "$temp" -ge 425 ]; then new_zone=3
            elif [ "$temp" -ge 405 ]; then new_zone=2
            elif [ "$temp" -le 360 ]; then new_zone=0
            fi
            ;;
        2)
            if [ "$temp" -ge 425 ]; then new_zone=3
            elif [ "$temp" -le 385 ]; then new_zone=1
            fi
            ;;
        3)
            if [ "$temp" -le 405 ]; then new_zone=2
            fi
            ;;
    esac

    if [ "$new_zone" -ne "$THERMAL_ZONE" ]; then
        # 温度回落时无感恢复当前 Scene 档位
        if [ "$new_zone" -lt "$THERMAL_ZONE" ] && [ -r "$MODE_FILE" ]; then
            read -r cur_mode < "$MODE_FILE"
            sh /data/powercfg.sh "${cur_mode:-balance}" >/dev/null 2>&1
        fi
        THERMAL_ZONE="$new_zone"
        echo "$THERMAL_ZONE" > "$ZONE_FILE" 2>/dev/null
    fi

    case "$THERMAL_ZONE" in
        1)
            # 38.0°C+：温柔压下 X4 峰值与 GPU 顶部频点（无感降温）
            clamp_policy "$P_PRIME"    2250000
            clamp_gpu                  610000000
            ;;
        2)
            # 40.5°C+：稳守 A720 纯甜点，抢在小米暴力锁 60Hz 之前平顺控温
            clamp_policy "$P_BIG_LOW"  2150000
            clamp_policy "$P_BIG_HIGH" 2250000
            clamp_policy "$P_PRIME"    2000000
            clamp_gpu                  550000000
            ;;
        3)
            # 42.5°C+：主动退守安全档，与 mi_thermald 协同快速散热
            clamp_policy "$P_BIG_LOW"  1850000
            clamp_policy "$P_BIG_HIGH" 1900000
            clamp_policy "$P_PRIME"    1750000
            clamp_gpu                  442000000
            ;;
    esac

    sleep 4
done
