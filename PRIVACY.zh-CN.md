# QuotaTouch 隐私说明

[English](PRIVACY.md) · 简体中文  
版本 0.3.2 · 2026-12-14

在当前用户会话处于活动状态时，QuotaTouch 启动后会**同时查询 Codex 和 Antigravity**。应用没有开发者运营的后端、统计 SDK 或崩溃上报功能。内置的 [CodexBarCLI 0.86.0](https://github.com/steipete/CodexBar/tree/v0.86.0) 可能联网访问服务商以获取额度。

## 每次查询会访问什么

应用通过 `Sources/Reader.swift` 为两家服务分别启动本地读取器，执行 `usage --provider … --source … --format json --no-credits`。查询只请求用量信息，不向模型发送提示词。当前版本没有单独关闭某一家查询的开关。

| 服务 | 读取方式 | 读取器可能使用的资源 |
| --- | --- | --- |
| Codex | `oauth` | 使用 Codex 登录信息，通常来自 `~/.codex/auth.json` 或配置的 Codex 主目录。默认向 ChatGPT 发起带身份验证的用量查询。 |
| Antigravity | `auto` | 尝试访问本机的 Antigravity 应用、命令行或 IDE 服务，也可能启动 `agy`、使用已配置的 Google 账户或通过 OAuth 访问 Google 服务。 |

读取器以当前 macOS 用户身份运行，继承应用的环境变量。实际账户、请求地址、代理、钥匙串和缓存使用情况取决于读取器配置。读取器可能刷新登录凭据并写入自己的文件。具体行为见对应版本的 [Codex 说明](https://github.com/steipete/CodexBar/blob/v0.86.0/docs/codex.md) 和 [Antigravity 说明](https://github.com/steipete/CodexBar/blob/v0.86.0/docs/antigravity.md)。服务商按各自的规则处理和保留请求记录。

## 本机保留哪些信息

- 应用在内存中处理 JSON 响应和错误输出。响应中可能包含账户标识。应用保留用于展示的额度标签、剩余百分比、重置和测量时间、来源名称及错误类别，不将原始响应、账户数据库或历史用量写入磁盘。
- 应用创建 `~/Library/Application Support/AgentTouchBar/instance.lock`，与旧版共用同一把锁，防止新旧版本同时运行。文件不含额度或登录信息。退出时系统会释放锁，即使空文件仍然存在。若在菜单栏手动切换界面语言，仅会在系统 `UserDefaults` 中保存该语言偏好（`QuotaTouchLanguage`），切回“跟随系统”时自动清除。
- macOS 可能保留系统诊断记录。获取实例锁失败时，应用会写入一条通用日志。手动运行 `--check` 会查询真实账户，并在终端输出可见标签、百分比、倒计时和触控栏状态。分享终端记录或截图前请先检查内容。

## 如何停止查询

应用每 60 秒查询一次。手动刷新、解锁或唤醒可能触发额外查询。锁屏、息屏、系统睡眠或当前用户会话不活跃时会暂停。恢复后等待 4 秒再查询，部分失败的服务可能在 12 秒后单独重试一次。

**点“收起”仍会继续查询。** 从菜单栏选择 **退出 QuotaTouch** 即可停止查询并释放内存中的读数。卸载时先退出，再移除应用。如有需要，可在退出后删除实例锁文件。移除应用不会退出服务商账户，也不会删除 CodexBar 自己的配置。

## 构建与故障反馈

从源码构建时，脚本从 GitHub 下载缺少的读取器压缩包并验证 SHA-256。项目内的自动构建使用模拟数据，不运行真实账户自检 `--check`，不需要服务商凭据。构建产物包含应用、选定的源码文件和校验值。反馈故障时请移除账户邮箱、凭据、认证文件和读取器的原始输出。
