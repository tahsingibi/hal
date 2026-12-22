<p align="center">
  <img src="Resources/icon-512.png" width="128" height="128" alt="Hâl icon">
</p>

<h1 align="center">Hâl</h1>

<p align="center">
  A <b>personal status board</b> in your macOS menu bar.<br>
  Your quotas, prayer times, focus, calendar, health and payments in one panel.
</p>

<p align="center">
  <a href="https://github.com/tahsingibi/hal/releases/latest"><img src="https://img.shields.io/github/v/release/tahsingibi/hal?label=release&color=2f81f7" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-111" alt="Apple Silicon and Intel">
  <img src="https://img.shields.io/badge/license-MIT-111" alt="MIT license">
</p>

<p align="center">
  <a href="https://github.com/tahsingibi/hal/releases/latest/download/Hal.dmg"><b>Download (DMG)</b></a>
  &nbsp;·&nbsp; <a href="https://hal.sungur.dev/?lang=en">Website</a>
  &nbsp;·&nbsp; <a href="README.md">Türkçe</a> · <b>English</b>
</p>

---

## Features
- **One menu bar item:** the next prayer time, agent status and quotas rotating with their logos. Its width is fixed, so it never shifts as values change.
- **Quotas:** Claude, Codex, Grok and Google Antigravity (`agy`) quotas read straight from their CLIs. Plan, time to reset, Codex reset credits.
- **Agent sessions:** which project Claude Code and Codex are working in, for how long, and whether they're waiting on you. Click a row to bring its window forward.
- **Personal:** Today board, week summary, day close; automatic focus tracking; prayer times and tracking; workouts, meds and supplements, water and protein; subscriptions and bills.
- **System:** Keep awake, display brightness, per-app volume, battery and power.
- **Markdown:** Open .md files from Tools › Markdown, switch to editing with ⌘E and save with ⌘S. To open all .md files in Hâl by double-clicking in Finder, choose Settings › Markdown › **Set as default for .md**.
- **Tools:** Video downloader (yt-dlp), Homebrew, updates, ports, cleaning mode, window switcher.
- **Modular:** Turning a module off also stops its data source and notifications.
- No Dock icon. Turkish and English interface, switches instantly. Updates through Sparkle.

