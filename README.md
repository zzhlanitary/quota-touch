# QuotaTouch

English · [简体中文](README.zh-CN.md) · [Privacy](PRIVACY.md) · [Changelog](CHANGELOG.md)

**Put your MacBook Pro’s Touch Bar back to work as a live AI quota dashboard.**

**QuotaTouch** shows remaining quotas and reset countdowns on the MacBook Pro Touch Bar. Enable services separately and choose up to three of five cards. All enabled services remain in the menu bar.

<p align="center">
  <img src="docs/macbook-pro-touch-bar.jpg" width="640" alt="Photo of a MacBook Pro Touch Bar showing 95% remaining for Gemini, with 4 hours and 17 minutes until reset">
</p>

## Why use it

- **Ready out of the box** — A lightweight native Swift / AppKit app with [CodexBarCLI 0.87.0](https://github.com/steipete/CodexBar/tree/v0.87.0) built in. No BetterTouchTool, MTMR, or separate CodexBar setup required.
- **Clear at a glance** — Shows remaining allowance with battery-style color cues (**orange at ≤ 25%**, **red at ≤ 10%**). Tap a group to expand its countdowns side by side.
- **Quiet and battery-friendly** — Automatically pauses on lock, display sleep, system sleep, and user switching. Tap **Hide** anytime to return to your app’s Touch Bar controls, and reopen from the Control Strip QuotaTouch icon.
- **Bilingual (English & Chinese)** — Automatically follows your macOS language, or switch live anytime from the menu bar (**Language**).
- **Private by design** — No developer backend, no analytics, and no raw responses or history written to disk. See [Privacy](PRIVACY.md) for full details.

## More previews

**Multi-service layout** · Antigravity C/G, WorkBuddy and Claude Code with sample readings.

![Three services side by side](docs/multi-service.png)

**Two-row overview** · Each window shows the period and remaining percentage above its countdown.

![Five-hour and weekly quotas for Codex, Gemini and C/G](docs/dual-row/normal.png)

**Per-window alerts** · Only the affected windows change color.

![Codex weekly in orange and Gemini five-hour in red](docs/dual-row/warning.png)

**Weekly only** · When Codex reports only a weekly quota it fills the space beside the name.

![Weekly-only Codex](docs/dual-row/codex-weekly.png)

These previews use sample data. Download the [interactive prototype](docs/dual-row/index.html) and open it locally to try the details and back controls.

> Note: The screenshots above were captured in Chinese mode. QuotaTouch automatically displays in English on English macOS systems, and you can switch languages anytime from the menu bar (**Language → System Default / 简体中文 / English**).

## Get started in 3 steps

> **Requirements**: A MacBook Pro with a physical Touch Bar running macOS 14 or later. Universal 2 binaries cover both Intel and Apple silicon (previous builds hardware-tested on an Intel `MacBookPro16,2` running macOS 14.8.9; M1/M2 real-device feedback is welcome).

1. **Sign in to the services you use**
   Sign in to the services you plan to enable. Use your local Codex login. Antigravity requires the signed-in agy CLI. See below for Claude Code and WorkBuddy.
2. **Download and install**
   Use `dist/QuotaTouch-0.5.2-universal.zip` after local packaging, or check [Releases](https://github.com/zzhlanitary/quota-touch/releases) for available downloads. Quit any previous version, unzip the archive and drag `QuotaTouch.app` into **Applications**. If you’re upgrading from Agent Touch Bar, remove the old `AgentTouchBar.app` after installing QuotaTouch.
3. **Launch**
   On a clean install, Manage Services opens automatically. Approve a service to start checking and fill free slots. Reopen settings from the QuotaTouch icon in the menu bar.

## Manage Services and Touch Bar slots

- **Installation and upgrades** — A clean install starts with no checks. An existing instance lock file with no saved service settings restores Codex, Gemini and C/G. Claude Code and WorkBuddy start off.
- **Detection and connection** — Detect again checks common app and CLI locations only. You can enable an undetected service. Connected requires a valid reading. If authorization expires, follow the service-specific sign-in instructions and click Reconnect.
- **Antigravity** — Install the [official Google CLI](https://antigravity.google/download) 1.5.22 or later. Check quota with `agy usage --json` and run `agy login` if signed out. Gemini and C/G use the CLI account. The desktop app alone cannot supply live quota. Click Detect again and Reconnect after installation.
- **AGY refresh** — Each check uses the CLI independently of the desktop quota page. Taps during a check queue one follow-up. QuotaTouch may recheck AGY near a reset. Expand a card or open the menu to see tenths of a percent. The menu shows the check time. Provider updates may lag.
- **Claude Code** — Sign in using `claude auth login` for local OAuth. Claude Code quota is independent of Antigravity’s shared Claude/GPT pool.
- **WorkBuddy (experimental)** — Sign in to [Plans & usage](https://www.workbuddy.cn/profile/plans-usage) in Chrome. Keychain approval may be requested when enabling the service. The card shows remaining and total credits. If the total is missing, it shows only the balance without percentage warnings. A dash means unknown reset time. Rewards already count toward the main balance.
- **Left, Center, Right** — Choosing an existing card swaps slots. Select None to clear a slot. One or two cards expand automatically. Clear all slots for menu-only operation. Gemini and C/G share one check. The app saves your choices and preserves them on rescans.
- **Stop checks** — Switching a service off cancels its requests and retries. All switches off stops polling. Hiding or unassigning cards keeps checks running.

Claude Code and WorkBuddy have been tested with sample data only. Live-account checks and hardware verification of this build are pending. See [Privacy](PRIVACY.md).

<details>
<summary>Blocked by macOS on first launch, or want to verify the download? (Click to expand)</summary>

- **Allow on first launch (only needed once)**: Prebuilt copies are ad hoc signed and not notarized by Apple, so macOS may warn that the app cannot be verified or appears damaged when downloaded from a browser. Choose any option below:
  1. **System Settings**: Try opening the app once, dismiss the alert, then open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
  2. **Terminal one-liner** (if macOS doesn’t show the *Open Anyway* button): After moving the app to Applications, run:
     ```sh
     xattr -dr com.apple.quarantine /Applications/QuotaTouch.app
     ```
  3. **Build locally**: Prefer building it yourself? Follow [Build from source](#build-from-source) below—local builds aren’t quarantined by macOS.
- **Optional SHA-256 check**: Put `QuotaTouch-0.5.2-universal.zip` and `QuotaTouch-0.5.2-SHA256SUMS.txt` in the same folder and compare the printed digest with the `universal.zip` entry:

  ```sh
  shasum -a 256 QuotaTouch-0.5.2-universal.zip
  ```

</details>

## Quick guide

| Label / button | What it does |
| --- | --- |
| **Codex** / **Gemini** / **C/G** | Tap a group to expand its countdowns. Tap the name on the left to go back. C/G is Antigravity’s shared Claude/GPT pool. |
| **5h** / **Wk** / **Day** | Up to two windows per group, with five-hour and weekly quotas first. The menu bar lists every window and local reset time. |
| **2h30m** / **6d22h** | Time until reset in hours and minutes or days and hours. A dash on the second row means the reset time is unknown. |
| **↻** / **···** | Tap `↻` to refresh now; `···` means a check is running. |
| **Hide** | Hide the strip and restore the current app’s Touch Bar. Tap the QuotaTouch icon → **Show Quota Bar** to reopen. |

**Colors & refresh rhythm:**
- Each window has its own alert color in both views (**≤ 25% orange**, **≤ 10% red**).
- Checks run every 60 seconds and pause automatically when locked, asleep, display-off, or switched away. Four seconds after resuming (giving Wi-Fi time to settle), it refreshes—and retries failed network checks once 12 seconds later.
- Stale readings show **Stale** below the name (for example after a failed check, a delayed timestamp, or a passed reset time), while keeping orange/red low-quota colors visible.
- **Hide** keeps background checks running. Choose **Quit QuotaTouch** in the menu bar to stop everything and quit.

## Troubleshooting

- **Nothing shows up on the Touch Bar?**
  Click the menu bar QuotaTouch icon → **Show Quota Bar**. Cross-app Touch Bar display relies on private macOS APIs that may change with OS updates; the menu bar view always works as a fallback. If only the menu works, please include your Mac model and macOS version when reporting an issue.
- **Seeing N/A or stuck on Stale?**
  Open the menu bar dropdown to see the last measurement time and error category (such as expired login, network failure, or a missing or outdated agy CLI). Once fixed, tap **↻**.
- **Numbers don’t match your expected account?**
  Check which account CodexBarCLI is reading. If multiple accounts are returned for the same provider, the app refuses to guess—you can inspect the rules in [Sources/Quota.swift](Sources/Quota.swift).
- **How do I uninstall?**
  Quit from the menu bar and delete `QuotaTouch.app`. Uninstalling does not sign you out of Codex or Antigravity or remove your existing provider configs (see [Privacy](PRIVACY.md) for the lock file path).

## Build from source

Requires macOS with Swift 6 (Xcode or Command Line Tools). Quit any running copy, then run:

```sh
bash build.sh
open dist/QuotaTouch.app
```

<details>
<summary>Build flags, tests, and CI packaging details (Click to expand)</summary>

- **Build options**:
  - `bash build.sh` — Runs offline parser & runtime tests, fetches/verifies pinned SHA-256 `CodexBarCLI` archives, compiles Universal 2 (`x86_64` + `arm64`), and verifies the signed bundle. For offline builds, place both `CodexBarCLI-v0.87.0-macos-*.tar.gz` archives in `vendor/`.
  - `bash build.sh --native` — Builds only your current architecture (faster and half the size for local use).
  - `bash build.sh --stage` — Keeps a separate verified copy under `build/verified.*/` without touching `dist/`.
- **Optional layout test** (runs in a graphical session with no account login required):

  ```sh
  bash scripts/test-layout.sh
  ```

- **Physical Touch Bar self-check**: Quit the regular app and run `dist/QuotaTouch.app/Contents/MacOS/QuotaTouch --check` (queries real accounts and prints quota/display info—review before sharing).
- **Local release packaging** (after a Universal 2 build):

  ```sh
  bash scripts/check-version.sh
  bash scripts/package.sh
  ```

- **GitHub Actions**: [.github/workflows/build.yml](.github/workflows/build.yml) runs on branch pushes, pull requests, `v*` tags (matching `Info.plist`, e.g. `v0.5.2`), and manual dispatch with no provider logins needed. Download the **Universal2** artifact from the run summary for the app ZIP, source ZIP, and checksums.

</details>

---

MIT licensed — see [LICENSE](LICENSE) and [NOTICES](NOTICES). Touch Bar integration was informed by [MTMR](https://github.com/Toxblh/MTMR), and quota reading is powered by [CodexBar](https://github.com/steipete/CodexBar).
