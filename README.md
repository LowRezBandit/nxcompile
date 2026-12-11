<div align="center">

<img src="Resources/nxCompile.svg" alt="nxCompile Icon" width="128" height="128" />

# nxCompile

A native macOS frontend for building and managing Switch games with [nxnative](https://github.com/seedds/nxnative).

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml)

<br />

<img src="docs/screenshots/main-screen.png" alt="nxCompile Main Window" width="100%" />

</div>

---

## Overview

**[nxnative](https://github.com/seedds/nxnative)** compiles Switch games to run natively on Apple Silicon. **nxCompile** wraps that in a native macOS app so you can manage a full library without running terminal commands yourself.

Point nxCompile at your game folders to scan titles, track updates, and queue batch builds. It works out of the box for newcomers, while power users can tweak game overrides, create custom build scripts, and have full control of the entire build process.

---

### Library Scanning & Update Tracking

Place your Switch 1 or 2 `.nsp`, `.xci`, `.nsz`, or `.nup` files in folders. nxCompile splits multi-game dumps into individual titles, groups games with their updates and DLC, and flags when a newer update is ready to rebuild.

### Flexible Output, Netword & Local Drive Workflows

nxCompile detects Switch 1 and Switch 2 titles automatically, transforms game artwork into beautiful retna display macOS icons, and lets you save your games directly to `/Applications` or any folder you want.

If your source game files live on network storage, you can point nxnative to build on a fast local drive, and even reconnect sleeping network drives automatically.

<p align="center">
  <img src="docs/screenshots/general-settings.png" alt="General Settings and Output Paths" width="75%" />
</p>

### Game Batch Queue & Live Stage Logs

Build a single game or queue your entire library with cancel, retry, and interrupted-queue resume support. Monitor everything step by step with progress and time estimates in real time, filter the logs to warnings or errors, and jump directly to critical errors.

<p align="center">
  <img src="docs/screenshots/build-queue.png" alt="Batch Build Queue and Live Logs" width="85%" />
</p>

### Individual Game Overrides & Compatibility Notes

When a title needs a custom configuration, you can handle it directly inside nxCompile:

- **Built-in `env.txt` & `build.sh` Editors:** Edit each games' `nxnative` environment overrides or custom shell build scripts with automatic execute permissions.
- **Custom `build.sh` Pipelines:** Drop a `build.sh` into any game folder to apply IPS patches, mods, or any custom build steps (see [docs/demo-build.sh](docs/demo-build.sh)).
- **Compatibility Notes & Metadata:** Read a games' `nxnative` `readme.md` notes alongside your library, customize output game names, or override Title IDs before building.

<p align="center">
  <img src="docs/screenshots/build-override.png" alt="Built-in build.sh Editor" width="85%" />
</p>

<p align="center">
  <img src="docs/screenshots/env-editor.png" alt="Built-in env.txt Editor" width="85%" />
</p>

<p align="center">
  <img src="docs/screenshots/nxnative-readme.png" alt="nxnative Compatibility Notes Viewer" width="85%" />
</p>

### Health Check & Storage Management

Verify `nxnative`, Python, Xcode, Metal, and folders in **Settings → Health Check** with one-click repairs. Inspect free drive space and library disk usage from the sidebar, and choose whether to keep all temporary build folders, keep shader caches, or delete them entirely after successful builds.

<p align="center">
  <img src="docs/screenshots/health-check.png" alt="Environment Diagnostics and Settings" width="75%" />
</p>

---

## Works Best with nxLaunch

Built nxnative games work out of the box with **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**, a controller-first macOS game launcher.

<br />

<div align="center">

<a href="https://github.com/LowRezBandit/nxlaunch">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxlaunch/main/Resources/nxLaunch.svg" alt="nxLaunch Icon" width="96" height="96" />
</a>

#### Pair with [nxLaunch](https://github.com/LowRezBandit/nxlaunch)

<a href="https://github.com/LowRezBandit/nxlaunch">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxlaunch/main/docs/screenshots/hero.jpg" alt="nxLaunch TV Launcher" width="75%" />
</a>

<br />

[![View nxLaunch](https://img.shields.io/badge/View_nxLaunch-1663B8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/LowRezBandit/nxlaunch)

</div>

<br />

---

## Installation

### Download Pre-built Binary (Recommended)

1. Download the latest `.zip` from **[Releases](https://github.com/LowRezBandit/nxcompile/releases)**, unzip it, and move **nxCompile.app** to `/Applications`.
2. **Allow the unsigned app in macOS Gatekeeper:** Because the app is not notarized with an Apple Developer ID, clear the quarantine attribute before opening:
   ```bash
   xattr -cr "/Applications/nxCompile.app"
   ```
   _(Alternatively, try opening the app once, then open **System Settings → Privacy & Security** and click **Open Anyway**.)_
3. Open **nxCompile** and complete the onboarding setup (or press **`⌘,`**) to set your **Game Sources Folder**, **Built Games Output**, **[nxnative](https://github.com/seedds/nxnative)** folder, and optional **`prod.keys`**.

> **Build Requirements:** Compiling games via `nxnative` requires **macOS 14.0+**, **Xcode** (`xcodebuild`), **Python 3**, a local **[nxnative](https://github.com/seedds/nxnative)** clone, and `prod.keys` (for Switch 1 titles). Use **Settings → Health Check** to verify your environment. See [docs/HOWTO.md](docs/HOWTO.md) for the full setup guide.

### Build from Source

Requires **macOS 14.0+** and **Xcode** (Swift 6.0+).

```bash
git clone https://github.com/LowRezBandit/nxcompile.git
cd nxcompile
make
make install
```

To build and run the test suite via Swift Package Manager:

```bash
swift build
swift test
```

---

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup and PR guidelines, and [AGENTS.md](AGENTS.md) if you use an AI coding assistant.

---

## License

This project is licensed under the **GNU General Public License v3.0**. See [LICENSE](LICENSE) for details.

---

## Disclaimer

nxCompile is a frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**. It does **not** include any copyrighted game files, firmware, or encryption keys (`prod.keys`). You must supply your own legally owned game backups and keys.

nxLaunch / nxCompile is an independent, open-source project and is not affiliated with, endorsed, or sponsored by Nintendo Co., Ltd. All product names, logos, game titles, screenshots, and artwork shown in this repository are the property of their respective owners and are used solely for illustrative, educational, and compatibility-demonstration purposes.
