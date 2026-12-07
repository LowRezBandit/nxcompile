<div align="center">

<img src="Resources/nxCompile.svg" alt="nxCompile Icon" width="128" height="128" />

# nxCompile

A native macOS GUI builder for **[nxnative](https://github.com/seedds/nxnative)** and **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml)
[![GitHub Issues](https://img.shields.io/github/issues/LowRezBandit/nxcompile)](https://github.com/LowRezBandit/nxcompile/issues)

</div>

![nxCompile Main Window](docs/screenshots/main-screen.png)

nxCompile wraps the `nxnative` build process in a lightweight and fast SwiftUI interface so you can organize your library and compile your Switch games into native macOS `.app` bundles without managing CLI flags or hidden folders.

---

## Features

### Automatic Library Organization

Point nxCompile at your game folder to scan and catalog all your Switch roms. It splits multi-game roms into separate titles, groups Base, Update, and DLC packages together, and flags titles that have a newer update available to rebuild.

### Automated & Custom Build Pipelines

Automatically detects Switch 1 and Switch 2 games, passes the required arguments to `nxnative`, and converts game artwork into native macOS `.icns` app icons.

For titles that need IPS patches, mods, or custom pre/post-processing, override the default `nxnative` build process with a `build.sh` script into the game folder (even without standard package files), and copies the resulting `.app` to your games folder.

Example `build.sh` script: **[Animal Crossing - New Horizons 60fps Patch](docs/demo-build.sh)**

Builds output directly to `/Applications` or a custom directory ready for **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**.

<div align="center">
<img src="docs/screenshots/general-settings.png" alt="General Settings" width="400" />
</div>

### Batch Queue, Stage Progress & Live Logs

Compile single games or queue your entire library with support for canceling, retrying, and resuming builds. Track the build progress and estimated time remaining in both the queue and log view, filter real-time color-coded logs to warnings or errors in one click, and jump straight to failed steps.

<div align="center">
<img src="docs/screenshots/build-queue.png" alt="Build Queue and Live Logs" width="600" />
</div>

### Per-Game Configuration & Notes

- **Built-in `env.txt` & `build.sh` Editors:** Create, edit, and reveal per-title `nxnative` runtime environment overrides or custom `build.sh` scripts directly in the app—with executable permissions (`chmod`) handled automatically for `build.sh`.
- **Compatibility Notes & Overrides:** Read per-title `nxnative` `readme.md` setup notes alongside your library, customize output `.app` names, or override Title IDs before building.

![env.txt Editor](docs/screenshots/env-editor.png)
![nxnative README.md Viewer](docs/screenshots/nxnative-readme.png)

### Environment Diagnostics & Cleanup

Run diagnostics to catch environment, Python 3, `nxnative`, `prod.keys`, and output path issues before starting a build, and clear temporary build folders in one click.

<div align="center">
<img src="docs/screenshots/settings.png" alt="Settings and Environment Diagnostics" width="400" />
</div>

---

## Companion App: nxLaunch

Games built with nxCompile work out of the box with **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**, a fullscreen TV-mode launcher for macOS.

<div align="center">
<a href="https://github.com/LowRezBandit/nxlaunch">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxlaunch/main/docs/screenshots/hero.jpg" alt="nxLaunch Screenshot" width="75%" />
</a>
</div>
<div align="center">
<a href="https://github.com/LowRezBandit/nxlaunch">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxlaunch/main/Resources/nxLaunch.svg" alt="nxLaunch" width="96" height="96" />
</a>
</div>

#### Works best with [nxLaunch](https://github.com/LowRezBandit/nxlaunch)

A fullscreen TV-mode launcher for nxnative and nxCompile games.

[![View nxLaunch](https://img.shields.io/badge/View_nxLaunch-1663B8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/LowRezBandit/nxlaunch)

</div>

---

## Prerequisites

- **macOS 14.0+** (Sonoma or newer)
- **Xcode & Git** (`xcodebuild` and `git` are required at runtime to compile `.app` bundles, as well as to build nxCompile from source)
- **Python 3** & a local **[nxnative](https://github.com/seedds/nxnative)** checkout (`scripts/build_ipa_from_nsp.py`)
- **`prod.keys`** (user-provided; required for Switch 1 builds and `nx_extract --contents` scanning)

See [docs/HOWTO.md](docs/HOWTO.md#1-installation--initial-setup) for initial environment setup.

---

## Installation

### Pre-built Release

1. Download the latest `.zip` from the **[Releases](https://github.com/LowRezBandit/nxcompile/releases)** page, unzip it, and move **nxCompile.app** to `/Applications`.
2. **Bypass Gatekeeper:** Because the app is not notarized with an Apple Developer ID, clear the quarantine attribute before opening:
   ```bash
   xattr -cr "/Applications/nxCompile.app"
   ```
   _(Alternatively, open **System Settings → Privacy & Security** after attempting to launch and click **Open Anyway**.)_

### Build from Source

```bash
git clone [https://github.com/LowRezBandit/nxcompile.git](https://github.com/LowRezBandit/nxcompile.git)
cd nxcompile
make
make install
```

To build and run tests via Swift Package Manager:

```bash
swift build
swift test
```

On first launch, open **Settings** (`⌘,`) to set your **Game Sources Folder**, **Build Output Location**, **nxnative Repo Folder**, and **`prod.keys`** path. See [docs/HOWTO.md](docs/HOWTO.md) for the full user guide and [CONTRIBUTING.md](CONTRIBUTING.md) for development guidelines.

---

## License & Disclaimer

Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

nxCompile is a frontend utility for **[nxnative](https://github.com/seedds/nxnative)** and a companion to **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**. It does not include copyrighted game files, firmware, or encryption keys (`prod.keys`). You must supply your own legally owned game backups and keys.
