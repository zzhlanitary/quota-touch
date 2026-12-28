# QuotaTouch 隐私说明

[English](PRIVACY.md) · 简体中文  
版本 0.5.2 · 2026-12-21

应用仅查询已启用的服务。首次检测和重新检测只检查常用应用目录及命令行路径，不运行发现的程序、不读取凭据、不联网查额度。新安装默认全部关闭。首次升级时，若未保存服务配置且旧的实例锁文件已存在，沿用 Codex 和 Antigravity；新增服务默认关闭。QuotaTouch 没有开发者后端、统计或崩溃上报。

## 授权与查询

在「服务管理」确认启用后，应用通过 [CodexBarCLI 0.87.0](https://github.com/steipete/CodexBar/tree/v0.87.0) 执行单服务用量查询。使用 `usage --provider … --source … --format json`，除 WorkBuddy 外增加 `--no-credits`。不会向模型发送提示词。

| 服务 | 读取方式 | 读取器可能使用的资源 |
| --- | --- | --- |
| Codex | `oauth` | 使用 Codex 登录信息，通常来自 `~/.codex/auth.json` 或配置的 Codex 主目录。默认向 ChatGPT 发起带身份验证的用量查询。 |
| Antigravity | `cli` | 通过当前用户安装的 Google 官方 `agy usage --json` 查询 CLI 登录账户的额度。查询失败时不使用状态栏快照或离线会话数。 |
| [Claude Code](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/claude.md) | `oauth` | 使用 Claude Code 的 OAuth 登录状态。读取器可能访问本机配置、凭据文件或 macOS 钥匙串，调用 Claude CLI，缓存或更新令牌。请核对读取器是否配置了独立的管理员账户。 |
| [WorkBuddy](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/workbuddy.md) | `web` | 使用 www.workbuddy.cn 的 Chrome 登录会话或读取器已配置的手动会话，向网站账单接口查询积分和周期。自动导入可能需要 Chrome 数据及钥匙串权限。读取器可将验证通过的会话缓存在自己的钥匙串缓存中。 |

只有明确确认启用或重新授权 WorkBuddy 时才会调用 `cookie refresh --provider workbuddy --allow-keychain-prompt`。后台查询不会传入此授权参数。请勿在 QuotaTouch 中输入密钥或 Cookie。关闭开关会取消查询、重试并清除应用内存中的该服务读数。移出触控栏不影响轮询。关闭开关不会撤销服务商登录或删除读取器缓存。

读取器以当前 macOS 用户身份运行，继承应用的环境变量。实际账户、请求地址、代理、钥匙串和缓存使用情况取决于读取器配置。读取器可能刷新登录凭据并写入自己的文件。具体行为见对应版本的 [Codex 说明](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/codex.md) 和 [Antigravity 说明](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/antigravity.md)。服务商按各自的规则处理和保留请求记录。

## 本机保留哪些信息

- 应用在内存中处理 JSON 响应和错误输出。响应中可能包含账户标识。应用保留用于展示的额度标签、剩余百分比、重置和测量时间、来源名称及错误类别，不将原始响应、账户数据库或历史用量写入磁盘。
- 应用创建 `~/Library/Application Support/AgentTouchBar/instance.lock`，与旧版共用同一把锁，防止新旧版本同时运行。文件不含额度或登录信息。退出时系统会释放锁，即使空文件仍然存在。服务开关与栏位顺序存入系统 `UserDefaults`（`QuotaTouchServices`）。若手动切换语言，还会在系统 `UserDefaults` 中保存该语言偏好（`QuotaTouchLanguage`），切回“跟随系统”时自动清除。
- macOS 可能保留系统诊断记录。获取实例锁失败时，应用会写入一条通用日志。手动运行 `--check` 会查询真实账户，并在终端输出可见标签、百分比、倒计时和触控栏状态。分享终端记录或截图前请先检查内容。

## 如何停止查询

有服务启用时每 60 秒查询一次，全部关闭则停止。登录失效后，本次运行期间暂停该服务的自动查询，等待手动刷新或重新连接。手动刷新、解锁或唤醒可能触发额外查询。锁屏、息屏、系统睡眠或当前用户会话不活跃时会暂停。恢复后等待 4 秒再查询，部分失败的服务可能在 12 秒后单独重试一次。 AGY 查询期间点击刷新会合并为一次后续查询。重置点附近可能额外查询 AGY，首次收到已过重置时间的旧读数时最多补查一次。

**点“收起”仍会继续查询。** 从菜单栏选择 **退出 QuotaTouch** 即可停止查询并释放内存中的读数。卸载时先退出，再移除应用。如有需要，可在退出后删除实例锁文件。移除应用不会退出服务商账户，也不会删除 CodexBar 自己的配置。

## 构建与故障反馈

从源码构建时，脚本从 GitHub 下载缺少的读取器压缩包并验证 SHA-256。项目内的自动构建使用模拟数据，不运行真实账户自检 `--check`，不需要服务商凭据。构建产物包含应用、选定的源码文件和校验值。反馈故障时请移除账户邮箱、凭据、认证文件和读取器的原始输出。
