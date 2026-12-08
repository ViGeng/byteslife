<p align="center">
  <img src="assets/AppIcon.svg" width="112" alt="ByteLife app icon">
</p>

<h1 align="center">ByteLife</h1>

<p align="center">A native macOS menu bar app that tracks your digital life in bytes:<br>AI tokens, network, disk, screen time, and input, all under one roof.</p>

<p align="center">
  <img src="docs/screenshots/panel-flow.png" width="360" alt="The ByteLife menu bar panel with per-channel charts and an Enable Input Monitoring button on the Mechanics card">
</p>

ByteLife lives in your menu bar and keeps a running account of the digital side of your day. Click the icon and the **Byte Flow** deck drops down: a live, chart-led dashboard of five channels updating in real time. Behind it sits a double-entry **Ledger** that keeps its own books: every day closes itself at midnight into an immutable receipt you can view, share, save, or print at any time. Everything is measured locally, and the app records counts, never contents.

## The idea

Every day you exchange an enormous amount of information with the digital world: prompts and answers, packets up and down, reads and writes, hours of attention, thousands of keystrokes. ByteLife counts all of those digital footprints and reports them in a single currency, the byte. Seeing that daily volume in one place is a quiet way to sense how much you actually traded with the digital world today. Over time it reads as a rough proxy for the day's output, a productivity indicator you interpret for yourself rather than a score the app hands down.

## Install

```sh
brew tap vigeng/tap
brew install --cask bytelife
```

That is the whole thing. The cask clears the Gatekeeper quarantine on install, so the app opens straight away. ByteLife is ad-hoc signed and not notarized (it is a personal project, not a paid Developer ID build), so if your Homebrew has `HOMEBREW_REQUIRE_TAP_TRUST` set, run `brew trust vigeng/tap` once after tapping.

