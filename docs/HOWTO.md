# nxCompile — How-To Guide

This guide covers setting up, configuring, and using **nxCompile** to build and manage macOS `.app` bundles from `nxnative` game packages.

---

## 1. Installation & Initial Setup

### First Launch (Gatekeeper)

If you downloaded a pre-built `.zip` from GitHub Releases, move **nxCompile.app** to `/Applications`. Because the app is unsigned, macOS Gatekeeper will block it on first launch until you clear the quarantine attribute or allow it in System Settings:

- **Terminal (recommended):**
  ```bash
  xattr -cr "/Applications/nxCompile.app"
  ```
- **System Settings:** Try opening the app once, dismiss the warning, then open **System Settings → Privacy & Security** and click **Open Anyway**.

### Prerequisites & Environment Setup

Before building games for the first time, make sure the required tools are installed:

1. **Xcode & Git:** Install **Xcode** from the Mac App Store (Command Line Tools alone are not enough—`xcodebuild` is required). Open Xcode once to accept the license (or run `sudo xcodebuild -license accept`), and confirm the active developer directory points to Xcode:
   ```bash
   sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   ```
2. **Python 3:** Install via [Homebrew](https://brew.sh) (`brew install python`) or create a `.venv` inside your `nxnative` checkout.
3. **Clone `nxnative`:** Clone [nxnative](https://github.com/seedds/nxnative) locally and follow its README for any required tools or Python dependencies:
   ```bash
   git clone https://github.com/seedds/nxnative.git
   ```
4. **Verify Setup:** Open **Settings → Environment Health Check** in nxCompile to confirm **NXNative Repository**, **Game Sources Folder**, **Python 3**, and **Xcode & Git CLI Tools** all pass.

### Settings

On first launch, an **Onboarding** sheet walks you through the required paths (and you can inspect setup health anytime via **Settings → Environment Health Check**). Open **Settings** (`⌘,`) to configure:

- **General Settings:**
  - **Game Sources Folder:** Root directory containing one subfolder per game (e.g. `~/Games/_sources`).
  - **Build Output Location:**
    - **Applications (`/Applications`):** Places built `.app` bundles directly in `/Applications/<Game Name>.app`.
    - **Custom Folder:** Places built `.app` bundles in a named subfolder: `<Custom Folder>/<Game Name>/<Game Name>.app`.
  - **Post-Build Cleanup:** Optionally remove temporary `*_build` / `*_survey` folders automatically after a successful build (failed or cancelled builds are always preserved for debugging).
- **Nxnative Build Tools:**
  - **NXNative Repo Folder:** Path to your local `nxnative` checkout containing `scripts/build_ipa_from_nsp.py` (uses `.venv/bin/python3` if present, otherwise `python3` from `PATH`), plus an **Update NXNative** action to pull updates.
  - **Switch 1 Keys (`prod.keys`):** Path to your `prod.keys` file, used for Switch 1 builds (`-k`) and `nx_extract --contents` metadata scanning.
  - **App Signing Identity (`--mac-sign`):** Optional code-signing identity passed to `nxnative`.
  - **Extra PATH:** Colon-separated paths prepended to `PATH` during builds (e.g. `/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin`).

---

## 2. Source Folder Layout & Icons

Create one subfolder per game inside your **Game Sources Folder**, and place its package files (`.nsp`, `.xci`, `.nsz`, `.nup`) inside:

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

- **Supported filenames (in priority order):** `icon`, `cover`, `game`, `game-icon`, `game-cover`, and legacy `1024-mac` (falling back to any supported image file in the folder).
- **Supported formats:** `.png`, `.jpg`, `.jpeg`, `.webp`, `.heic`, `.avif`, and `.icns`.
- **Multi-game folders:** Provide per-title icons named `<name>-<TITLE_ID>.<ext>` (e.g. `icon-0100111111110000.png`, `cover-0100111111110000.jpg`) or `<TITLE_ID>.<ext>`, falling back to the shared folder icon.
- **Automatic processing:** Any square/non-rounded or differently sized image (e.g. `2000×2000` `.jpg` or `.png`) is automatically scaled/cropped and masked to a standard `1024×1024` macOS rounded-corner PNG before passing `--icon` to `nxnative`. Existing `1024×1024` PNGs with transparent corners are passed through as-is.
- **Add or replace from the UI:** Click or drag-and-drop an image directly onto the Game Card icon slot to save a normalized `1024×1024` icon (with an option to trash or keep the previous icon file).

---

## 3. Game Card Metadata & Controls

Selecting a game in the sidebar opens its **Game Card** at the top of the detail pane:

- **Title, Rename & Technical Details:**
  - Click the **pencil** button next to the game title to customize the output `.app` name (`--app-name`)—useful for split multi-game entries or matching an existing `.app` whose name differs from its source folder.
  - Click the **`ⓘ` Technical Details** button to view `Info.plist` toolchain metadata (`NXNative Commit`, `Build Chain`, `Bundle ID`, `Last Duration`), per-game disk usage breakdown, `env.txt` / `build.sh` shortcuts, and per-game post-build cleanup overrides.
- **Build Artifact Info:**
  - `App v<version>`: Version of the currently built `.app` bundle (from `Contents/Info.plist`).
  - `v<version> → <update> available`: Shown in orange when a newer update package is detected in the source folder.
  - `Size: <bytes> · Built: <date>`: Disk size and modification date of the built `.app` (hover for duration, commit, and build chain), plus a **Reveal in Finder** button next to each built app.
- **Platform, Title ID & Override Chips:**
  - **`Switch 1` / `Switch 2`:** Autodetected when the Title ID starts with `0400` or `.nup` sources are present; `Switch 2` builds omit `-k prod.keys`.
  - **`Title ID:` & Copy Button:** Displays the detected (or overridden) 16-character hex Title ID (`--title-id`), or `Title ID: Not Set` if none was found. Click the chip to set/clear an override, or click the copy icon to copy the Title ID.
  - **`NXNative README` / `Untested`:** When `nxnative/dm/games/<TITLE_ID>/readme.md` exists, click **NXNative README** to view compatibility notes in a read-only sheet; otherwise an **Untested** badge notes that the title has not been tested in `nxnative` yet.
  - **`env.txt` & `Custom Build`:** Shown as clickable chips when a non-empty `env.txt` override or `build.sh` script is configured for the game.
- **Source Files List:**
  - Lists all detected `.nsp`, `.xci`, `.nsz`, and `.nup` files with `Base`, `Update`, `DLC`, or `Source` badges, version tags, and a **Reveal in Finder** button for the source folder.

---

## 4. Multi-Game Packages

When a source folder contains multiple `Title IDs` (detected via `nx_extract --contents` or base package headers):

1. nxCompile automatically splits the folder into separate game entries (`<Folder>::<TitleID>`), each passing its own `--title-id` to `scripts/build_ipa_from_nsp.py`.
2. Base, Update, and DLC packages are grouped to their matching game using the 13-character Title ID prefix.
3. Use the **pencil** button next to each entry's title to give each game its own `.app` name (e.g. `Super Macho Galaxy` and `Super Macho Galaxy 2`).

---

## 5. `env.txt` & Custom `build.sh` Overrides

### Editing `env.txt`

NXNative reads per-title environment overrides from:

```text
~/Library/Application Support/nxnative/<TITLE_ID>/env.txt
```

To edit a game's `env.txt`:

1. Click the **`env.txt`** chip on the Game Card, open **Technical Details (`ⓘ`)**, or choose **Edit env.txt…** from the **`...` More Actions** menu / sidebar context menu (requires a Title ID).
2. Edit the contents in the built-in editor and click **Save** (parent folders are created automatically; saving empty/whitespace-only content deletes `env.txt`), or click **Reveal in Finder** to open its location.

### Custom `build.sh` Scripts

To override the standard `nxnative` pipeline (for example, to apply IPS patches or 60 FPS mods—see [docs/demo-build.sh](demo-build.sh)):

1. Choose **Edit / Create build.sh…** from the **`...` More Actions** menu, **Technical Details (`ⓘ`)**, or the **Custom Build** chip on the Game Card.
2. Edit and save the script in the built-in editor (executable permissions `+x` are applied automatically; saving empty content or clicking **Delete `build.sh`…** removes it).
3. When `build.sh` is present in a game's source folder, nxCompile runs it instead of `scripts/build_ipa_from_nsp.py` and moves any resulting `.app` to your configured output folder.

---

## 6. Building, Queueing, Logs & Cleanup

- **Single & Batch Builds:** Click **Build** on the Game Card, check games in the sidebar and click **Build Selected (`⌘B`)** (if no checkboxes are ticked, **Build Selected** builds the highlighted rows), or click **Build Outdated** to queue games with newer updates or missing builds.
- **Build Queue:** Watch live stage progress and timers (`Elapsed …` in the header for total queue time; `Elapsed … · ~… left` per active row). You can cancel individual or all builds, **Retry All** incomplete (failed, cancelled, and stopped) items in order, **Clear Succeeded** or **Clear All Finished**, click any row to inspect its log, or resume/discard an interrupted queue on relaunch.
- **Logs & Failure Diagnosis:** Switch between **Game Log** and **Session Log**, toggle **Issues** to filter down to errors and warnings, search (`⌘F`), or copy/save logs. Failed builds show an inline diagnosis banner with quick-recovery actions (such as opening Settings, Health Check, Delete Build Folders, or jumping to the error line).
- **Storage & Cleanup:** Open the sidebar **Storage** popover to see volume free space and library disk usage, or use the **`...` More Actions** menu (and context menu) to **Launch .app**, **Reveal .app in Finder**, **Move Built .app to Trash**, or **Delete Build Folders** (which removes `*_build` / `*_survey` directories and leftover `.app.key` files).

---

## 7. Developer Notes

- **Project Structure:** Swift Package Manager target (`Package.swift`) with `Sources/App`, `Sources/Models`, `Sources/Services`, `Sources/Views`, and `Tests/`.
- **Packaging:** `make` builds the release binary and outputs `dist/nxCompile.app` (overridable via `APP_OUT`).
- **Testing:** Run `swift test` (uses the Swift `Testing` framework).
