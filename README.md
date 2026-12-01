<div align="center">

<img src="Resources/nxCompile.svg" alt="nxCompile Icon" width="128" height="128" />

# nxCompile

**Your Switch library, compiled into native macOS apps.**

A clean, native macOS builder for **[nxnative](https://github.com/seedds/nxnative)** and **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml)
[![GitHub Issues](https://img.shields.io/github/issues/LowRezBandit/nxcompile)](https://github.com/LowRezBandit/nxcompile/issues)

</div>

![nxCompile Main Window](Docs/screenshots/main-screen.png)

---

## Drop In. Build Native.

### Zero-Friction Library Scanning
Point nxCompile at your game sources folder and your library organizes itself. It automatically detects `.nsp`, `.xci`, `.nsz`, and `.nup` packages, splits multi-game folders into individual entries, groups Base, Update, and DLC files, and flags when a newer update is ready to build.

### Smart Pipeline, Zero Guesswork
Stop juggling CLI flags and manual prep work. nxCompile auto-detects Switch 1 and Switch 2 titles by Title ID, appends `prod.keys` automatically when required, and normalizes folder or per-title artwork into crisp `1024×1024` rounded-corner macOS icons.

### Built for Batch Builds & Clarity
Build a single game or queue your entire library sequentially—with cancel, retry, and resume support. Watch live color-coded logs as builds progress, filter down to warnings and errors in one click, search across output, and jump straight to any failure.

### Per-Game Control Without Terminal Diving
Fine-tune individual titles without leaving the app. View or override Title IDs, customize output `.app` names, inspect per-title `nxnative` `readme.md` notes, and edit `env.txt` runtime overrides directly in the built-in editor.

### Native macOS. Made for nxLaunch.
Written in pure native Swift and SwiftUI for macOS 14+. Build directly into `/Applications` or a custom library folder, clean up temporary build artifacts in one click, and launch straight into **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)** out of the box.

---

## See It in Action

![Build Queue and Live Logs](Docs/screenshots/build-queue.png)
**Build Queue & Live Logs** — Queue multiple titles with color-coded logs, issue filtering, and instant error navigation

![env.txt Editor](Docs/screenshots/env-editor.png)
**Built-In `env.txt` Editor** — Manage per-title `nxnative` runtime overrides without touching hidden folders

![nxnative README.md Viewer](Docs/screenshots/nxnative-readme.png)
**Game Notes Viewer** — Inspect per-title `nxnative` compatibility and setup notes right alongside your library

![Settings and Environment Diagnostics](Docs/screenshots/settings.png)
**Preflight Diagnostics & Settings** — Validate `nxnative`, Python, `prod.keys`, and output paths before you build

---

## Prerequisites

- **macOS 14.0+** (Sonoma or newer)
- **Xcode & Git** (`xcodebuild` and `git` are required at runtime to build games, as well as to compile from source)
- **Python 3** & a local **[nxnative](https://github.com/seedds/nxnative)** checkout (`scripts/build_ipa_from_nsp.py`)
- **`prod.keys`** (user-provided; required for Switch 1 builds and `nx_extract --contents` scanning)

See [Docs/HOWTO.md](Docs/HOWTO.md#1-installation--initial-setup) for first-time environment setup steps.

---

## Installation (Pre-built Release)

1. Download the latest `.zip` from the **[Releases](https://github.com/LowRezBandit/nxcompile/releases)** page, unzip it, and move **nxCompile.app** to `/Applications`.
2. **Allow the unsigned app in macOS Gatekeeper:** Because the app is not notarized with an Apple Developer ID, macOS will block it on first launch:
   ```bash
   xattr -cr "/Applications/nxCompile.app"
   ```
   *(Or open **System Settings → Privacy & Security** after attempting to launch and click **Open Anyway**.)*

---

## Quick Start (Build from Source)

```bash
git clone https://github.com/LowRezBandit/nxcompile.git
cd nxcompile
./build.sh
```

To build and run the test suite with Swift Package Manager:

```bash
swift build
swift test
```

On first launch, open **Settings** (`⌘,`) to configure your **Game Sources Folder**, **Build Output Location** (`/Applications` or a custom folder), **nxnative Repo Folder**, and **`prod.keys`** path. See [Docs/HOWTO.md](Docs/HOWTO.md) for the complete user guide and [CONTRIBUTING.md](CONTRIBUTING.md) for development guidelines.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

---

## Disclaimer

nxCompile is a frontend utility for **[nxnative](https://github.com/seedds/nxnative)** and a companion to **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**. It does **not** include any copyrighted game files, firmware, or encryption keys (`prod.keys`). You are responsible for supplying your own legally owned game backups and keys.
