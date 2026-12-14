# Privacy in QuotaTouch

English · [简体中文](PRIVACY.zh-CN.md)  
Version 0.3.2 · 2026-12-14

QuotaTouch checks **both Codex and Antigravity** when it starts in an active session. It has no developer-operated backend, analytics SDK or crash uploader. Quota checks can still contact your providers through the bundled [CodexBarCLI 0.86.0](https://github.com/steipete/CodexBar/tree/v0.86.0).

## What happens during a check

The app launches one local helper per provider from `Sources/Reader.swift` with `usage --provider … --source … --format json --no-credits`. It requests usage data and sends no model prompt. There is no per-provider switch in this version.

| Provider | Selected source | Access the helper may use |
| --- | --- | --- |
| Codex | `oauth` | The configured Codex login, normally in `~/.codex/auth.json` or the configured Codex home. The helper makes authenticated usage requests to ChatGPT by default. |
| Antigravity | `auto` | Local Antigravity app, CLI or IDE services. The helper may start `agy`, use a configured Google account, or contact Google services through OAuth. |

The helper runs as your macOS user and inherits the app’s environment. Its configuration can change which account, endpoints, proxy, Keychain items or cached data it uses. It may refresh credentials and write its own files. See the versioned [Codex](https://github.com/steipete/CodexBar/blob/v0.86.0/docs/codex.md) and [Antigravity](https://github.com/steipete/CodexBar/blob/v0.86.0/docs/antigravity.md) source guides. Your providers handle their own request records and retention.

## What stays on the Mac

- The app processes JSON and error output in memory. Responses can include account identifiers. It keeps quota labels, remaining percentages, reset and measurement times, source names and error categories for display. It does not save raw responses, an account database or usage history to disk.
- The app creates `~/Library/Application Support/AgentTouchBar/instance.lock`. The path is shared with earlier Agent Touch Bar builds to prevent duplicate instances. The file contains no quota or login data. Quitting releases the lock even if the empty file remains. If you manually choose a UI language in the menu bar, only that preference (`QuotaTouchLanguage`) is stored in standard `UserDefaults` (and cleared when switched back to System Default).
- macOS may retain system diagnostics. A lock acquisition failure produces a generic log entry. The optional `--check` command queries real accounts and prints visible labels, percentages, countdowns and display state to your terminal. Review terminal logs and screenshots before sharing them.

## When checks stop

The app polls every 60 seconds. A refresh tap, unlock or wake can trigger additional checks. It pauses while locked, asleep, the display is off or the user session is inactive. After resuming, it waits four seconds and may retry failed providers once after another twelve seconds.

**Hide keeps polling active.** Select **Quit QuotaTouch** in the menu bar to stop polling and discard in-memory readings. To uninstall, quit and remove the app. You can then remove its lock file. Removing the app does not sign you out of either provider or delete CodexBar’s own configuration.

## Builds and diagnostics

A source build downloads missing helper archives from GitHub and checks their SHA-256 digests. The included workflow runs tests with simulated data, never invokes the live `--check` command and needs no provider credentials. Its artifacts contain the application, the selected source files and checksums. Please omit account emails, credentials, authentication files and raw helper output from bug reports.
