<div align="center">

<img src="Resources/nxCompile.svg" alt="nxCompile Icon" width="128" height="128" />

# nxCompile

Turn your Switch library into native macOS apps—without the CLI friction.

[![Platform](https://img.shields.io/badge/macOS-14%2B-blue.svg)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange.svg)](https://swift.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![CI](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml/badge.svg)](https://github.com/LowRezBandit/nxcompile/actions/workflows/ci.yml)
[![GitHub Issues](https://img.shields.io/github/issues/LowRezBandit/nxcompile)](https://github.com/LowRezBandit/nxcompile/issues)

<br />

<img src="docs/screenshots/main-screen.png" alt="nxCompile Main Window" width="100%" />

</div>

---

## Stop Wrestling CLI Commands. Start Building.

**[nxnative](https://github.com/seedds/nxnative)** makes running Switch games natively on Apple Silicon possible—**nxCompile** makes managing a whole library effortless. Instead of manually tracking update versions, hunting down hidden `nxnative` folders, or re-running terminal commands when a build fails, point nxCompile at your Switch library and build macOS `.app` games in minutes.

Built for anyone who want one-click convenience by default and full under-the-hood control when a game needs custom tweaks.

---

### Automatic Library Cataloging

Drop your Switch game into one folder and let nxCompile sort the chaos. It automatically splits multi-game archives into individual titles, pairs Base games with their latest Updates and DLC, and flags titles that have a newer patch ready to rebuild.

### Smart Switch 1 & 2 Build Pipelines

nxCompile detects Switch 1 and Switch 2 titles automatically, passes the right flags to `nxnative`, and converts game artwork into crisp, beautiful macOS icons. Built games drop straight into `/Applications` or your custom library folder—ready to launch immediately.

<p align="center">
  <img src="docs/screenshots/general-settings.png" alt="General Settings and Output Paths" width="75%" />
</p>

### Batch Queue & Live Stage Logs

Queue a single game or compile your entire library overnight with cancel and retry support. Follow stage-by-stage progress and ETA estimates in real time, filter color-coded logs to warnings or errors in one click, and jump straight to the failing step.

<p align="center">
  <img src="docs/screenshots/build-queue.png" alt="Batch Build Queue and Live Logs" width="85%" />
</p>

### Power-User Escape Hatches Built In

When a title needs more than the default pipeline, you never have to leave the app:

- **Inline `env.txt` & `build.sh` Editors:** Create, edit, and reveal per-game `nxnative` environment overrides or custom shell pipelines right inside nxCompile—with executable permissions (`chmod +x`) handled automatically.
- **Custom `build.sh` Overrides:** Need IPS patches, 60 FPS mods, or custom pre/post-processing? Drop a `build.sh` into any game folder to take over the build (see the [Animal Crossing: New Horizons 60fps example](docs/demo-build.sh)).
- **Built-in Compatibility Notes:** Read per-title `nxnative` `readme.md` instructions side-by-side with your library without repo diving, customize output `.app` names, or override Title IDs before compiling.

<p align="center">
  <img src="docs/screenshots/build-override.png" alt="Built-in build.sh Editor" width="85%" />
</p>

<p align="center">
  <img src="docs/screenshots/env-editor.png" alt="Built-in env.txt Editor" width="85%" />
</p>

<p align="center">
  <img src="docs/screenshots/nxnative-readme.png" alt="nxnative Compatibility Notes Viewer" width="85%" />
</p>

### Preflight Diagnostics & One-Click Cleanup

Catch missing dependencies, broken `nxnative` paths, or `prod.keys` issues before you waste time on a failed compile—and purge temporary build artifacts in a single click.

<p align="center">
  <img src="docs/screenshots/settings.png" alt="Environment Diagnostics and Settings" width="75%" />
</p>

---

## Works Best with nxLaunch

Compile to your games folder, then lean back on the couch. Output `.app` bundles work out of the box with **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**, a controller-first TV launcher for macOS.

<br />

<div align="center">

<a href="https://github.com/LowRezBandit/nxlaunch">
  <img src="https://raw.githubusercontent.com/LowRezBandit/nxlaunch/main/Resources/nxLaunch.svg" alt="nxLaunch Icon" width="96" height="96" />
</a>

#### Pair with [nxLaunch](https://github.com/LowRezBandit/nxlaunch) for Couch Play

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

No Xcode or build tools are required just to install and run **nxCompile**:

1. Download the latest `.zip` from the **[Releases](https://github.com/LowRezBandit/nxcompile/releases)** page, unzip it, and move **nxCompile.app** to `/Applications`.
2. **Allow the unsigned app in macOS Gatekeeper:** Because the app is not notarized with an Apple Developer ID, clear the quarantine attribute before opening:
   ```bash
   xattr -cr "/Applications/nxCompile.app"
   ```
   _(Alternatively, open **System Settings → Privacy & Security** after attempting to launch and click **Open Anyway**.)_
3. Open **nxCompile**, press **`⌘,`** to open **Settings**, and point it to your **Game Sources Folder**, **Build Output Location**, **[nxnative](https://github.com/seedds/nxnative)** checkout, and **`prod.keys`**.

> **Note on Compiling Games:** While `nxCompile.app` runs out of the box on macOS 14.0+, the underlying `nxnative` build pipeline requires **Python 3**, **Xcode** (`xcodebuild`), a local **[nxnative](https://github.com/seedds/nxnative)** repository, and your **`prod.keys`** file to compile Switch games. Use the built-in **Diagnostics** tab in Settings to verify your setup—see [docs/HOWTO.md](docs/HOWTO.md) for details.

### Build from Source

Requires **macOS 14.0+** and **Xcode** (Swift 6.0+).

```bash
git clone [https://github.com/LowRezBandit/nxcompile.git](https://github.com/LowRezBandit/nxcompile.git)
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

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup and PR guidelines, and [AGENTS.md](AGENTS.md) if you use an AI coding assistant.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.

---

## Disclaimer

nxCompile is a companion frontend for **[nxnative](https://github.com/seedds/nxnative)** and **[nxLaunch](https://github.com/LowRezBandit/nxlaunch)**. It does **not** include any copyrighted game files, firmware, or encryption keys (`prod.keys`). You must supply your own legally owned game backups and keys.
