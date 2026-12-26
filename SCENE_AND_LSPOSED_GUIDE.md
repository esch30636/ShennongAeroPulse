# Shennong AeroPulse v1.1 — 小米 14 Pro 专属 23 款应用联动与省电/流畅专项手册

本手册专为你的实际应用清单（含 **Airplane Mode 专注 + QQ 音乐低功耗**、**HyperOS 2K 控制中心丝滑下拉**）定制，涵盖 **Scene 分应用档位 + HyperOS LTPO 刷新率 + 墓碑/后台策略 + 硬件音频卸载检查**。

---

## 一、 专项痛点根治清单（必看！）

### 1. 为什么「Airplane Mode（专注）+ QQ 音乐」此前功耗逼近 3W？如何砍到 1.1~1.7W？
亮屏专注 + 听歌功耗飙到近 3W，由 **3 块叠加功耗** 导致，v1.1 与配置配合将其逐一击破：

1. **内核底噪（v1.1 已从底层修复，省 ~0.4~0.6W）**：
   - v1.0 在 `powersave` 下仍有 `top-app uclamp.min=6` 与大核 RTG 升频残留，导致 Airplane Mode 持续倒计时/飞机动效每帧都把 A720 叫醒。
   - **v1.1 改动**：`powersave` 将 `top-app uclamp.min` 归零、显式清零 A720/X4 `rtg_boost_freq`、设置 WALT 过滤门槛 `sched_min_task_util_for_colocation=65` + `GPU idle_timer=48ms`——让专注动画全程只跑在 A520 极低电压谷底，A720 与 X4 深度休眠。
2. **屏幕刷新率被微动效死锁 120Hz（最关键，直省 ~0.6~1.0W！）**：
   - Airplane Mode 的持续动效会让小米 14 Pro 的 2K LTPO 屏**无法降到 1Hz/10Hz**，而是被迫每秒 120 次渲染 + 合成 + 刷屏。
   - **必须配置**：在 **Scene → 应用配置** 中，给 **Airplane Mode** 单独设置：**档位 = `powersave` + 独立刷新率 = `60Hz`**（专注界面 60Hz 同样顺滑，2K 屏幕/DPU/GPU 唤醒瞬间减半！）；同时在 App 内尽量选用**纯黑深色主题**（OLED 黑像素不发光再省 0.3~0.5W）。
3. **QQ 音乐绕过骁龙 Hexagon DSP 硬件解码（隐形电老虎，直省 ~0.4~0.7W！）**：
   - 打开 QQ 音乐设置，**关闭「银河音效 / 臻品全景声 / 均衡器」**（任何软件音效都会强制绕过骁龙 ADSP 硬件音频卸载，让 CPU + DDR 持续工作；关闭后改用原声/SQ/HQ 即可走硬件卸载，听歌仅 ~0.2~0.3W）。
   - **关闭「桌面歌词 / 状态栏歌词」**（悬浮歌词每秒多次重绘，会强制把 LTPO 屏锁在 120Hz 并持续唤醒 SurfaceFlinger）。
   - 若无需一直盯着飞机动画，进入专注后直接**息屏**（Airplane Mode 后台计时 + QQ 音乐白名单），整机功耗可压到 **0.3~0.5W**。

### 2. 为什么 HyperOS 控制中心下拉延迟/卡顿/掉帧？v1.1 如何根治？
小米 14 Pro 是 **2K (1440×3200) 120Hz** 屏，下拉控制中心瞬间需要 `SystemUI`（位于 `foreground` 组）+ `SurfaceFlinger`（位于 `sf` / `top-app`）并发渲染全屏实时高斯模糊：
- **v1.1 内核侧 5 项根治**：
  1. 解除 `foreground` / `top-app` / `sf` 的 `uclamp.max` 误限位，并同步给 `foreground` 和 `sf` 开启 `uclamp.latency_sensitive = 1`；
  2. 全四丛集升频延迟 **`up_rate_limit_us = 0`**（零延迟响应下拉手势，不影响空载功耗）；
  3. 放开 2K 高斯模糊所需的 GPU 瞬时爆发上限（`powersave` 提至 **590 MHz**、`balance` 提至 **680 MHz**），同时配合 `idle_timer = 48~64ms` 确保拉完瞬间深睡不费电；
  4. 开启大核与超大核 WALT 预测负载 `pl = 1`，收紧 `hispeed_load`（75~82）与 `sched_upmigrate`；
  5. 通过 `sched_min_task_util_for_boost = 45` 精准分流：轻动画留在 A520 省电，控制中心高斯模糊突发负载瞬间秒上 A720/X4。
