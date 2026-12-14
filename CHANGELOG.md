# Changelog · 更新日志

[English guide](README.md) · [中文指南](README.zh-CN.md)

Version 0.3.0 is the first public release. Earlier versions were local builds.  
0.3.0 是首个公开发布的版本，此前的版本均为本地构建。

## [0.3.2] — 2026-12-14

- Added a custom macOS app icon (`AppIcon.icns`) generated directly from pure CoreGraphics vector code at build time (`scripts/make-icon.sh`), with zero external asset dependencies.  
  新增自定义 macOS 应用图标（`AppIcon.icns`），构建时通过纯 CoreGraphics 矢量代码生成（`scripts/make-icon.sh`），零外部素材依赖。
- Added automatic English / Simplified Chinese UI localization following macOS system language, plus a live **Language / 语言** switcher in the menu bar (`System Default` / `简体中文` / `English`) and `--lang` CLI override.  
  新增中英双语自动适配（跟随 macOS 系统语言），支持在菜单栏「语言 / Language」实时切换（跟随系统 / 简体中文 / English）以及 `--lang` 命令行参数。
- Updated the English README to match the native English UI labels and added bilingual localization tests.  
  同步更新英文 README 为全英文界面说明，并补充双语格式化与语言解析单元测试。

## [0.3.1] — 2026-12-14

- Agent Touch Bar is now **QuotaTouch**. The repository, app, release archives and installation guides use the new name.
  原 Agent Touch Bar 更名为 **QuotaTouch**，仓库、应用、发布包和安装指南同步更新。
- The bundle identifier and single-instance lock are unchanged. Quit Agent Touch Bar before opening QuotaTouch.
  应用标识和单实例锁保持不变。升级时请先退出 Agent Touch Bar，再打开 QuotaTouch。

## [0.3.0] — 2026-12-14

- Added English and Simplified Chinese guides with Touch Bar screenshots and a MacBook Pro photo. Both privacy files ship in the app’s `Contents/Resources` folder.  
  新增中英文使用指南，配有触控栏截图和 MacBook Pro 实拍照。中英文隐私说明均随应用放在 `Contents/Resources` 中。
- Added a read-only GitHub Actions workflow for Universal 2 builds, offline tests, signature checks and artifact uploads. Tag builds check the version before compiling.  
  新增只需仓库读取权限的 GitHub Actions 工作流，执行双架构构建、离线测试、签名检查和产物上传。标签构建会先核对版本。
- Included the workflow, version checks, images and documentation in the source archive. Quota sources, refresh intervals and the Chinese interface are unchanged.  
  源码包纳入工作流、版本检查脚本、图片和文档。额度来源、刷新间隔和中文界面保持不变。

## [0.2.2] — 2026-12-14

- Enforced one instance per user. Paused polling independently on lock, display sleep, system sleep and session switches. Added delayed wake checks and a selective retry.  
  按用户限制单实例，独立处理锁屏、息屏、系统睡眠和用户切换，恢复后延迟查询并按需重试。
- Fixed false timeouts caused by inherited output pipes and recovered structured errors on nonzero exits. Added Swift 6 concurrency checks and runtime tests.  
  修复子进程占用管道造成的超时误判，保留非零退出时的结构化错误分类。加入 Swift 6 并发检查和运行时测试。
- Swapped verified application bundles as a unit and cleaned temporary build files.  
  验签后整体替换应用包，清理临时构建文件。

## [0.2.1] — 2026-12-14

- Kept low-quota colors on stale readings, simplified narrow labels and added error categories. Introduced repeat-launch handling and display sleep controls.  
  过期读数保留低额度预警色，简化窄屏文案，增加错误分类，初步处理重复启动和息屏暂停。

## [0.2.0] — 2026-12-14

- Built Universal 2 versions of the app and helper, added adaptive button widths and packaged separate app and source archives with checksums.  
  主应用和读取器升级为 Universal 2，按钮随宽度调整，分别打包应用和源码并生成校验文件。

## [0.1.0] — 2026-12-14

- First Intel build with Codex and Antigravity readings, reset countdowns, manual refresh and a menu bar view.  
  首个 Intel 版本，支持 Codex 与 Antigravity 剩余额度、重置倒计时、手动刷新和菜单栏明细。
