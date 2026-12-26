#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# KernelSU Manager【操作 / Action】按钮脚本：临时 Root 下免重启一键激活并输出实机诊断

STATE_DIR="/data/adb/shennong_aeropulse"
MODE_FILE="$STATE_DIR/current_mode"
GUARD_PID="$STATE_DIR/guard.pid"
ZONE_FILE="$STATE_DIR/thermal_zone"

echo "=============================================="
echo "  Shennong AeroPulse v1.1 即时激活与自检"
echo "=============================================="

# 立即执行 init（若尚未生效则激活；若已运行则重置至 balance 并校验守护进程）
sh /data/powercfg.sh init

cur_mode="unknown"
[ -r "$MODE_FILE" ] && read -r cur_mode < "$MODE_FILE"

guard_status="未运行"
if [ -r "$GUARD_PID" ]; then
    read -r gpid < "$GUARD_PID"
    [ -n "$gpid" ] && kill -0 "$gpid" 2>/dev/null && guard_status="运行中 (PID: $gpid)"
fi

temp_raw=0
[ -r /sys/class/power_supply/battery/temp ] && read -r temp_raw < /sys/class/power_supply/battery/temp
temp_c="$((temp_raw / 10)).$((temp_raw % 10))"

tzone="0"
[ -r "$ZONE_FILE" ] && read -r tzone < "$ZONE_FILE"

echo "- 当前激活档位: $cur_mode"
echo "- 软温控守护:   $guard_status (热区: Zone $tzone)"
echo "- 当前电池温度: ${temp_c}°C"
echo " "
echo "- SM8650 四丛集当前上限频率:"
for p in /sys/devices/system/cpu/cpufreq/policy*; do
    [ -r "$p/scaling_max_freq" ] || continue
    pname="${p##*/}"
    read -r cmax < "$p/scaling_max_freq"
    read -r hmax < "$p/cpuinfo_max_freq"
    echo "  $pname: $((cmax / 1000)) MHz / 硬件满血 $((hmax / 1000)) MHz"
done

if [ -r /sys/class/kgsl/kgsl-3d0/devfreq/max_freq ]; then
    read -r gmax < /sys/class/kgsl/kgsl-3d0/devfreq/max_freq
    echo "- Adreno 750 GPU 上限: $((gmax / 1000000)) MHz"
fi

echo "=============================================="
echo "提示: 请打开 Scene -> 性能配置 选择外部配置「Shennong AeroPulse」即可分应用自动切档。"