- **LSPosed 侧检查**：若在 `HyperCeiler` 中手动拉高过控制中心模糊半径，建议恢复默认或微降，避免无谓消耗 GPU 填充率。

---

## 二、 23 款应用逐一黄金配置表

> **Scene 全局默认档位**：设为 **`balance`（灵动甜点）**。

| 分类 | 应用名称 | Scene 推荐档位 | 刷新率策略 (Scene / HyperCeiler) | 墓碑 / 后台策略 (NoActive / Millet) | 调校原因 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **专注计时** | **Airplane Mode** | **`powersave`** | **Scene 独立锁 `60Hz`**（强烈建议） | **白名单（允许后台计时）** | 压掉持续微动效锁 120Hz 与大核唤醒，配合深色背景直降 1W+ |
| **音频** | **QQ 音乐** | **`powersave`** | LTPO 1~120Hz | **音频白名单 / 不冻结** | **关闭银河音效/桌面歌词**走 Hexagon DSP 硬件卸载，听歌 ~0.3W |
| **赛车游戏** | **真实赛车 3** | **`performance`**（赛道稳帧档） | 解锁 120Hz | 后台自动冻结 | 专调 `X4 2.56G + GPU 680M + 0ms升频`，120 帧冰封稳帧 |
| **即时通讯** | **微信** | **`powersave`** | LTPO 1~120Hz | **强制白名单（绝不冻结）** | 聊天/朋友圈 120Hz 顺滑省电（常刷视频号可改 `balance`） |
| **即时通讯** | **QQ** | **`balance`** | LTPO 1~120Hz | **强制白名单（绝不冻结）** | NTQQ 较重，`balance` 稳 120Hz 无微卡顿 |
| **即时通讯** | **企业微信** | **`powersave`** | LTPO 1~120Hz | **强制白名单（绝不冻结）** | 轻量办公 IM，省电不漏消息 |
| **即时通讯** | **Telegram** | **`powersave`** | LTPO 1~120Hz | **强制白名单**（或 FCM） | 原生 C++ 极轻，`powersave` 稳 120Hz |
| **AI 助手** | **ChatGPT / Gemini / 千问** | **`powersave`** | LTPO 1~120Hz | 正常（后台允许冻结） | 纯云端推理，切掉流式输出大核空转，功耗 ~1.2~1.6W |
| **AI 语音** | **超级小爱** | **`powersave`** | 跟随系统 | **强制白名单（绝不冻结）** | 保障语音唤醒秒响应 |
| **AI Agent** | **DSHGO** | 日常 **`balance`** / 本地 PRoot 重任务切 **`fast`** | LTPO 1~120Hz | **白名单（电池无限制）** | 本地 PRoot Linux 沙箱 + SSH + 屏幕代操作，绝不可强冻；不用时手划清除 |
| **底层辅助** | **GKD** | 跟随系统 | 跟随系统 | **最高级白名单（绝不冻结）** | 无障碍跳广告核心，`system-background` 留足 45%~50% 秒触发 |
| **视频流** | **抖音 / Bilibili** | **`balance`** | 解锁评论/弹幕 120Hz（保留视频 LTPO 降帧） | **后台严格冻结** | 硬解为主，`balance` 全程不烫手 |
| **社区** | **酷安 / 小黑盒** | **`powersave`** | LTPO 1~120Hz | 正常冻结 | 信息流丝滑省电 |
| **电商六巨头** | **淘宝 / 京东 / 拼多多 / 美团 / 闲鱼 / 淘宝闪购** | **`balance`** | LTPO 1~120Hz | **极严冻结 + 关自启/关联启动** | 前台流畅不卡直播，退后台即刻 0W 冰封（美团等外卖时临时放行） |

---

## 三、 临时 Root 免重启覆盖升级流程

1. 下载 `ShennongAeroPulse_v1.1.zip`，在 **KernelSU 管理器 → 模块 → 从本地安装** 直接覆盖刷入。
2. **无需重启**：回到模块列表点击本模块的 **「操作 / Action」** 按钮立即重载 v1.1 参数。
3. 打开 **Scene → 性能配置** 确认已选中 `Shennong AeroPulse v1.1 (定制版)`，在「应用配置」中为 **Airplane Mode** 补上 **`powersave` + `60Hz`**，并按上文关闭 QQ 音乐软件音效与悬浮歌词即可体验脱胎换骨的功耗与控制中心手感。

---

> 本文档受本仓库 **[MITNC-1.0](LICENSE)**（`SPDX-License-Identifier: LicenseRef-MITNC-1.0`）协议约束。
