# QuotaTouch

English · [简体中文](README.zh-CN.md) · [Privacy](PRIVACY.md) · [Changelog](CHANGELOG.md)

**Put your MacBook Pro’s Touch Bar back to work as a live AI quota dashboard.**

Hitting a rate limit mid-flow is frustrating. **QuotaTouch** keeps your remaining **Codex** and **Google Antigravity** quotas right above your keyboard: glance down to see what’s left, or tap a service to check when each window resets.

<p align="center">
  <img src="docs/macbook-pro-touch-bar.jpg" width="640" alt="Photo of a MacBook Pro Touch Bar showing 95% remaining for Gemini, with 4 hours and 17 minutes until reset">
</p>

## Why use it

- **Ready out of the box** — A lightweight native Swift / AppKit app with [CodexBarCLI 0.86.0](https://github.com/steipete/CodexBar/tree/v0.86.0) built in. No BetterTouchTool, MTMR, or separate CodexBar setup required.
- **Clear at a glance** — Shows remaining allowance with battery-style color cues (**orange at ≤ 25%**, **red at ≤ 10%**). Tap any service to cycle through every window and its reset countdown.
- **Quiet and battery-friendly** — Automatically pauses on lock, display sleep, system sleep, and user switching. Tap **Hide** anytime to return to your app’s Touch Bar controls, and reopen from the Control Strip gauge icon.
- **Bilingual (English & Chinese)** — Automatically follows your macOS language, or switch live anytime from the menu bar (**Language**).
- **Private by design** — No developer backend, no analytics, and no raw responses or history written to disk. See [Privacy](PRIVACY.md) for full details.

## More previews

**Home strip (example)** — Both services side by side with quick refresh and hide controls:

![Example home strip showing Codex weekly at 72% and Antigravity 5h Gemini at 61%, C/G at 45% plus 2 more windows](docs/touch-bar.svg)

**Tap for window details** — See exact percentages and reset countdowns:

![Codex has 98% of its weekly quota left and resets in 6 days and 22 hours](docs/codex-weekly.png)

![Gemini has 95% of its weekly quota left and resets in 6 days and 22 hours, window 3 of 4](docs/antigravity-weekly.png)

> Note: The screenshots above were captured in Chinese mode. QuotaTouch automatically displays in English on English macOS systems, and you can switch languages anytime from the menu bar (**Language → System Default / 简体中文 / English**).

## Get started in 3 steps

> **Requirements**: A MacBook Pro with a physical Touch Bar running macOS 14 or later. Universal 2 binaries cover both Intel and Apple silicon (hardware-tested on an Intel `MacBookPro16,2` running macOS 14.8.9; M1/M2 real-device feedback is welcome).

1. **Sign in to the services you use**
   Sign in normally—Codex uses the ChatGPT login available to CodexBarCLI, and Antigravity works best with its desktop app open and signed in. Both services are checked independently, so using just one works fine too.
2. **Download and install**
   Download [`QuotaTouch-0.3.1-universal.zip`](https://github.com/zzhlanitary/quota-touch/releases/download/v0.3.1/QuotaTouch-0.3.1-universal.zip) from the [v0.3.1 release](https://github.com/zzhlanitary/quota-touch/releases/tag/v0.3.1). Quit any previous version, unzip the archive and drag `QuotaTouch.app` into **Applications**. If you’re upgrading from Agent Touch Bar, remove the old `AgentTouchBar.app` after installing QuotaTouch.
3. **Launch**
   Open the app—the quota strip appears on your Touch Bar and a gauge icon shows up in the menu bar (where you can always see every window and its local reset time). It does not add a login item.

<details>
<summary>Blocked by macOS on first launch, or want to verify the download? (Click to expand)</summary>

- **Allow on first launch (only needed once)**: Prebuilt copies are ad hoc signed and not notarized by Apple, so macOS may warn that the app cannot be verified or appears damaged when downloaded from a browser. Choose any option below:
  1. **System Settings**: Try opening the app once, dismiss the alert, then open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
  2. **Terminal one-liner** (if macOS doesn’t show the *Open Anyway* button): After moving the app to Applications, run:
     ```sh
     xattr -dr com.apple.quarantine /Applications/QuotaTouch.app
     ```
  3. **Build locally**: Prefer building it yourself? Follow [Build from source](#build-from-source) below—local builds aren’t quarantined by macOS.
- **Optional SHA-256 check**: Put `QuotaTouch-0.3.1-universal.zip` and `QuotaTouch-0.3.1-SHA256SUMS.txt` in the same folder and compare the printed digest with the `universal.zip` entry:

  ```sh
  shasum -a 256 QuotaTouch-0.3.1-universal.zip
  ```

</details>

## Quick guide

| Label / button | What it does |
| --- | --- |
| **Codex** / **AGY** | Shows remaining percentages. Tap to open details; in details, **tap the right side to cycle windows, tap the left side to go back**. |
| **5h** / **Day** / **Wk** | 5-hour, daily, or weekly window (missing windows are omitted). |
| **C/G** / **+2** | Shared Claude/GPT pool in Antigravity; `+2` means two more windows are available on tap. |
| **Min** | Shown when Touch Bar width is tight—displays the lowest remaining window so text never clips. |
| **↻** / **···** | Tap `↻` to refresh now; `···` means a check is running. |
| **Hide** | Hide the strip and restore the current app’s Touch Bar. Tap the gauge icon → **Show Quota Bar** to reopen. |

**Colors & refresh rhythm:**
- The home strip is colored by each service’s lowest known window (**≤ 25% orange**, **≤ 10% red**); details follow the selected window.
- Checks run every 60 seconds and pause automatically when locked, asleep, display-off, or switched away. Four seconds after resuming (giving Wi-Fi time to settle), it refreshes—and retries failed network checks once 12 seconds later.
- Stale readings show a **Stale** prefix (for example after a failed check, a delayed timestamp, or a passed reset time), while keeping orange/red low-quota colors visible.
- **Hide** keeps background checks running. Choose **Quit QuotaTouch** in the menu bar to stop everything and quit.

## Troubleshooting

- **Nothing shows up on the Touch Bar?**
  Click the menu bar gauge icon → **Show Quota Bar**. Cross-app Touch Bar display relies on private macOS APIs that may change with OS updates; the menu bar view always works as a fallback. If only the menu works, please include your Mac model and macOS version when reporting an issue.
- **Seeing N/A or stuck on Stale?**
  Open the menu bar dropdown to see the last measurement time and error category (such as expired login, network failure, or Antigravity not open). Once fixed, tap **↻**.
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
  - `bash build.sh` — Runs offline parser & runtime tests, fetches/verifies pinned SHA-256 `CodexBarCLI` archives, compiles Universal 2 (`x86_64` + `arm64`), and verifies the signed bundle. For offline builds, place both `CodexBarCLI-v0.86.0-macos-*.tar.gz` archives in `vendor/`.
  - `bash build.sh --native` — Builds only your current architecture (faster and half the size for local use).
  - `bash build.sh --stage` — Keeps a separate verified copy under `build/verified.*/` without touching `dist/`.
- **Optional layout test** (runs in a graphical session with no account login required):

  ```sh
  bash scripts/swift.sh Sources/QuotaButton.swift tests/Layout.swift -o build/layout-test
  build/layout-test
  ```

- **Physical Touch Bar self-check**: Quit the regular app and run `dist/QuotaTouch.app/Contents/MacOS/QuotaTouch --check` (queries real accounts and prints quota/display info—review before sharing).
- **Local release packaging** (after a Universal 2 build):

  ```sh
  bash scripts/check-version.sh
  bash scripts/package.sh
  ```

- **GitHub Actions**: [.github/workflows/build.yml](.github/workflows/build.yml) runs on branch pushes, pull requests, `v*` tags (matching `Info.plist`, e.g. `v0.3.1`), and manual dispatch with no provider logins needed. Download the **Universal2** artifact from the run summary for the app ZIP, source ZIP, and checksums.

</details>

---

MIT licensed — see [LICENSE](LICENSE) and [NOTICES](NOTICES). Touch Bar integration was informed by [MTMR](https://github.com/Toxblh/MTMR), and quota reading is powered by [CodexBar](https://github.com/steipete/CodexBar).
