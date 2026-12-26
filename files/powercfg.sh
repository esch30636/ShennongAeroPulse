#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# ==============================================================================
# Shennong AeroPulse v1.1 (Custom Edition)
# Target: Xiaomi 14 Pro (shennong / Snapdragon 8 Gen 3 SM8650 / 1+3+2+2)
# v1.1 Key Upgrades:
#   1. Zero-lag HyperOS 2K Control Center pull-down:
#      - up_rate_limit_us=0 across ALL 4 clusters (instant burst, 0W idle cost)
#      - foreground & sf uclamp.latency_sensitive=1 and uclamp.max=max
#      - GPU burst ceiling raised to 590MHz (powersave) / 680MHz (balance) with
#        aggressive idle_timer (48~64ms) for 2K Gaussian Blur without idle waste
#   2. Ultra-low-power Focus + Audio (Airplane Mode + QQ Music):
#      - powersave top-app uclamp.min=0 + explicit rtg_boost_freq=0 on A720/X4
#        (fixes stale RTG boost sticky bug when switching down from performance!)
#      - WALT sched_min_task_util_for_boost/colocation cleanly separates light
#        continuous focus animations (stay on A520) from Control Center bursts
#   3. Real Racing 3 120fps cool pacing & GKD/DSHGO dual-accessibility headroom
# ==============================================================================

ACTION="$1"
STATE_DIR="/data/adb/shennong_aeropulse"
MODE_FILE="$STATE_DIR/current_mode"
INIT_FLAG="$STATE_DIR/base_inited"
GUARD_SCRIPT="$STATE_DIR/aeropulse_guard.sh"
GUARD_PID="$STATE_DIR/guard.pid"

mkdir -p "$STATE_DIR" 2>/dev/null

# 安全写入：绝不 chmod 0444 锁死，保留 mi_thermald 底层过热安全底线
w() {
    [ -e "$1" ] || return 0
    chmod 0644 "$1" 2>/dev/null
    echo "$2" > "$1" 2>/dev/null
}

# 将目标频点向下吸附到内核真实存在的 OPP 频点，杜绝无效频率或高压跳档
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

# 动态识别 SM8650 四丛集 (policy0=A520, policy5=A720-Mid, policy2=A720-High, policy7=X4)
P_LITTLE=""
P_BIG_LOW=""
P_BIG_HIGH=""
P_PRIME=""

detect_clusters() {
    local p f min_f=99999999 max_f=0
    local m1="" m1_f=0 m2="" m2_f=0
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
        if [ -z "$m1" ]; then
            m1="$p"; m1_f="$f"
        else
            m2="$p"; m2_f="$f"
        fi
    done
    if [ -n "$m2" ]; then
        if [ "$m1_f" -le "$m2_f" ]; then
            P_BIG_LOW="$m1"; P_BIG_HIGH="$m2"
        else
            P_BIG_LOW="$m2"; P_BIG_HIGH="$m1"
        fi
    else
        P_BIG_LOW="$m1"; P_BIG_HIGH="$m1"
    fi
}

# 配置单丛集频段与 WALT 调速器参数（v1.1 修复 rtg_k=0 时显式归零，杜绝残留粘滞升频）
tune_cluster() {
    local p="$1" min_k="$2" max_k="$3" hispeed_k="$4" hispeed_l="$5" up_us="$6" down_us="$7" pl_en="$8" rtg_k="$9"
    [ -n "$p" ] && [ -d "$p" ] || return 0
    local avail="$p/scaling_available_frequencies"
    local f_min f_max f_hi f_rtg
    f_min=$(snap_freq "$avail" "$min_k")
    f_max=$(snap_freq "$avail" "$max_k")
    f_hi=$(snap_freq "$avail" "$hispeed_k")

    w "$p/scaling_governor" "walt"
    w "$p/scaling_max_freq" "$f_max"
    w "$p/scaling_min_freq" "$f_min"
    w "$p/scaling_max_freq" "$f_max"

    if [ -d "$p/walt" ]; then
        w "$p/walt/hispeed_freq" "$f_hi"
        w "$p/walt/hispeed_load" "$hispeed_l"
        w "$p/walt/up_rate_limit_us" "$up_us"
        w "$p/walt/down_rate_limit_us" "$down_us"
        w "$p/walt/pl" "$pl_en"
        if [ -n "$rtg_k" ]; then
            if [ "$rtg_k" -gt 0 ]; then
                f_rtg=$(snap_freq "$avail" "$rtg_k")
                w "$p/walt/rtg_boost_freq" "$f_rtg"
            else
                w "$p/walt/rtg_boost_freq" "0"
            fi
        fi
    fi
}

# 自适应 2 段或 3 段 WALT 迁移阈值
set_walt_migrate() {
    local node="$1" v1="$2" v2="$3" v3="$4" cur=""
    [ -r "$node" ] || return 0
    read -r cur < "$node"
    set -- $cur
    case $# in
        3) w "$node" "$v1 $v2 $v3" ;;
        2) w "$node" "$v1 $v3" ;;
        1) w "$node" "$v1" ;;
    esac
}

