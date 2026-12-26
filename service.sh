#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
# KernelSU 开机自动拉起（临时 Root 每次引导进入 Root 环境时自动初始化）

MODDIR="${0%/*}"
STATE_DIR="/data/adb/shennong_aeropulse"

while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2
done
# 等待 HyperOS perfd 与温控初始化完毕后再介入，避免节点被覆盖
sleep 12

# 若 /data/powercfg.sh 缺失则自动补回
[ -f /data/powercfg.json ] || cp -f "$MODDIR/files/powercfg.json" /data/powercfg.json
[ -f /data/powercfg.sh ] || cp -f "$MODDIR/files/powercfg.sh" /data/powercfg.sh
[ -f "$STATE_DIR/aeropulse_guard.sh" ] || {
    mkdir -p "$STATE_DIR"
    cp -f "$MODDIR/files/aeropulse_guard.sh" "$STATE_DIR/aeropulse_guard.sh"
}

chmod 0644 /data/powercfg.json 2>/dev/null
chmod 0755 /data/powercfg.sh "$STATE_DIR/aeropulse_guard.sh" 2>/dev/null
rm -f "$STATE_DIR/base_inited"

sh /data/powercfg.sh init
