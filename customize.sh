#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# KernelSU Module Installer for Shennong AeroPulse v1.1

STATE_DIR="/data/adb/shennong_aeropulse"
BACKUP_DIR="$STATE_DIR/backup"

DEV=$(getprop ro.product.device)
PLAT=$(getprop ro.board.platform)

ui_print "=============================================="
ui_print "  Shennong AeroPulse v1.1 (定制能效脉冲调度)"
ui_print "=============================================="
ui_print "- 检测到机型: ${DEV:-unknown} | 平台: ${PLAT:-unknown}"

if [ "$DEV" != "shennong" ] && [ "$PLAT" != "pineapple" ]; then
    ui_print "! 提示: 当前设备并非小米 14 Pro (shennong / pineapple)"
    ui_print "! 模块仍会自适应 OPP 频点继续安装，请留意温控与频率表现"
fi

mkdir -p "$STATE_DIR" "$BACKUP_DIR"

# 备份原有外部调度（仅在非 AeroPulse 时备份）
if [ -f /data/powercfg.sh ] && ! grep -q "Shennong AeroPulse" /data/powercfg.sh 2>/dev/null; then
    cp -f /data/powercfg.sh "$BACKUP_DIR/powercfg.sh.bak"
    ui_print "- 已备份原有 /data/powercfg.sh"
fi
if [ -f /data/powercfg.json ] && ! grep -q "Shennong AeroPulse" /data/powercfg.json 2>/dev/null; then
    cp -f /data/powercfg.json "$BACKUP_DIR/powercfg.json.bak"
    ui_print "- 已备份原有 /data/powercfg.json"
fi

# 部署核心文件到 /data（零系统分区修改，临时 Root 绝对安全）
cp -f "$MODPATH/files/powercfg.json" /data/powercfg.json
cp -f "$MODPATH/files/powercfg.sh" /data/powercfg.sh
cp -f "$MODPATH/files/aeropulse_guard.sh" "$STATE_DIR/aeropulse_guard.sh"

chmod 0644 /data/powercfg.json
chmod 0755 /data/powercfg.sh "$STATE_DIR/aeropulse_guard.sh" "$MODPATH/service.sh" "$MODPATH/action.sh" "$MODPATH/uninstall.sh"
rm -f "$STATE_DIR/base_inited"

ui_print "- 核心调度脚本与软温控守护已部署完成！"
ui_print " "
ui_print ">>> 临时 Root 免重启立刻生效方式："
ui_print "  1. 直接在 KernelSU 模块页点击本模块的【操作/Action】按钮；"
ui_print "  2. 或打开 Scene -> 性能配置 -> 选择外部配置「Shennong AeroPulse」"
ui_print "     切换任意档位即可立即拉起全部优化，无需重启掉 Root！"
ui_print "=============================================="
