# Privacy in QuotaTouch

English · [简体中文](PRIVACY.zh-CN.md)  
Version 0.5.2 · 2026-12-21

Only enabled services are queried. Discovery and rescans check app and CLI paths without launching detected tools, reading credentials or checking quotas. Clean installs start with all services off. On the first upgrade, an existing instance lock file with no service preferences restores Codex and Antigravity. New providers start off. QuotaTouch has no developer backend, analytics or crash uploader.

## Authorization and checks

After confirmation in Manage Services, the app uses [CodexBarCLI 0.87.0](https://github.com/steipete/CodexBar/tree/v0.87.0) to run `usage --provider … --source … --format json` per service. All except WorkBuddy add `--no-credits`. No prompts are sent to a model.

| Service | Source | What the helper may access |
| --- | --- | --- |
| Codex | `oauth` | The configured Codex login, normally in `~/.codex/auth.json` or the configured Codex home. The helper makes authenticated usage requests to ChatGPT by default. |
| Antigravity | `cli` | Runs Google’s separately installed `agy usage --json` for the signed-in CLI account. A failed check cannot fall back to a status line snapshot or offline conversation counts. |
| [Claude Code](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/claude.md) | `oauth` | Uses Claude Code OAuth. The helper may read local configuration, credential files or macOS Keychain, invoke Claude CLI, cache or refresh tokens. Check for a separately configured admin account. |
| [WorkBuddy](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/workbuddy.md) | `web` | Uses the www.workbuddy.cn Chrome session or the helper’s configured manual session for billing and cycle requests. Import may require Chrome data and Keychain access. The helper can cache validated sessions in its own Keychain cache. |

Only explicit approval to enable or reauthorize WorkBuddy runs `cookie refresh --provider workbuddy --allow-keychain-prompt`. Scheduled checks omit this grant. QuotaTouch has no fields for keys or cookies. Turning a service off cancels checks and retries and drops its in-memory readings. Removing a card leaves polling active. Disabling a service keeps the provider login and helper cache intact.

The helper runs as your macOS user and inherits the app’s environment. Its configuration can change which account, endpoints, proxy, Keychain items or cached data it uses. It may refresh credentials and write its own files. See the versioned [Codex](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/codex.md) and [Antigravity](https://github.com/steipete/CodexBar/blob/v0.87.0/docs/antigravity.md) source guides. Your providers handle their own request records and retention.

## What stays on the Mac

- The app processes JSON and error output in memory. Responses can include account identifiers. It keeps quota labels, remaining percentages, reset and measurement times, source names and error categories for display. It does not save raw responses, an account database or usage history to disk.
- The app creates `~/Library/Application Support/AgentTouchBar/instance.lock`. The path is shared with earlier Agent Touch Bar builds to prevent duplicate instances. The file contains no quota or login data. Quitting releases the lock even if the empty file remains. Service switches and slots are stored in `UserDefaults` under `QuotaTouchServices`. A manual language preference (`QuotaTouchLanguage`) is stored in standard `UserDefaults` (and cleared when switched back to System Default).
- macOS may retain system diagnostics. A lock acquisition failure produces a generic log entry. The optional `--check` command queries real accounts and prints visible labels, percentages, countdowns and display state to your terminal. Review terminal logs and screenshots before sharing them.

## When checks stop

Enabled services are polled every 60 seconds. Polling stops when all are disabled. During the current run, a login failure pauses automatic checks of that service until a manual refresh or reconnect. A refresh tap, unlock or wake can trigger additional checks. It pauses while locked, asleep, the display is off or the user session is inactive. After resuming, it waits four seconds and may retry failed providers once after another twelve seconds. Refresh taps during an AGY check queue one follow-up. AGY may run an extra check around a reset and retry once if the returned deadline has passed.

**Hide keeps polling active.** Select **Quit QuotaTouch** in the menu bar to stop polling and discard in-memory readings. To uninstall, quit and remove the app. You can then remove its lock file. Removing the app does not sign you out of any provider or delete CodexBar’s own configuration.

## Builds and diagnostics

A source build downloads missing helper archives from GitHub and checks their SHA-256 digests. The included workflow runs tests with simulated data, never invokes the live `--check` command and needs no provider credentials. Its artifacts contain the application, the selected source files and checksums. Please omit account emails, credentials, authentication files and raw helper output from bug reports.
