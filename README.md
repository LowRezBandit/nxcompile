<div align="center">

<img src="Resources/nxCompile.svg" alt="nxCompile Icon" width="128" height="128" />

# nxCompile

### Your Switch library. Native on Mac.

A fast, native macOS frontend for **[nxnative](https://github.com/seedds/nxnative)**—turning your Switch dumps, updates, and DLC into native Apple Silicon apps, ready for **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml)

<br />

<img src="docs/screenshots/showcase-hero.jpg" alt="nxCompile Main Window" width="100%" />

</div>

---

## No terminal required. Just your games.

**[nxnative](https://github.com/seedds/nxnative)** compiles Switch games to run natively on Apple Silicon. **nxCompile** wraps that entire pipeline in a clean, native macOS app—so you can scan a whole library, track updates and DLC, and queue batch builds with a single click.

---

## Drop in your games. Watch your library organize itself.

Point nxCompile at your Switch 1 or Switch 2 `.nsp`, `.xci`, `.nsz`, or `.nup` game files. Multi-game dumps split into individual titles automatically, base games group cleanly with their updates and DLC, and cover art transforms into Retina-ready macOS app icons.

- **Instant Warm Startup:** Cached library snapshots load your entire collection immediately—even when a network drive is offline.
- **Smart Rebuild Alerts:** nxCompile flags when a newer update, newly added DLC, or an updated `nxnative` toolchain is ready.

---

## Local SSDs. Network drives. Your rules.

- **Direct & Custom Output:** Save built games directly to `/Applications` or any custom folder—with optional flat layout and Retina-ready macOS app icons.
- **Fast Scratch Builds for NAS Shares:** Keep source dumps on SMB network storage while pointing intermediate builds to a fast local SSD, with automatic drive reconnect on launch.
- **Smart Cleanup:** Choose to keep all intermediate files, keep only shader caches, or clean up automatically after every successful build.

<p align="center">
  <img src="docs/screenshots/showcase-library-storage.jpg" alt="Library Output, Network Drives, and Storage Cleanup" width="72%" />
</p>

---

## Queue one game. Or your entire library.

- **Batch Queue:** Build a single title or drag and drop dozens at once with per-game stages, elapsed time, live ETAs, multi-select cleanup, retry, and interrupted-queue restart.
- **Live Stage Logs:** Switch between **Game Log** and **Session Log**, filter to warnings or errors, jump straight to the line that needs attention, and expand guided troubleshooting steps on failures.
- **Update & DLC Tracking:** Automatically detects new updates, newly added DLCs, or newer `nxnative` toolchains so you always know what to rebuild.

<p align="center">
  <img src="docs/screenshots/showcase-queue-logs.jpg" alt="Batch Build Queue and Live Stage Logs" width="80%" />
</p>

---

## Total control when a game needs it.

When a title calls for custom tweaks, everything lives right inside nxCompile:

- **Built-in `build.sh` & `env.txt` Editors:** Customize per-game `nxnative` environment overrides or write custom shell pipelines with automatic execute permissions.
- **Mods & Patches:** Drop a `build.sh` into any game folder to apply IPS patches, mods, or custom post-build steps (see [docs/demo-build.sh](docs/demo-build.sh)).
- **Compatibility Notes:** Read each title's `nxnative` `readme.md` notes right alongside your library, and customize output names or Title IDs before building.

<p align="center">
  <img src="docs/screenshots/showcase-overrides.jpg" alt="Built-in build.sh Editor, env.txt Editor, and Compatibility Notes" width="100%" />
</p>

---

## One-click health check.

Verify `nxnative`, Xcode, Metal, Python, and `prod.keys` in **Settings → Health Check** with clear diagnostics and one-click repairs—plus live sidebar storage tracking for your source, output, and build volumes.

<p align="center">
  <img src="docs/screenshots/showcase-health-check.jpg" alt="Environment Health Check" width="100%" />
</p>

---

## Better Together: nxCompile + nxLaunch

Once your games are built, pair them with **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**—a sleek, controller-first TV launcher for macOS. Every game you build in **nxCompile** is auto-detected by **nxLaunch**, ready to pick up and play from the couch.

<p align="center">
  <img src="docs/screenshots/showcase-nxlaunch.jpg" alt="Build with nxCompile and Play in nxLaunch" width="100%" />
</p>

<div align="center">

<a href="https://github.com/LowRezBandit/nxlaunch">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxlaunch/main/Resources/nxLaunch.svg" alt="nxLaunch Icon" width="72" height="72" />
</a>

**Ready for the big screen?**

[![View nxLaunch](https://img.shields.io/badge/Get_nxLaunch_on_GitHub-1663B8?style=for-the-badge&logo=github&logoColor=white)](https://github.com/LowRezBandit/nxlaunch)

</div>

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
