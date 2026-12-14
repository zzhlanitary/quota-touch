# QuotaTouch

[English](README.md) · 简体中文 · [隐私说明](PRIVACY.zh-CN.md) · [更新日志](CHANGELOG.md)

**别让 MacBook Pro 的 Touch Bar 吃灰了——让它变成你的 AI 额度实时仪表盘。**

写代码写到一半突然触发限额最打断心流。**QuotaTouch** 会把 **Codex** 和 **Google Antigravity** 的剩余额度直接常驻在键盘上方的实体触控栏上：低头扫一眼就知道还剩多少，轻点一下就能看各窗口的重置倒计时。

<p align="center">
  <img src="docs/macbook-pro-touch-bar.jpg" width="640" alt="MacBook Pro 实体触控栏实拍：显示 Gemini 5 小时额度剩余 95%，4 小时 17 分钟后重置">
</p>

## 为什么用它

- **开箱即用，零第三方宿主** — 原生 Swift / AppKit 应用，内置开源 [CodexBarCLI 0.86.0](https://github.com/steipete/CodexBar/tree/v0.86.0)，不用折腾 BetterTouchTool、MTMR，也不用单独启动 CodexBar。
- **一眼看清重点** — 首页自动聚焦剩余额度，低电量式变色提醒：**≤ 25% 变橙，≤ 10% 变红**；点一下还能翻看每个时间窗口的精准重置倒计时。
- **安静省电，不打扰工作** — 锁屏、息屏、睡眠或切换用户时自动暂停查询；想用回原应用触控栏时点一下「收起」，点控制条的仪表盘图标随时唤回。
- **中英双语自动切换** — 自动跟随 macOS 系统语言（简体中文 / English），也可随时在菜单栏「语言」子菜单里一键切换。
- **不收集任何数据** — 无开发者后端、无统计上报，不在磁盘保存原始响应或历史记录（详见[隐私说明](PRIVACY.zh-CN.md)）。

## 更多界面预览

**首页概览（示例）** — 同时展示两家服务与快捷刷新/收起按钮：

![首页概览示例：Codex 周额度 72%，Antigravity 5 小时 Gemini 61%、C/G 45% +2](docs/touch-bar.svg)

**点击进入详情** — 查看具体窗口的剩余比例与重置倒计时：

![Codex 周额度剩余 98%，6 天 22 小时后重置](docs/codex-weekly.png)

![Gemini 周额度剩余 95%，6 天 22 小时后重置，第 3/4 个窗口](docs/antigravity-weekly.png)

## 3 步开始使用

> **适用环境**：带实体 Touch Bar 的 MacBook Pro（macOS 14+），已内置 Intel + Apple 芯片双架构（Universal 2）。目前已在 Intel `MacBookPro16,2`（macOS 14.8.9）实机跑通，M1 / M2 机型欢迎试用反馈。

1. **确认账号已登录**
   平时怎么用就怎么登录：Codex 使用本机已登录的 ChatGPT 状态，Antigravity 首次使用建议先打开桌面端并登录。两家独立查询，只用其中一家也完全没问题。
2. **下载并安装**
   从 [v0.3.1 发布页](https://github.com/zzhlanitary/quota-touch/releases/tag/v0.3.1)下载 [`QuotaTouch-0.3.1-universal.zip`](https://github.com/zzhlanitary/quota-touch/releases/download/v0.3.1/QuotaTouch-0.3.1-universal.zip)。升级前请先退出旧版，解压后把 `QuotaTouch.app` 拖进「应用程序」。如果从 Agent Touch Bar 升级，安装完成后可移除旧的 `AgentTouchBar.app`。
3. **直接打开**
   启动后触控栏会自动显示额度，顶部菜单栏也会多出一个仪表盘图标（可随时看全部窗口与本地重置时间）。应用不会自动添加开机启动项。

<details>
<summary>首次打开遇到 macOS 安全拦截，或想校验下载文件？（点击展开）</summary>

- **首次打开放行（仅需一次）**：应用采用本地临时签名、未经 Apple 公证，从浏览器下载后首次打开可能会提示“无法验证开发者”或“已损坏”。可任选以下方式放行：
  1. **系统设置放行**：先双击打开一次并关闭提示弹窗，再前往 **系统设置 → 隐私与安全性**，滑到底部点击 **仍要打开**。
  2. **终端一键放行**（若系统未出现“仍要打开”按钮）：把应用放进「应用程序」后运行：
     ```sh
     xattr -dr com.apple.quarantine /Applications/QuotaTouch.app
     ```
  3. **自行编译**：如果更放心自己构建，见下方[从源码本地构建](#开发与源码构建)，本地编译不会触发任何拦截。
- **可选：校验 SHA-256**：将 `QuotaTouch-0.3.1-universal.zip` 与 `QuotaTouch-0.3.1-SHA256SUMS.txt` 放在同一目录后运行，核对其中 `universal.zip` 一行即可：

  ```sh
  shasum -a 256 QuotaTouch-0.3.1-universal.zip
  ```

</details>

## 上手小指南

| 触控栏上看到的 | 怎么理解 / 怎么点 |
| --- | --- |
| **Codex** / **AGY** | 首页显示剩余百分比。点一下进入该服务的明细页；在明细页**点右侧翻下一个窗口，点左侧返回首页**。 |
| **5h** / **日** / **周** | 5 小时、每日、每周额度窗口（上游未返回的会自动隐藏）。 |
| **C/G** / **+2** | `C/G` 是 Antigravity 里 Claude 和 GPT 共用的额度池；`+2` 表示还有另外两个窗口可点进去看。 |
| **最低** | 当触控栏空间变窄时，自动精简为该服务当前最低的那个窗口比例，防止文字被裁掉。 |
| **↻** / **···** | 点 `↻` 立即手动刷新；`···` 表示正在拉取中。 |
| **收起** | 临时隐藏额度栏、恢复当前应用的触控栏；点控制条或顶部菜单栏的仪表盘图标 → **显示额度栏** 即可重新打开。 |

**颜色与刷新节奏：**
- 首页按所有窗口里的最低余量着色（**≤ 25% 橙色，≤ 10% 红色**），详情页按当前查看的窗口着色。
- 默认每 60 秒静默刷新一次；锁屏、息屏、睡眠或切用户会自动暂停，恢复后等 4 秒（给 Wi-Fi 一点重连时间）再刷，若网络波动还会在 12 秒后针对失败的服务自动补试一次。
- 如果数据较久没更新或刚到重置点，前面会多出「过期」提醒，但红/橙低额度预警色依然保留，不会让你漏看。
- 只点「收起」时后台仍会继续刷新；需要彻底停止时，从顶部菜单栏选 **退出 QuotaTouch** 即可。

## 常见问题

- **点开了但触控栏没出来？**
  去顶部菜单栏点仪表盘图标 → **显示额度栏**。因为跨应用常驻用到了 macOS 私有接口，如果新系统版本下触控栏暂时不可用，顶部菜单栏依然能完整查看所有额度；也欢迎带机型和系统版本提 Issue。
- **显示「不可用」或一直「过期」？**
  点开顶部菜单栏可以看到上次更新时间和具体原因提示（例如未登录、网络异常或 Antigravity 未打开）。确认登录与网络正常后点一下 `↻` 即可。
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
  - `bash build.sh`：运行离线解析与运行时测试、校验并打包双架构（Universal 2）应用。如需离线构建，把两个架构的 `CodexBarCLI-v0.86.0-macos-*.tar.gz` 提前放进 `vendor/` 即可。
  - `bash build.sh --native`：仅编译当前本机架构，本地调试更快、体积减半。
  - `bash build.sh --stage`：在 `build/verified.*/` 生成独立验签副本，不覆盖 `dist/`。
- **可选的宽窄布局测试**（无需登录任何账号，在图形桌面运行）：

  ```sh
  bash scripts/swift.sh Sources/QuotaButton.swift tests/Layout.swift -o build/layout-test
  build/layout-test
  ```

- **实机自检**：先退出常规实例，再运行 `dist/QuotaTouch.app/Contents/MacOS/QuotaTouch --check`（会读取真实账户并在终端打印额度与触控栏状态，分享日志前请注意检查）。
- **本地打包发布文件**：完成双架构构建后运行：

  ```sh
  bash scripts/check-version.sh
  bash scripts/package.sh
  ```

- **GitHub Actions 自动构建**：[.github/workflows/build.yml](.github/workflows/build.yml) 支持分支推送、PR、`v*` 标签（需与 `Info.plist` 版本一致，如 `v0.3.1`）和手动触发，无需配置任何账号凭据；完成后可在运行摘要下载含 **Universal2** 的构建产物（含应用 ZIP、源码 ZIP 和校验文件）。

</details>

---

采用 [MIT 许可](LICENSE) 开源。触控栏接入参考了 [MTMR](https://github.com/Toxblh/MTMR)，内置读取器来自 [CodexBar](https://github.com/steipete/CodexBar)，完整致谢见 [NOTICES](NOTICES)。