# 配置 WALT 任务过滤门槛（区分持续轻动画与控制中心突发重渲染的关键开关）
tune_walt_filter() {
    local min_boost="$1" min_coloc="$2" grp_up="$3" grp_down="$4"
    w "/proc/sys/walt/sched_min_task_util_for_boost" "$min_boost"
    w "/proc/sys/walt/sched_min_task_util_for_colocation" "$min_coloc"
    w "/proc/sys/walt/sched_group_upmigrate" "$grp_up"
    w "/proc/sys/walt/sched_group_downmigrate" "$grp_down"
    w "/proc/sys/walt/sched_boost" "0"
}

# 配置 Adreno 750 GPU：留足 2K 实时高斯模糊瞬时天花板 + 激进 idle_timer 干完立刻深睡
tune_gpu() {
    local max_hz="$1" idle_ms="$2" no_nap="$3" bus_split="$4"
    local gdir="/sys/class/kgsl/kgsl-3d0"
    [ -d "$gdir" ] || return 0
    local avail="$gdir/devfreq/available_frequencies"
    [ -r "$avail" ] || avail="$gdir/gpu_available_frequencies"
    local f_max f_min
    f_max=$(snap_freq "$avail" "$max_hz")
    f_min=$(snap_freq "$avail" 0)

    w "$gdir/devfreq/governor" "msm-adreno-tz"
    w "$gdir/devfreq/min_freq" "$f_min"
    w "$gdir/devfreq/max_freq" "$f_max"
    w "$gdir/idle_timer" "$idle_ms"
    w "$gdir/force_no_nap" "$no_nap"
    w "$gdir/bus_split" "$bus_split"
    w "$gdir/force_clk_on" "0"
    w "$gdir/force_bus_on" "0"
    w "$gdir/force_rail_on" "0"
    w "$gdir/throttling" "1"
}

# 配置 UCLAMP：
# - 解除 foreground / top-app / sf 的 uclamp.max 误限位，并同时开启 latency_sensitive=1（根治控制中心下拉卡顿）
# - 严压 background 上限，压制电商后台偷跑；保留 system-background 给 GKD/DSHGO 无障碍秒响应
tune_uclamp() {
    local top_min="$1" fg_min="$2" bg_max="$3" sysbg_max="$4"
    w "/dev/cpuctl/top-app/cpu.uclamp.latency_sensitive" "1"
    w "/dev/cpuctl/top-app/cpu.uclamp.min" "$top_min"
    w "/dev/cpuctl/top-app/cpu.uclamp.max" "max"

    w "/dev/cpuctl/foreground/cpu.uclamp.latency_sensitive" "1"
    w "/dev/cpuctl/foreground/cpu.uclamp.min" "$fg_min"
    w "/dev/cpuctl/foreground/cpu.uclamp.max" "max"

    if [ -d "/dev/cpuctl/sf" ]; then
        w "/dev/cpuctl/sf/cpu.uclamp.latency_sensitive" "1"
        w "/dev/cpuctl/sf/cpu.uclamp.max" "max"
    fi

    w "/dev/cpuctl/background/cpu.uclamp.min" "0"
    w "/dev/cpuctl/background/cpu.uclamp.max" "$bg_max"
    w "/dev/cpuctl/system-background/cpu.uclamp.min" "0"
    w "/dev/cpuctl/system-background/cpu.uclamp.max" "$sysbg_max"
}

# 启动软温控闭环守护（防重复启动，完全脱离父进程 fd，避免阻塞 Scene/KSU）
ensure_guard() {
    [ -x "$GUARD_SCRIPT" ] || return 0
    if [ -r "$GUARD_PID" ]; then
        local oldpid=""
        read -r oldpid < "$GUARD_PID"
        if [ -n "$oldpid" ] && kill -0 "$oldpid" 2>/dev/null; then
            return 0
        fi
    fi
    if command -v setsid >/dev/null 2>&1; then
        setsid sh "$GUARD_SCRIPT" </dev/null >/dev/null 2>&1 &
    else
        nohup sh "$GUARD_SCRIPT" </dev/null >/dev/null 2>&1 &
    fi
}

# 基础内核低开销调优（支持临时 Root 免重启自动补齐）
init_base() {
    w "/proc/sys/kernel/sched_schedstats" "0"
    for blk in /sys/block/sd*; do
        w "$blk/queue/iostats" "0"
        w "$blk/queue/read_ahead_kb" "128"
    done
    w "/proc/sys/vm/swappiness" "60"
    w "/proc/sys/vm/vfs_cache_pressure" "80"
    w "/proc/sys/vm/page-cluster" "0"
    for c in 0 1 2 3 4 5 6 7; do
        w "/sys/devices/system/cpu/cpu$c/online" "1"
    done
    echo "1" > "$INIT_FLAG" 2>/dev/null
    ensure_guard
}

