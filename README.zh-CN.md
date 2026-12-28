# QuotaTouch

[English](README.md) · 简体中文 · [隐私说明](PRIVACY.zh-CN.md) · [更新日志](CHANGELOG.md)

**别让 MacBook Pro 的 Touch Bar 吃灰了——让它变成你的 AI 额度实时仪表盘。**

**QuotaTouch** 将常看的额度和重置倒计时放在 MacBook Pro 触控栏上。可独立启用四项服务，从五个展示项中自选最多三栏，其他读数留在菜单栏。

<p align="center">
  <img src="docs/macbook-pro-touch-bar.jpg" width="640" alt="MacBook Pro 实体触控栏实拍：显示 Gemini 5 小时额度剩余 95%，4 小时 17 分钟后重置">
</p>

## 为什么用它

- **开箱即用，零第三方宿主** — 原生 Swift / AppKit 应用，内置开源 [CodexBarCLI 0.87.0](https://github.com/steipete/CodexBar/tree/v0.87.0)，不用折腾 BetterTouchTool、MTMR，也不用单独启动 CodexBar。
- **一眼看清重点** — 首页自动聚焦剩余额度，低电量式变色提醒：**≤ 25% 变橙，≤ 10% 变红**；点按任一栏，同时查看该组各窗口的完整倒计时。
- **安静省电，不打扰工作** — 锁屏、息屏、睡眠或切换用户时自动暂停查询；想用回原应用触控栏时点一下「收起」，点控制条的 QuotaTouch 图标随时唤回。
- **中英双语自动切换** — 自动跟随 macOS 系统语言（简体中文 / English），也可随时在菜单栏「语言」子菜单里一键切换。
- **不收集任何数据** — 无开发者后端、无统计上报，不在磁盘保存原始响应或历史记录（详见[隐私说明](PRIVACY.zh-CN.md)）。

## 更多界面预览

**多服务布局** · C/G、WorkBuddy 和 Claude Code，使用模拟数据。详见[验收记录](docs/v0.5.0-validation.zh-CN.md)。

![三个服务同时显示](docs/multi-service.png)

**双行概览** · 上行显示周期和剩余比例，下行显示距重置的时间。

![Codex、Gemini 和 C/G 的 5 小时与每周额度](docs/dual-row/normal.png)

**独立预警** · Codex 周额度为橙色，Gemini 5 小时额度为红色。

![仅对应的低额度窗口变色](docs/dual-row/warning.png)

**仅周额度** · Codex 未返回 5 小时额度时，周额度占满该栏的数值区。

![Codex 仅有周额度](docs/dual-row/codex-weekly.png)

以上为模拟数据。[下载交互原型](docs/dual-row/index.html)后用浏览器打开，可点按任意栏体验详情和返回。

## 3 步开始使用

> **适用环境**：带实体 Touch Bar 的 MacBook Pro（macOS 14+），已内置 Intel + Apple 芯片双架构（Universal 2）。此前版本已在 Intel `MacBookPro16,2`（macOS 14.8.9）实机跑通，M1 / M2 机型欢迎试用反馈。

1. **确认账号已登录**
   只需登录准备启用的服务。Codex 使用本机登录状态，Antigravity 需要已登录的官方 agy 命令行工具。Claude Code 和 WorkBuddy 见下方授权说明。
2. **下载并安装**
   本地构建后使用 `dist/QuotaTouch-0.5.2-universal.zip`，或在[发布页](https://github.com/zzhlanitary/quota-touch/releases)确认所需版本已发布后下载。升级前请先退出旧版，解压后把 `QuotaTouch.app` 拖进「应用程序」。如果从 Agent Touch Bar 升级，安装完成后可移除旧的 `AgentTouchBar.app`。
3. **直接打开**
   初次使用会打开「服务管理」。确认启用后，应用会查询额度并将展示项放入空栏。菜单栏的 QuotaTouch 图标可随时打开管理窗口。

## 服务管理与栏位

- **安装与升级**　首次安装默认不查询。首次升级时，若已有旧版实例锁文件且尚未保存服务偏好，会恢复 Codex、Gemini、C/G 三栏。Claude Code 和 WorkBuddy 默认关闭。
- **检测与连接**　「重新检测」只检查常见安装目录和可执行文件。未检测到也可启用。确认授权并读到有效额度后才会显示「已连接」。如果授权失效，按对应提示登录后点「重新连接」。
- **Antigravity**　安装 [Google 官方 CLI](https://antigravity.google/download) 1.5.22 或更新版，在终端用 `agy usage --json` 检查额度，未登录时运行 `agy login`。Gemini 和 C/G 使用 CLI 当前账户，单独安装桌面端无法提供实时额度。安装后点「重新检测」和「重新连接」。
- **AGY 刷新**　每次通过 CLI 查询，无需打开桌面端额度页。查询中点刷新会排队补查一次。临近重置时会按需单独查询 AGY。展开卡片或打开菜单可查看一位小数，菜单显示最近查询时间。服务端数据可能延迟。
- **Claude Code**　使用本机 Claude Code OAuth。可在终端运行 `claude auth login` 登录。Claude Code 套餐和 Antigravity 的 C/G 共享池分别计算。
- **WorkBuddy（实验性）**　在 Chrome 登录 [WorkBuddy 套餐与用量](https://www.workbuddy.cn/profile/plans-usage)，确认启用时按需批准系统钥匙串访问。显示剩余和总积分，缺少总额时只显示余额并停用比例预警。重置时间未知时显示 `—`。奖励积分已包含在主余额内。
- **左、中、右栏**　选择其他栏已展示的项目可互换。选择「不显示」会腾空一栏。一两项自动扩宽，全空时只保留菜单栏。Gemini 和 C/G 共用一次服务查询。设置会自动保存，重新检测不会重排。
- **停止查询**　关闭服务开关会取消该服务的请求和待重试任务。全部关闭停止轮询。收起或移出触控栏仍会刷新。

Claude Code 和 WorkBuddy 已通过模拟数据测试，真实账户和本版实体触控栏仍待验证。详见[版本说明](docs/v0.5.0.zh-CN.md)和[隐私说明](PRIVACY.zh-CN.md)。

<details>
<summary>首次打开遇到 macOS 安全拦截，或想校验下载文件？（点击展开）</summary>

- **首次打开放行（仅需一次）**：应用采用本地临时签名、未经 Apple 公证，从浏览器下载后首次打开可能会提示“无法验证开发者”或“已损坏”。可任选以下方式放行：
  1. **系统设置放行**：先双击打开一次并关闭提示弹窗，再前往 **系统设置 → 隐私与安全性**，滑到底部点击 **仍要打开**。
  2. **终端一键放行**（若系统未出现“仍要打开”按钮）：把应用放进「应用程序」后运行：
     ```sh
     xattr -dr com.apple.quarantine /Applications/QuotaTouch.app
     ```
  3. **自行编译**：如果更放心自己构建，见下方[从源码本地构建](#开发与源码构建)，本地编译不会触发任何拦截。
- **可选：校验 SHA-256**：将 `QuotaTouch-0.5.2-universal.zip` 与 `QuotaTouch-0.5.2-SHA256SUMS.txt` 放在同一目录后运行，核对其中 `universal.zip` 一行即可：

  ```sh
  shasum -a 256 QuotaTouch-0.5.2-universal.zip
  ```

</details>

## 上手小指南

| 触控栏上看到的 | 怎么理解 / 怎么点 |
| --- | --- |
| **Codex** / **Gemini** / **C/G** | 点任一栏展开该组的完整倒计时，点左侧名称返回。C/G 是 Antigravity 的 Claude 与 GPT 共享额度池。 |
| **5h** / **周** / **日** | 优先展示 5 小时和每周额度，每组最多两个窗口。菜单栏保留所有窗口和本地重置时间。 |
| **2h30m** / **6d22h** | 距重置还有 2 小时 30 分钟或 6 天 22 小时。下行的 `—` 表示重置时间未知。 |
| **↻** / **···** | 点 `↻` 立即手动刷新；`···` 表示正在拉取中。 |
| **收起** | 临时隐藏额度栏、恢复当前应用的触控栏；点控制条或顶部菜单栏的 QuotaTouch 图标 → **显示额度栏** 即可重新打开。 |

**颜色与刷新节奏：**
- 概览与详情都按窗口独立着色（**≤ 25% 橙色，≤ 10% 红色**）。
- 默认每 60 秒静默刷新一次；锁屏、息屏、睡眠或切用户会自动暂停，恢复后等 4 秒（给 Wi-Fi 一点重连时间）再刷，若网络波动还会在 12 秒后针对失败的服务自动补试一次。
- 如果数据较久没更新或刚到重置点，名称下方会显示「已过期」，但红/橙低额度预警色依然保留，不会让你漏看。
- 只点「收起」时后台仍会继续刷新；需要彻底停止时，从顶部菜单栏选 **退出 QuotaTouch** 即可。

## 常见问题

- **点开了但触控栏没出来？**
  去顶部菜单栏点 QuotaTouch 图标 → **显示额度栏**。因为跨应用常驻用到了 macOS 私有接口，如果新系统版本下触控栏暂时不可用，顶部菜单栏依然能完整查看所有额度；也欢迎带机型和系统版本提 Issue。
- **显示「不可用」或一直「过期」？**
  点开顶部菜单栏可以看到上次更新时间和具体原因提示（例如未登录、网络异常或 agy 缺失或版本过低）。确认登录与网络正常后点一下 `↻` 即可。
- **额度数字和自己想的不一样？**
  可能是本机登录了多个账户。同一服务若返回多条账户结果，应用为防看错不会擅自二选一，可以检查 CodexBarCLI 当前读取的账号（详见[解析逻辑](Sources/Quota.swift)）。
- **怎么彻底卸载？**
  从菜单栏退出应用，然后把 `QuotaTouch.app` 删掉就行。它不会退出你的 Codex / Antigravity 账号，也不会动你的原有配置（本地锁文件说明见[隐私说明](PRIVACY.zh-CN.md)）。

## 开发与源码构建

面向开发者或喜欢自己编译的朋友——只需 macOS + Swift 6（Xcode 或 Command Line Tools）。先退出正在运行的版本，然后：

```sh
bash build.sh
open dist/QuotaTouch.app
```

<details>
<summary>更多构建选项、测试命令与 CI 打包说明（点击展开）</summary>

- **常用构建参数**：
  - `bash build.sh`：运行离线解析与运行时测试、校验并打包双架构（Universal 2）应用。如需离线构建，把两个架构的 `CodexBarCLI-v0.87.0-macos-*.tar.gz` 提前放进 `vendor/` 即可。
  - `bash build.sh --native`：仅编译当前本机架构，本地调试更快、体积减半。
  - `bash build.sh --stage`：在 `build/verified.*/` 生成独立验签副本，不覆盖 `dist/`。
- **可选的宽窄布局测试**（无需登录任何账号，在图形桌面运行）：

  ```sh
  bash scripts/test-layout.sh
  ```

- **实机自检**：先退出常规实例，再运行 `dist/QuotaTouch.app/Contents/MacOS/QuotaTouch --check`（会读取真实账户并在终端打印额度与触控栏状态，分享日志前请注意检查）。
- **本地打包发布文件**：完成双架构构建后运行：

  ```sh
  bash scripts/check-version.sh
  bash scripts/package.sh
  ```

- **GitHub Actions 自动构建**：[.github/workflows/build.yml](.github/workflows/build.yml) 支持分支推送、PR、`v*` 标签（需与 `Info.plist` 版本一致，如 `v0.5.2`）和手动触发，无需配置任何账号凭据；完成后可在运行摘要下载含 **Universal2** 的构建产物（含应用 ZIP、源码 ZIP 和校验文件）。

</details>

---

采用 [MIT 许可](LICENSE) 开源。触控栏接入参考了 [MTMR](https://github.com/Toxblh/MTMR)，内置读取器来自 [CodexBar](https://github.com/steipete/CodexBar)，完整致谢见 [NOTICES](NOTICES)。
