#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# KernelSU 模块卸载清理脚本（零残留还原）

STATE_DIR="/data/adb/shennong_aeropulse"
BACKUP_DIR="$STATE_DIR/backup"
GUARD_PID="$STATE_DIR/guard.pid"

if [ -r "$GUARD_PID" ]; then
    read -r gpid < "$GUARD_PID"
    [ -n "$gpid" ] && kill "$gpid" 2>/dev/null
fi

rm -f /data/powercfg.sh /data/powercfg.json

# 若曾备份其他外部调度，自动恢复
[ -f "$BACKUP_DIR/powercfg.sh.bak" ] && cp -f "$BACKUP_DIR/powercfg.sh.bak" /data/powercfg.sh && chmod 0755 /data/powercfg.sh
[ -f "$BACKUP_DIR/powercfg.json.bak" ] && cp -f "$BACKUP_DIR/powercfg.json.bak" /data/powercfg.json && chmod 0644 /data/powercfg.json

rm -rf "$STATE_DIR"
