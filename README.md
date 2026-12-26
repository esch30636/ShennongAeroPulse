# Shennong AeroPulse v1.1

[![License: MITNC-1.0](https://img.shields.io/badge/License-MITNC--1.0-red.svg)](LICENSE)

专为 **小米 14 Pro（`shennong` / 骁龙 8 Gen 3 `SM8650`）** 打造的 **KernelSU + Scene + LSPosed** 四丛集能效脉冲调度与软温控闭环模块。

> 面向 **临时 Root（KernelSU）** 深度优化：**零系统分区修改**、全量 `/data` 与 KSU 模块化托管、支持 KernelSU **【操作 / Action】免重启一键激活**，普通重启即 100% 回归原厂状态。

---

## v1.1 重点优化

- **根治 HyperOS 2K 控制中心下拉延迟/卡顿/掉帧**：
  - 解除 `foreground`、`top-app`、`sf` 的 `uclamp.max` 误限位，并同时为 `foreground` 与 `sf` 开启 `uclamp.latency_sensitive = 1`。
  - 全四丛集升频延迟设为 **`up_rate_limit_us = 0`**（零升频延迟、不增加空载功耗），开启 A720/X4 负载预测 `pl = 1`。
  - 放宽 Adreno 750 瞬时爆发上限（`powersave` 590MHz / `balance` 680MHz）以吃满 2K 120Hz 实时高斯模糊，同时配合 **`idle_timer = 48~64ms`** 确保模糊结束后立即深睡。
- **压降「Airplane Mode（专注）+ QQ 音乐」亮屏功耗（目标从 ~3W 降至 ~1.1~1.7W）**：
  - `powersave` 档将 `top-app uclamp.min` 归零、显式清零 A720/X4 `rtg_boost_freq`（修复从高档位切回省电档时的 RTG 频点粘滞问题）。
  - 引入 WALT 过滤门槛 `sched_min_task_util_for_boost=45` / `sched_min_task_util_for_colocation=65`，将持续轻动画与音频解码牢牢留在 A520 谷底，让 A720/X4 彻底休眠，而下拉控制中心等突发重渲染照常瞬间拉起大核。
  - 配套指南新增 Airplane Mode 独立 60Hz 与 QQ 音乐恢复 Hexagon DSP 硬件卸载实操清单。

---

## 四档位调校总览（v1.1）

| 档位 | 定位 | A520 上限 | A720-Mid / High 上限 | X4 上限 | GPU 上限 / 休眠 | WALT `up/down` (`us`) | 典型适用场景 |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`powersave`** | 静谧专注 | ~1.50 GHz | ~1.90 / 2.02 GHz | ~2.05 GHz | ~590 MHz / `48ms` | `0 / 0~500` | Airplane Mode / QQ音乐 / ChatGPT / Gemini / 千问 / 微信 / 企微 / Telegram / 酷安 / 小黑盒 |
| **`balance`** | 灵动甜点（默认） | ~1.65 GHz | ~2.25 / 2.40 GHz | ~2.46 GHz | ~680 MHz / `64ms` | `0 / 500~1000` | 桌面 / QQ / 抖音 / Bilibili / 电商全家桶 / DSHGO 日常 |
| **`performance`** | 赛道冰封稳帧 | ~1.68 GHz | ~2.26 / 2.46 GHz | ~2.56 GHz | ~680 MHz / `80ms` | `0 / 2000~2500` | 《真实赛车 3》120Hz 稳帧 / DSHGO 中重载任务 |
| **`fast`** | 全核脉冲 | ~2.05 GHz | ~2.96 / 3.15 GHz | 3.30 GHz | 903 MHz / `100ms` | `0 / 3000~4000` | DSHGO 本地 PRoot 编译 / 视频导出 / 重度 3D 游戏应急 |

完整 23 款应用配置与专项调优见：[SCENE_AND_LSPOSED_GUIDE.md](SCENE_AND_LSPOSED_GUIDE.md)。

---

## 安装与升级（临时 Root 免重启）

1. 前往 **Releases** 下载最新版 `ShennongAeroPulse_v1.1.zip`（或本地运行 `python build_zip.py` 打包）。
2. 打开 **KernelSU 管理器 → 模块 → 从本地安装** 刷入（升级直接覆盖刷入即可）。
3. **无需重启**：点击本模块的 **「操作 / Action」** 按钮立即生效并输出四丛集与温控守护自检信息。
4. 打开 **Scene → 性能配置**，选用外部调度 **`Shennong AeroPulse v1.1 (定制版)`**（关闭 Scene 内置调度引擎防冲突）。

---

## 许可协议 (License)

本仓库全部源码、脚本、配置与文档均采用 **[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE)**（`SPDX-License-Identifier: LicenseRef-MITNC-1.0`，源仓库：[the-shop/mitnc](https://github.com/the-shop/mitnc/blob/main/versions/MITNC-1.0/LICENSE)）。

所有副本、二次分发与衍生作品必须完整保留版权声明与 [`LICENSE`](LICENSE)（含第 2 条排除与权利保留条款）。