Try the whole panel in the live demo at [hal.sungur.dev](https://hal.sungur.dev/?lang=en).

## Install
1. Download the DMG from the [latest release](https://github.com/tahsingibi/hal/releases/latest) and drag **Hal** to Applications.
2. If macOS says it can't be opened on first launch: System Settings › Privacy & Security › **Open Anyway**
   (Hâl isn't notarized by Apple; you only need to do this once).
3. Pick the modules you want to start with on the welcome screen. You can change them later in Settings › Features.

Permissions are only requested when you turn on the feature that needs them: calendar for Calendar,
Accessibility for jumping to a session's window, the window switcher and cleaning mode, system audio
recording for per-app volume.

## Usage
Click the menu bar item to open the panel. The six tabs at the top are **Personal**, **Quotas**, **Calendar**,
**System**, **Tools** and **Controls**; reorder or hide them in Settings › Menu bar. Right-click for refresh,
settings, tools, cleaning mode and keep awake. The pin keeps the panel open, `Esc` closes it.

```
◔ 19:20  ●  ✳ 41%
```

- **Prayer time:** the next prayer time next to the Hâl logo.
- **Agent dot:** a thin ring when idle, green while Claude Code or Codex works, orange with "?" when it asks
  you something or waits for approval.
- **Quota:** enabled providers rotate every 3.5 seconds; orange above 80%, red above 95%.

### Markdown and window switching

Drop one or more files into **Tools › Markdown** or open them with ⌘O. Reading mode displays headings,
tables, task lists, quotes, code blocks and links. Use ⌘E to switch between source and preview.
Press ⌘N for a new document, ⌘S to save or ⇧⌘S to save a copy under another name.

In Finder, choose **Open With › Hâl** for a single file. For all .md files, choose
**Settings › Markdown › Set as default for .md** and confirm if macOS asks.

Zoom from 50% to 300% with **⌘+** and **⌘−**, the toolbar controls or a trackpad pinch.
Click the percentage or press **⌘0** to reset. Each window keeps its own zoom level across reading and editing.

Use ⌘Tab to return to Hâl while Settings or Markdown is open. Close the last window to return to menu bar mode.
Starting with 1.4.1, release notes follow the language selected in Hâl. Sparkle’s system buttons may need a relaunch.

<details>
<summary><b>Modules</b></summary>

| Module | What it does |
|---|---|
| Today | Summary rows from enabled modules; click a row to open its page. Also the week summary and Day Close, which fills in the last 4 days. |
| Focus | Counts time automatically while an app from `focusApps` is in front and the Mac isn't idle. Browser URLs are never read. |
| Quotas | Claude (`claude` control protocol), Codex (`codex app-server`), Grok (`~/.grok/auth.json`), Antigravity (`agy usage`) and custom sources. No percentage, no made-up number. |
| Prayer | Times from `api.aladhan.com` once a city is chosen. Mark prayers, daily count and streak. |
| Calendar | Today's remaining events. Access is only requested through a button. |
| Health | Workout plan and streak, med and supplement doses, water and protein. |
| Payments | Subscriptions, bills and instalments; a notification before renewal. |

Records live in `~/Library/Application Support/Hal/` with 400 days of history.
</details>

<a id="privacy"></a>

<details>
<summary><b>Privacy: what does Hâl read?</b></summary>

Hâl is not sandboxed. Markdown files are processed on your Mac. If you choose to load a remote image, Hâl requests it from the image host.

| What | From | Never read |
|---|---|---|
| Claude quota | `claude` CLI; the Claude app's `plan-usage-history.json` as a fallback | Keychain, chats |
| Codex quota | `codex app-server` | `auth.json`, chats |
| Agent sessions | `~/.claude*/projects`, `~/.codex/sessions` | Prompts, replies, tool output |
| Grok quota | `~/.grok/auth.json` | Browser cookies, management keys |
| Antigravity quota | `agy usage --json`; checking doesn't use up quota | Google session, chats |
| Prayer times | `api.aladhan.com`, once a city is chosen | No location permission requested |
| Calendar | EventKit, once allowed | — |
| Cleaning mode | Accessibility | Any key besides the Esc counter |
| Markdown | Files you open and local images they reference | Remote images are requested only when you choose to load them |
| Sound mixer | Playing processes | Nothing is recorded |
</details>

<details>
<summary><b>Notifications</b></summary>

Settings › Notifications. Permission is requested when you turn one on; each event is notified once.
At prayer time or 5–30 minutes before · quota reset or threshold · day close reminder · daily summary ·
med doses · subscription renewals.
</details>

## Development
```bash
./build.sh                          # build Hal.app into this folder (doesn't copy to Applications)
./build.sh --dmg                    # also dist/Hal.dmg and its SHA-256
python3 scripts/localize.py --check # translation coverage and format arguments
./scripts/verify-settings.sh        # settings, shortcut, power and localization tests
```

| Folder | Contents |
|---|---|
| `Sources` | SwiftUI app; module registry in `Modules.swift`, state in `AppStore.swift` |
| `Sources/Views` | panel, settings and module views |
| `Resources` | icons, `tr.lproj` and `en.lproj` strings |
| `Tests` | Markdown, settings, power reading and localization tests |
| `scripts` | localization, icon, verification and release scripts |

`build.sh` signs with the first Apple Development or Developer ID certificate in the keychain (override with
`HAL_SIGN_IDENTITY`); without one it signs ad-hoc. The display name is **Hâl**; file name and bundle ID use
plain ASCII: `Hal.app`, `dev.sungur.Hal`.

**New module:** add a `case` to `ModuleKind`, its pages in `AppStore.pages(for:)`, its board rows in
`AppStore.summaryLines(for:)` and, if needed, an `Alert` in `Modules.swift`.

**Releasing:** bump `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist` and add notes to
`Sources/Changelog.swift`. Build the DMG with `./build.sh --dmg` and the Sparkle zip from the app inside it;
sign the zip with `.build/sparkle/bin/sign_update --account Hal` and write the signature to `appcast.xml`.
Attach the DMG, SHA-256 and zip to a `vX.Y.Z` release. Before publishing, run `./scripts/localize-appcast.sh` to generate
`appcast-tr.xml` and `appcast-en.xml`. Commit all three feeds together. Older clients use
`appcast.xml`. The website always downloads the latest DMG.

<details>
<summary><b>Release notes</b></summary>

The full list is in Settings › What's New and on [Releases](https://github.com/tahsingibi/hal/releases).

- **1.5.0** · Google Antigravity (`agy`) in Quotas: weekly usage and renewal time.
- **1.4.1** · Markdown zoom, ⌘Tab access to Markdown windows and release notes in the selected app language.
- **1.4.0** · Markdown viewer and editor, a default app option for .md files and ⌘Tab support while Settings is open.
- **1.3.2:** The window switcher checks keyboard listener availability before taking over macOS shortcuts.
- **1.3.1:** Fixed-width menu bar item; order is prayer time · agent dot · quota. Support card and links in About.
- **1.3.0:** One menu bar item, agent status, sessions under their provider, Today summary.
- **1.2.0:** Quotas straight from the CLIs, Codex reset credits, new cleaning mode, reorganized Settings.
- **1.1.0:** Power panel, keep-awake rules, Homebrew, sound mixer, updates.
- **1.0.0:** First release.
</details>

## License and notes
- [MIT](LICENSE). Sparkle ships under its own license.
- Claude, Codex, Grok and Google Antigravity are trademarks of their owners. Hâl is an independent project, not affiliated with them.

Made by [Tahsin Sungur](https://sungur.dev) · [@tahsingibi](https://x.com/tahsingibi). If it helps you,
[buy me a coffee](https://buymeacoffee.com/tahsingibi).
