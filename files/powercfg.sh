#!/system/bin/sh
# ==============================================================================
# Shennong AeroPulse v1.0 (Custom Edition)
# Target: Xiaomi 14 Pro (shennong / Snapdragon 8 Gen 3 SM8650 / 1+3+2+2)
# Profile Focus:
#   - Daily / AI (ChatGPT, Gemini, Qwen) / IM / Music: ultra-cool sweet spot
#   - Shopping bloatware & Video feeds (Douyin, Bili): smooth 120Hz + tight bg cap
#   - Accessibility (GKD, DSHGO): responsive system-background + crisp A520
#   - Racing (Real Racing 3 120fps): steady single-thread pacing & cool GPU
#   - PRoot / Heavy burst (DSHGO local sandbox): full burst on demand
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

# 配置单丛集频段与 WALT 调速器参数
tune_cluster() {
    local p="$1" min_k="$2" max_k="$3" hispeed_k="$4" hispeed_l="$5" up_us="$6" down_us="$7" pl_en="$8" rtg_k="$9"
    [ -n "$p" ] && [ -d "$p" ] || return 0
    local avail="$p/scaling_available_frequencies"
    local f_min f_max f_hi f_rtg
    f_min=$(snap_freq "$avail" "$min_k")
    f_max=$(snap_freq "$avail" "$max_k")
    f_hi=$(snap_freq "$avail" "$hispeed_k")
    f_rtg=$(snap_freq "$avail" "$rtg_k")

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
        [ "$rtg_k" -gt 0 ] && w "$p/walt/rtg_boost_freq" "$f_rtg"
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

# 配置 Adreno 750 GPU 上限与自动休眠节能
tune_gpu() {
    local max_hz="$1"
    local gdir="/sys/class/kgsl/kgsl-3d0"
    [ -d "$gdir" ] || return 0
    local avail="$gdir/devfreq/available_frequencies"
    [ -r "$avail" ] || avail="$gdir/gpu_available_frequencies"
    local f_max
    f_max=$(snap_freq "$avail" "$max_hz")

    w "$gdir/devfreq/governor" "msm-adreno-tz"
    w "$gdir/devfreq/max_freq" "$f_max"
    w "$gdir/bus_split" "1"
    w "$gdir/force_clk_on" "0"
    w "$gdir/force_bus_on" "0"
    w "$gdir/force_rail_on" "0"
    w "$gdir/throttling" "1"
}

# 配置 UCLAMP：兼顾前台丝滑、GKD/DSHGO 无障碍响应、同时严压电商后台偷跑
tune_uclamp() {
    local top_min="$1" top_max="$2" fg_max="$3" bg_max="$4" sysbg_max="$5"
    w "/dev/cpuctl/top-app/cpu.uclamp.latency_sensitive" "1"
    w "/dev/cpuctl/top-app/cpu.uclamp.min" "$top_min"
    w "/dev/cpuctl/top-app/cpu.uclamp.max" "$top_max"
    w "/dev/cpuctl/foreground/cpu.uclamp.min" "0"
    w "/dev/cpuctl/foreground/cpu.uclamp.max" "$fg_max"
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
    # 针对 12G/16G 小米 14 Pro 优化内存回收，减少应用切换与 PRoot 沙箱抖动
    w "/proc/sys/vm/swappiness" "60"
    w "/proc/sys/vm/vfs_cache_pressure" "80"
    w "/proc/sys/vm/page-cluster" "0"
    # 确保 8 核全部在线
    for c in 0 1 2 3 4 5 6 7; do
        w "/sys/devices/system/cpu/cpu$c/online" "1"
    done
    echo "1" > "$INIT_FLAG" 2>/dev/null
    ensure_guard
}

# 1. powersave：静谧续航档（ChatGPT/Gemini/千问/微信/企微/TG/QQ音乐/小黑盒/酷安/超级小爱）
#    特点：120Hz 依然跟手，压掉 AI 流式输出误升频，system-background 保留 45% 给 GKD 秒跳广告
apply_powersave() {
    #           policy         min     max      hispeed  hload up   down  pl rtg
    tune_cluster "$P_LITTLE"   300000  1500000  1248000  88    500  500   0  1152000
    tune_cluster "$P_BIG_LOW"  499200  1750000  1344000  88    1000 500   1  1248000
    tune_cluster "$P_BIG_HIGH" 499200  1850000  1344000  90    1000 500   1  1248000
    tune_cluster "$P_PRIME"    614400  1800000  1344000  95    2000 500   0  0
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   80 88 96
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 68 76 86
    w "/proc/sys/walt/sched_boost" "0"
    tune_gpu 442000000
    tune_uclamp "6" "80" "65" "25" "45"
}

# 2. balance：灵动甜点档·默认（QQ/抖音/B站/淘宝/京东/拼多多/美团/闲鱼/淘宝闪购/DSHGO常规/桌面）
#    特点：A720 甜点扛起 120Hz 信息流与直播渲染，X4 锁 2.35G 拐点，后台严压 30%
apply_balance() {
    tune_cluster "$P_LITTLE"   300000  1650000  1344000  85    500  1000  0  1248000
    tune_cluster "$P_BIG_LOW"  499200  2250000  1612800  82    500  1000  1  1555200
    tune_cluster "$P_BIG_HIGH" 499200  2400000  1612800  84    500  1000  1  1555200
    tune_cluster "$P_PRIME"    614400  2360000  1728000  90    1000 500   1  0
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   70 82 92
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 56 68 80
    w "/proc/sys/walt/sched_boost" "0"
    tune_gpu 550000000
    tune_uclamp "10" "max" "80" "30" "50"
}

# 3. performance：赛道冰封稳帧档（专调《真实赛车3》120Hz 稳帧 & DSHGO 中重载沙箱）
#    特点：针对 RR3 重单核+中负载特性，X4 锁 2.55G 甜点 + GPU 680M，拉满 1% Low 稳帧且冰凉
apply_performance() {
    tune_cluster "$P_LITTLE"   300000  1680000  1344000  80    0    2000  1  1344000
    tune_cluster "$P_BIG_LOW"  499200  2260000  1728000  78    0    2500  1  1612800
    tune_cluster "$P_BIG_HIGH" 499200  2460000  1804800  80    0    2500  1  1728000
    tune_cluster "$P_PRIME"    614400  2560000  1900800  84    500  2000  1  1728000
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   62 74 84
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 50 62 72
    w "/proc/sys/walt/sched_boost" "0"
    tune_gpu 680000000
    tune_uclamp "18" "max" "85" "25" "45"
}

# 4. fast：全核脉冲档（DSHGO 本地 PRoot 编译/重任务、视频导出、其他重载 3D 游戏应急）
apply_fast() {
    tune_cluster "$P_LITTLE"   300000  2050000  1555200  75    0    4000  1  1440000
    tune_cluster "$P_BIG_LOW"  499200  2956800  2112000  75    0    4000  1  1900800
    tune_cluster "$P_BIG_HIGH" 499200  3148800  2265600  75    0    4000  1  1900800
    tune_cluster "$P_PRIME"    614400  3302400  2457600  80    0    3000  1  2112000
    set_walt_migrate "/proc/sys/walt/sched_upmigrate"   55 68 78
    set_walt_migrate "/proc/sys/walt/sched_downmigrate" 42 55 65
    w "/proc/sys/walt/sched_boost" "0"
    tune_gpu 903000000
    tune_uclamp "30" "max" "90" "20" "40"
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
