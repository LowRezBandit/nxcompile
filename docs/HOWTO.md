# nxCompile — How-To Guide

**nxCompile** is a macOS app for building and managing playable Mac games from Switch game packages using `nxnative`.

---

## Contents

**User Guide**
- [1. Getting Started](#1-getting-started)
  - [First Launch (Gatekeeper)](#first-launch-gatekeeper)
  - [Required Tools](#required-tools)
- [2. Settings Overview](#2-settings-overview)
  - [General](#general)
  - [Build Tools](#build-tools)
  - [Health Check](#health-check)
- [3. Adding Games & Icons](#3-adding-games--icons)
  - [Icons](#icons)
- [4. Building, Queueing, Logs & Storage](#4-building-queueing-logs--storage)
- [5. Using Network & External Drives (SMB / NAS)](#5-using-network--external-drives-smb--nas)

**Advanced & Technical Reference**
- [6. Multi-Game Packages & Title IDs](#6-multi-game-packages--title-ids)
- [7. `env.txt` & Custom `build.sh` Overrides](#7-envtxt--custom-buildsh-overrides)
- [8. Settings-to-`nxnative` Flag Reference](#8-settings-to-nxnative-flag-reference)
- [9. Developer Notes](#9-developer-notes)

---

# Part 1 — User Guide

## 1. Getting Started

### First Launch (Gatekeeper)

If you downloaded a pre-built `.zip` from GitHub Releases, move **nxCompile.app** into `/Applications`. Because the app is unsigned, macOS will block it on first launch until you allow it:

- **Terminal (recommended):**
  ```bash
  xattr -cr "/Applications/nxCompile.app"
  ```
- **System Settings:** Try opening the app once, dismiss the warning, then open **System Settings → Privacy & Security** and click **Open Anyway**.

### Required Tools

Before building your first game, make sure these are installed:

1. **Xcode & Git:** Install **Xcode** from the Mac App Store. Open Xcode once to accept the license (or run `sudo xcodebuild -license accept`), and point macOS to it:
   ```bash
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   ```
2. **Python 3:** Install via [Homebrew](https://brew.sh) (`brew install python`) or use a virtual environment inside your `nxnative` folder.
3. **Clone `nxnative`:** Download [nxnative](https://github.com/seedds/nxnative) to your Mac and follow its README for any required dependencies:
   ```bash
   git clone https://github.com/seedds/nxnative.git
   ```
4. **Verify Setup:** On first launch, an **Onboarding** sheet walks you through your folders. You can check your setup anytime in **Settings (`⌘,`) → Health Check**.

---

## 2. Settings Overview

Open **Settings** (`⌘,`) to choose where your files live and how games are built.

### General

- **Game Sources**
  - **Game Sources Folder:** The folder containing one subfolder per game (e.g. `~/Games/_sources` or a folder on your NAS).
  - **Reconnect network drives on launch:** Automatically tries to wake sleeping network/SMB shares when nxCompile opens. Leave this off if you often open nxCompile away from your home network.
- **Built Games Output**
  - **Applications:** Saves built games directly into `/Applications` so they appear alongside your other Mac apps.
  - **Custom Folder:** Saves built games to any folder you choose (such as an external SSD).
    - **Subfolder layout (default):** `<Custom Folder>/<Game Name>/<Game Name>.app`
    - **Flat layout (`Save games directly in folder without a named subdirectory`):** `<Custom Folder>/<Game Name>.app`
    - Changing this setting applies to **new builds**—existing built games stay where they are until rebuilt or moved, and nxCompile still detects them.
- **Intermediate Build Files**
  - **Intermediate Build Folder:** Choose where temporary working files live while a game is being built:
    - **Inside Source Folder (default):** Keeps temporary folders inside each game's source folder.
    - **Custom Folder:** Uses a separate folder (recommended on a **fast local SSD** if your game dumps live on a network drive).
  - **After Successful Build:**
    - **Keep All (default):** Keeps all temporary files for the fastest rebuilds.
    - **Keep Shader Cache Only:** Keeps compiled shaders while requesting smaller temporary files where supported *(on Mac APFS drives, built games still share cloned files with temporary folders)*.
    - **Delete All:** Removes temporary build folders after a build finishes *(shared APFS space already used by the finished game stays in use until the game is deleted)*.
    - Failed or cancelled builds always keep their temporary folders for troubleshooting. You can also override this per game in **Technical Details (`ⓘ`)**.
  - **Delete Existing Build Folders…:** Manually deletes existing temporary build folders across your library after showing their size.
- **Actions**
  - **Reset Settings…:** Restores all folders and build tool settings to defaults.
  - **Rescan Library:** Refreshes your game list and built games.

### Build Tools

- **Nxnative Folder:** Path to your local `nxnative` folder, with branch/commit info and an **Update Nxnative** button to pull the latest version.
- **Switch 1 Keys (`prod.keys`):** Optional path to your `prod.keys` file (needed for Switch 1 games; Switch 2 games build without it).
- **App Signing Identity (Optional):** Optional local macOS signing certificate name.
- **Additional Tool Folders (PATH):** Extra colon-separated folders searched for tools like Homebrew or Python.

### Health Check

Checks that your `nxnative` folder, game/output/build drives, Xcode, Metal toolchain, Homebrew, Python packages, and optional keys are ready. Use **Re-check** or **Repair All** to fix common environment issues automatically.

---

## 3. Adding Games & Icons

Create one subfolder per game inside your **Game Sources Folder**, and place its game files (`.nsp`, `.xci`, `.nsz`, `.nup`) inside:

```text
_sources/
├── Diablo 2 Resurrected/
│   ├── icon.png
│   ├── Diablo II Resurrected [0100726014352000][v0].nsp
│   └── Diablo II Resurrected [0100726014352800][v2293760](1.0.35).nsp
└── Super Macho Galaxy 1 + 2/
    ├── icon-010099C022B96000.jpg
    ├── icon-0100FD8022DAA000.png
    └── Super Macho Galaxy [010099C022B96000][v0] + Super Macho Galaxy 2 [0100FD8022DAA000][v0].xci
```

### Icons

- **Recommended size:** **1024 × 1024 px** (square PNG) for ultra-crisp Retina icons without upscaling.
- **Supported names (in priority order):** `icon`, `cover`, `game`, `game-icon`, `game-cover`, and `1024-mac` (or any supported image file in the folder).
- **Supported formats:** `.png`, `.jpg`, `.jpeg`, `.webp`, `.heic`, `.avif`, and `.icns`.
- **Automatic sizing:** Any square or oversized image is automatically resized and rounded into a standard Mac app icon.
- **Add or replace in the app:** Click or drag-and-drop an image directly onto the Game Card icon slot (you can choose to trash or keep the previous icon).

---

## 4. Building, Queueing, Logs & Storage

- **Game Card:** Select any game in the sidebar to see its version, available updates, source files, and compatibility README (when available). Click the **pencil** icon next to the title to customize the built game's name, or click **`ⓘ` Technical Details** for disk usage and per-game overrides.
- **Single & Batch Builds:**
  - Click **Build** on the Game Card to build one game.
  - Tick checkboxes in the sidebar and click **Build Selected (`⌘B`)** (if none are ticked, it builds the highlighted rows).
  - Click **Build Outdated** to queue games with newer updates or missing builds.
- **Build Queue:** Watch live progress and estimated time remaining, cancel individual or all builds, **Retry All** failed/cancelled items, or resume an interrupted queue when reopening nxCompile.
- **Logs & Troubleshooting:** Switch between **Game Log** and **Session Log**, filter to **Issues** (errors and warnings), or search (`⌘F`). When a build fails, an inline banner suggests quick fixes.
- **Storage & Cleanup:**
  - Click **Storage** in the sidebar to see drive free space and library disk usage.
  - Because macOS shares disk space between built games and temporary build folders on APFS drives, deleting temporary folders only frees space not already used by the built game.
  - Use **`...` More Actions** (or right-click a game) to **Launch .app**, **Reveal .app in Finder**, **Move Built .app to Trash**, or **Delete Build Folders**.

---

## 5. Using Network & External Drives (SMB / NAS)

- **Best Performance Setup:** Keep your game dumps on your NAS/SMB share, set **Intermediate Build Folder** to a local SSD, and set **Built Games Output** to `/Applications` or a local SSD.
- **Disconnected Drives:** If an external or network drive isn't mounted, nxCompile protects your `/Volumes/` folder from stray stub directories and shows **Reconnect Drive**, **Open Network in Finder**, and **Retry Scan** / **Settings…**.
- **Auto-Wake on Launch:** Turn on **Reconnect network drives on launch** in **Settings → General** if you want nxCompile to wake sleeping SMB shares automatically using saved macOS drive bookmarks.

---

# Part 2 — Advanced & Technical Reference

## 6. Multi-Game Packages & Title IDs

When a source folder contains multiple `Title IDs` (detected via `nx_extract --contents` or base package headers):

1. nxCompile splits the folder into separate game entries (`<Folder>::<TitleID>`), each passing its own `--title-id` to `scripts/build_ipa_from_nsp.py`.
2. Base, Update, and DLC packages are grouped to their matching game using the 13-character Title ID prefix.
3. For multi-game folders, provide per-title icons named `<name>-<TITLE_ID>.<ext>` or `<TITLE_ID>.<ext>`, and use the **pencil** button on each entry to give each game a distinct `.app` name.
4. Platforms (`Switch 1` / `Switch 2`) are auto-detected from Title IDs (`0400...`) or `.nup` sources; click the **Title ID** chip on the Game Card to set or clear a manual override.

---

## 7. `env.txt` & Custom `build.sh` Overrides

### Editing `env.txt`

NXNative reads per-title environment overrides from:

```text
~/Library/Application Support/nxnative/<TITLE_ID>/env.txt
```

1. Open the editor via the **`env.txt`** chip on the Game Card, **Technical Details (`ⓘ`)**, or **`...` More Actions → Edit env.txt…** (requires a Title ID).
2. Save your changes (parent folders are created automatically; saving empty content deletes `env.txt`).

### Custom `build.sh` Scripts

To override the standard `nxnative` pipeline (e.g., to apply IPS patches or 60 FPS mods—see [docs/demo-build.sh](demo-build.sh)):

1. Choose **Edit / Create build.sh…** from **`...` More Actions**, **Technical Details (`ⓘ`)**, or the **Custom Build** chip.
2. Save in the built-in editor (`+x` permissions are applied automatically; saving empty content or clicking **Delete `build.sh`…** removes it).
3. When `build.sh` exists in a game's source folder, nxCompile executes `/bin/bash build.sh` in that folder instead of `scripts/build_ipa_from_nsp.py` and moves any resulting `<AppName>.app` from the source folder to your configured output folder.

---

## 8. Settings-to-`nxnative` Flag Reference

For standard builds, nxCompile invokes `scripts/build_ipa_from_nsp.py` (using `.venv/bin/python3` if present, otherwise `python3` from `PATH`) with `--platform mac-app --progress json` plus:

| UI Setting | Flag Passed to `build_ipa_from_nsp.py` |
| --- | --- |
| Built Games Output | `-o <targetDir>` (`/Applications`, `<Custom>/<Game>`, or `<Custom>` in flat layout) |
| Intermediate Build Folder (Custom) | `--build-root <path>` |
| After Successful Build (`Keep Shader Cache Only`) | `--no-keep-extracted` |
| Custom Game Name (pencil icon) | `--app-name <name>` |
| Detected / Overridden Title ID | `--title-id <TITLE_ID>` |
| Switch 1 Keys (`prod.keys`, omitted for Switch 2) | `-k <prod.keys>` |
| Game Icon (normalized `1024×1024` PNG) | `--icon <path>` |
| App Signing Identity | `--mac-sign <identity>` |

Built `.app` metadata (`CFBundleShortVersionString`, `CFBundleIdentifier`, `LSMinimumSystemVersion`, `DMCommit`, `DMChain`, `DMTitleID`) is read from `Contents/Info.plist`.

---

## 9. Developer Notes

- **Project Structure:** Swift Package Manager target (`Package.swift`) with `Sources/App`, `Sources/Models`, `Sources/Services`, `Sources/Views`, and `Tests/`.
- **Packaging:** `make` builds the release binary and outputs `dist/nxCompile.app` (overridable via `APP_OUT`).
- **Testing:** Run `swift test` (uses Apple's `Testing` framework).