If you download the zip for [ByteLife 0.10.1](https://github.com/ViGeng/byteslife/releases/tag/v0.10.1) directly, remove the quarantine attribute after installing it.

```sh
xattr -cr /Applications/ByteLife.app
```

Requires macOS 14 (Sonoma) or newer. It runs as a menu bar item with no Dock icon.

## What it tracks

Five core families, each reported in or alongside literal byte counts:

- **Traffic** — network bytes sent and received, with daily totals for Ethernet, individual Wi-Fi networks, and other interfaces.
- **Storage** — disk bytes written and read.
- **Cognition** — AI tokens prompted and generated, read from local Claude Code, Codex CLI, and Gemini CLI logs, broken down by model and session, and valued as a notional dollar cost at pay-as-you-go list prices (a bundled price card with an explicit as-of date; unpriced models are disclosed, never zeroed).
- **Exposure** — time spent in front of an awake display.
- **Mechanics** — keystrokes, clicks, scrolls, and cumulative mouse travel.

Plus a deck of auxiliary accounts kept *also on the books*: energy drawn (measured at the wall via the SMC), the app you focus on most, files touched (counts only, never paths), distinct hosts contacted (salted hashes only, never names), terminal commands run, and a sensor deck of lid opens, wakes, thermals, battery, ambient light, brightness, and audio. Every source that is absent on your machine degrades to an honest "not reporting" state rather than a broken panel.

## Two surfaces

The **panel** is the live view. It opens with current rates and a LIVE toggle. The header shows the day's posted byte volume and the combined traffic and disk rate. Each rate card has a sparkline with its own chart window, from 30 minutes to 24 hours or a custom work window.

The **General Ledger** has two ways to browse your records.

- **By Date** opens a day, week, or month with an overview of Traffic, Storage, Cognition, Mechanics, Exposure, and Other. Open a module for its totals and details. Today's receipt is provisional. Each day closes automatically at midnight into an immutable, hash-stamped receipt. Use **View receipt** to share, save as PDF or image, or print it. The all-time trial balance opens from the sidebar.
- **By Metric** shows daily totals as a trend or a calendar heatmap. Choose a metric and a 30-, 90-, or 365-day window, then page into earlier history. You can open the matching date from the trend or click a recorded day in the heatmap. Days without a sample are shown separately from recorded zero values.

In **By Date**, each **Day** opens with **Working hours**. Select an hour to read its keystrokes, AI tokens and attentive time together. Each row marks its own peak, so you can see whether your busiest typing hour coincided with your heaviest AI usage. [See a sample day.](docs/screenshots/working-hours.png)

**Week** and **Month** open with a comparison against the previous calendar period. Each metric uses only dates with readings in both periods. For example, on Thursday the weekly comparison uses completed days from Monday through Wednesday. The **Matched days** column shows how many of those days contributed to each row. [See a sample week.](docs/screenshots/week-comparison.png)

The **Cognition** view and new receipts show **Cost unavailable** when ByteLife recorded AI usage but cannot price any of it. If it can price some usage, **Priced subtotal** shows the amount covered by the price card.

Under **By Date** → **Day** → **Traffic**, **By connection** shows received, sent, and total bytes for each connection. After you enable Wi-Fi names, a phone hotspot or a 5G router joined over Wi-Fi appears under its network name. Figures include local transfers. Connection history starts when ByteLife begins collecting it. Wi-Fi bytes that cannot be assigned to a name appear under **Unknown Wi-Fi network**.

## Privacy

ByteLife is local-first and records **counts, never contents**.

- There is no network client in the app, so there is nothing to phone home with. You are welcome to confirm that with Little Snitch.
- The installed release keeps its data in `~/Library/Application Support/ByteLife/bytelife.sqlite` on your Mac.
- When you enable Wi-Fi names, ByteLife uses Location Services permission to read the connected network name. The name and its daily byte totals stay in the local database.
- Keystrokes are counted and their key codes discarded; the event tap never sees what you type in password fields by OS design. Hostnames and Bluetooth peripheral names are stored only as salted, non-reversible hashes. File and command activity is counted, never read.
- The app never issues a productivity score or judgment. It reports raw numbers and leaves the meaning to you.

## Permissions

To enable Mechanics, open the menu bar panel and select **Enable Input Monitoring…** on the Mechanics card. If the prompt does not appear, select **Open System Settings**, search for **Input Monitoring**, and enable ByteLife there. You can also use **Reset permission state…** to make macOS show the prompt again.

ByteLife asks for **Location Services** when you select **Enable Wi-Fi names** in the General Ledger. Wi-Fi and Ethernet totals work without Location Services. Bluetooth counting stays dormant until a future release adds an explicit opt-in.

## Building from source

Needs macOS 14+ and a Swift 6 toolchain.

Build, install and open the development app with this command.

```sh
./scripts/install-dev.sh
```

The installer puts `ByteLife Dev.app` in `~/Applications` and restarts the dev app after a rebuild. It shows **DEV** in the menu bar and keeps its own permissions and database. You can choose another directory with `--destination DIRECTORY` or install without opening the app with `--no-launch`.

The installer tries the optional `ByteLife Local` signing identity and automatically uses ad hoc signing if that fails. With ad hoc signing, macOS may ask you to grant permissions again after a rebuild. Setting `BYTELIFE_DEV_SIGN_IDENTITY` to a specific identity makes that identity required.

```sh
swift build           # build the package
swift test            # run the core test suite
./scripts/package-app.sh   # assemble an ad-hoc-signed dist/ByteLife.app
```

Local builds use the nearest release tag when it is available. A source copy without tags uses `VERSION` as a fallback. Pass `--version X.Y.Z` to the packager to select a version explicitly.

The architecture is a small core plus per-metric collectors: one resident menu bar process hosts in-process Swift collector modules behind a shared protocol, each with its own availability state, all writing normalized samples into a local SQLite store with minute and daily rollups. All the logic lives in `Sources/ByteLifeCore/` and is covered by tests; `Sources/ByteLifeApp/` is a thin SwiftUI shell.

## Releasing a version

From a clean `main` checkout containing the changes you want to publish, run the release script with the new version. This example publishes version 0.11.0.

```sh
./scripts/release.sh 0.11.0
```

The script pushes `main` and the version tag together. The tag starts a macOS GitHub Actions job that tests the project and builds a universal app for Apple Silicon and Intel. GitHub publishes the ZIP and its SHA-256 checksum. The local script waits for the job, verifies the asset and updates the Homebrew cask. The maintainer needs Git push access to the app repository and a GitHub CLI login with write access to the tap.

If the local script is interrupted after the push, use `./scripts/release.sh --resume 0.11.0` for that version. If the CI job failed, inspect its logs and rerun it on GitHub before resuming.

## Design and background

The Ledger framing is not decorative. Three of the five families really are paired directional flows (traffic pairs sent against received, storage writes against reads, AI prompted against generated), so debit and credit columns are the data's native shape; the two that do not pair are booked frankly as expense accounts instead of faking a balance. The voice is a competent, faintly weary bookkeeper with dry wit and no moralizing.

- [PLAN.md](PLAN.md) — the living implementation plan, with each iteration's decisions and post-execution notes.
- [CHANGELOG.md](CHANGELOG.md) — the append-only iteration log.
- [docs/design/](docs/design/) — forward-looking design notes, including the multi-device holdings model and agentless SSH collection of remote servers.
- [docs/research/](docs/research/) — the concept exploration behind the Ledger direction: a market landscape scan, a macOS feasibility study, five concept sheets, and the judge panel that scored them.

## Status

ByteLife 0.10.1 makes the Mechanics permission request visible and adds hourly activity, comparisons across weeks and months, and clearer labels for incomplete AI cost estimates. Version 0.10.0 reorganizes the General Ledger by date and metric, adds daily trends and heatmaps, and puts connection totals in Traffic. Traffic, storage, cognition, exposure, and mechanics all collect and render; the Ledger, the self-keeping books, receipts, and the General Ledger window are in place. Version 0.9.0 added the honest numbers: a steady trailing-window token rate on the COGNITION dial, the notional AI dollar cost at list prices, and the BYTELIFE COMPOSITE, a market-style index that compares each day against its own 28-day median instead of pretending tokens and bytes can be added. Version 0.9.1 dropped the reconcile ritual: days close themselves at midnight, historical days backfill in arrears so every recorded day carries a receipt, the open day renders a provisional receipt at any moment, and receipts print. On the roadmap: git and calendar activity, and multi-device support. It has no cloud sync, accounts, goals, streaks, or telemetry, by design.

---

<sub>ByteLife is written with the help of AI (Claude).</sub>