# 1. powersave：静谧专注档（Airplane Mode / QQ音乐 / ChatGPT / Gemini / 千问 / 微信 / 企微 / TG / 酷安 / 小黑盒）
#    - 轻载连续动画（Airplane Mode 倒计时/飞机微动效）与音频解码全落 A520，A720/X4 彻底深睡（uclamp.min=0 + rtg=0 + min_coloc=65）
#    - 下拉控制中心等突发 2K 高斯模糊直接触发 0ms 瞬时升频 + A720 2.0G + X4 2.05G + GPU 590MHz，干完 0~500us/48ms 瞬降深睡
apply_powersave() {
    #           policy         min     max      hispeed  hload up  down  pl rtg
    tune_cluster "$P_LITTLE"   300000  1500000  1248000  80    0   0     0  1056000
    tune_cluster "$P_BIG_LOW"  499200  1900800  1555200  78    0   500   1  0
    tune_cluster "$P_BIG_HIGH" 499200  2016000  1555200  80    0   500   1  0
    tune_cluster "$P_PRIME"    614400  2050000  1555200  84    0   0     1  0
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   72 82 90
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 60 70 80
    tune_walt_filter 45 65 95 80
    tune_gpu 590000000 48 0 1
    tune_uclamp "0" "0" "25" "45"
}

# 2. balance：灵动甜点档·默认（桌面 / QQ / 抖音 / B站 / 电商全家桶 / DSHGO 日常）
#    - 0ms 瞬时升频 + X4 轻度 rtg_boost + GPU 680MHz(64ms休眠)：控制中心下拉与信息流 120Hz 零卡顿，同时比 v1.0 降低空载底噪
apply_balance() {
    tune_cluster "$P_LITTLE"   300000  1650000  1344000  78    0   500   0  1248000
    tune_cluster "$P_BIG_LOW"  499200  2250000  1612800  75    0   1000  1  1555200
    tune_cluster "$P_BIG_HIGH" 499200  2400000  1728000  78    0   1000  1  1612800
    tune_cluster "$P_PRIME"    614400  2457600  1728000  82    0   500   1  1440000
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   66 78 88
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 54 66 76
    tune_walt_filter 25 35 85 70
    tune_gpu 680000000 64 0 1
    tune_uclamp "6" "0" "30" "50"
}

# 3. performance：赛道冰封稳帧档（《真实赛车3》120Hz 稳帧 & DSHGO 中重载沙箱）
apply_performance() {
    tune_cluster "$P_LITTLE"   300000  1680000  1344000  75    0   2000  1  1344000
    tune_cluster "$P_BIG_LOW"  499200  2260000  1728000  75    0   2500  1  1612800
    tune_cluster "$P_BIG_HIGH" 499200  2460000  1804800  78    0   2500  1  1728000
    tune_cluster "$P_PRIME"    614400  2560000  1900800  80    0   2000  1  1728000
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   60 72 82
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 48 60 70
    tune_walt_filter 15 20 75 60
    tune_gpu 680000000 80 0 1
    tune_uclamp "18" "0" "25" "45"
}

# 4. fast：全核脉冲档（DSHGO 本地 PRoot 编译/重任务、视频导出、重载 3D 游戏应急）
apply_fast() {
    tune_cluster "$P_LITTLE"   300000  2050000  1555200  72    0   4000  1  1440000
    tune_cluster "$P_BIG_LOW"  499200  2956800  2112000  72    0   4000  1  1900800
    tune_cluster "$P_BIG_HIGH" 499200  3148800  2265600  72    0   4000  1  1900800
    tune_cluster "$P_PRIME"    614400  3302400  2457600  76    0   3000  1  2112000
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   55 68 78
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 42 55 65
    tune_walt_filter 10 15 65 50
    tune_gpu 903000000 100 1 0
    tune_uclamp "30" "0" "20" "40"
}

detect_clusters

# 若临时 Root 下未重启直接由 Scene 触发切档，自动补做一次基础初始化与守护拉起
[ -f "$INIT_FLAG" ] || init_base

case "$ACTION" in
    init)
        init_base
        echo "balance" > "$MODE_FILE"
        apply_balance
        ;;
    powersave)
        echo "powersave" > "$MODE_FILE"
        apply_powersave
        ensure_guard
        ;;
    balance|auto|"")
        echo "balance" > "$MODE_FILE"
        apply_balance
        ensure_guard
        ;;
    performance)
        echo "performance" > "$MODE_FILE"
        apply_performance
        ensure_guard
        ;;
    fast|pedestal)
        echo "fast" > "$MODE_FILE"
        apply_fast
        ensure_guard
        ;;
    *)
        echo "balance" > "$MODE_FILE"
        apply_balance
        ensure_guard
        ;;
esac
exit 0
