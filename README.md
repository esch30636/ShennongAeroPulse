# Shennong AeroPulse v1.0

专为 **小米 14 Pro（`shennong` / 骁龙 8 Gen 3 `SM8650`）** 打造的 **KernelSU + Scene + LSPosed** 四丛集能效脉冲调度与软温控闭环模块。

> 面向 **临时 Root（KernelSU）** 深度优化：**零系统分区修改**、全量 `/data` 与 KSU 模块化托管、支持 KernelSU **【操作 / Action】免重启一键激活**，普通重启即 100% 回归原厂状态。

---

## 核心特性

1. **SM8650 四丛集自动识别 + 真实 OPP 频点向下吸附**
   - 自动探测 `policy0 (A520)`、`policy5 (A720-Mid)`、`policy2 (A720-High)`、`policy7 (X4)` 与 `Adreno 750` 真实可用频点，兼容不同 HyperOS 内核版本。
   - **「A520 守低谷、A720 扛主梁、X4 打脉冲」**：精准切掉 8 Gen 3 高压低能效尾部频率，不关核、不破坏 WALT 拓扑。
2. **非对称响应 + UCLAMP 前后台精准隔离**
   - 极速升频（`up_rate_limit_us` `0~500us`）+ 快速回落（Race-to-Idle）+ WALT `pl=1` 预测负载，消除滑动微卡顿。
   - 严压 `background` 组上限（`20%~30%`）抑制电商后台偷电，同时为 `system-background` 留足 `45%~50%`，保障 **GKD / DSHGO** 等无障碍服务瞬时响应不拖卡。
3. **息屏零唤醒 3 阶软温控平滑退阶闭环**
   - 保留小米原厂 `mi_thermald` 底层硬件/充电安全底线（**不干温控、不 `chmod 0444` 锁死节点**）。
   - 亮屏时每 4 秒检测电池温度，在 **`38.0°C / 40.5°C / 42.5°C`**（含 `2.0°C` 迟滞防抖）提前 1~2 档柔和压温，抢在原厂暴力降频锁 60Hz 之前稳住温度曲线；息屏自动进入 15 秒深度休眠零唤醒。
4. **原生对接 Scene 外部调度**
   - 完整实现 `/data/powercfg.json` + `/data/powercfg.sh` 接口，无缝配合 Scene 分应用自动切档。

---

## 四档位调校总览

| 档位 | 定位 | A520 上限 | A720-Mid / High 上限 | X4 上限 | GPU 上限 | 典型适用场景 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`powersave`** | 静谧续航 | ~1.50 GHz | ~1.75 / 1.85 GHz | ~1.80 GHz | ~442 MHz | ChatGPT / Gemini / 千问 / 微信 / 企微 / Telegram / QQ音乐 / 酷安 / 小黑盒 |
| **`balance`** | 灵动甜点（默认） | ~1.65 GHz | ~2.25 / 2.40 GHz | ~2.36 GHz | ~550 MHz | 桌面 / QQ / 抖音 / Bilibili / 电商全家桶 / DSHGO 日常 |
| **`performance`** | 赛道冰封稳帧 | ~1.68 GHz | ~2.26 / 2.46 GHz | ~2.56 GHz | ~680 MHz | 《真实赛车 3》120Hz 稳帧 / DSHGO 中重载任务 |
| **`fast`** | 全核脉冲 | ~2.05 GHz | 2.96 / 3.15 GHz | 3.30 GHz | 903 MHz | DSHGO 本地 PRoot 编译 / 视频导出 / 重度 3D 游戏应急 |

详细 22 款应用与 LSPosed（HyperCeiler + 墓碑）联动指南见：[SCENE_AND_LSPOSED_GUIDE.md](SCENE_AND_LSPOSED_GUIDE.md)。

---

## 安装与使用（临时 Root 友好）

### 方式一：直接下载 Release 刷入
1. 前往本仓库 **Releases** 下载 `ShennongAeroPulse_v1.0.zip`（或本地运行 `python build_zip.py` 打包）。
2. 打开 **KernelSU 管理器 → 模块 → 从本地安装** 并刷入。
3. **无需重启**：直接在 KernelSU 模块列表点击本模块的 **「操作 / Action」** 按钮，即可立即激活调度与软温控守护，并输出四丛集实时自检状态。
4. 打开 **Scene → 性能配置**，选择外部调度 **`Shennong AeroPulse v1.0 (定制版)`**（关闭 Scene 内置调度引擎防冲突），按需配置分应用档位。

### 卸载还原
直接在 KernelSU 管理器中卸载本模块，[`uninstall.sh`](uninstall.sh) 会自动停止守护进程、清理 `/data/powercfg.*` 与状态目录，并恢复安装前备份的旧配置（如有）。

---

## 项目结构

```text
.
├── module.prop                  # KernelSU 模块元信息
├── customize.sh                 # 安装脚本（自动备份旧配置 & 部署 /data 节点）
├── service.sh                   # 开机延迟自动拉起脚本
├── action.sh                    # KernelSU【操作】免重启即时激活与实机自检
├── uninstall.sh                 # 卸载与零残留恢复脚本
├── build_zip.py                 # 跨平台打包脚本（强制 LF 换行 & 0755 权限）
├── SCENE_AND_LSPOSED_GUIDE.md   # 22 款应用 Scene / LTPO / 墓碑联动手册
└── files/
    ├── powercfg.json            # Scene 外部调度识别文件
    ├── powercfg.sh              # 核心四丛集 WALT / UCLAMP / GPU 调度引擎
    └── aeropulse_guard.sh       # 息屏零唤醒软温控闭环守护进程
```
