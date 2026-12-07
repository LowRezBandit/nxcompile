# Changelog

All notable changes to **nxCompile** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.2.0] - 2026-12-07

### Added

- **Storage Management & Disk Usage Breakdown:** Added a **Storage** popover in the sidebar and per-game **Technical Details** breakdown showing disk space used by source packages, built `.app` bundles, and intermediate build folders (`*_build` / `*_survey`), with one-click cleanup and size estimates before deleting.
- **Automatic Post-Build Folder Cleanup:** Added a **Delete build folders after successful build** option in **Settings → General** (with per-game overrides in **Technical Details**), while always preserving folders from failed or cancelled builds for debugging.
- **Failure Diagnosis & Quick Recovery:** Failed builds now display an inline summary banner above the log explaining common causes (missing `prod.keys`, incomplete Python environment, Xcode tools/license issues, full disk, code-signing errors, or missing `nxnative` scripts) with one-click recovery buttons to open **Build Tools**, **Health Check**, **Delete Build Folders…**, or **Jump to Error**.
- **Quick Finder & `env.txt` Shortcuts:** Added **Reveal in Finder** buttons for built `.app` bundles and source folders in the game header, plus an `env.txt` pill shortcut and leftover build-folder count badges.
- **Example `build.sh` Script:** Added a documented example `build.sh` (`docs/demo-build.sh`) showing how to apply custom patches or mods during a build.

### Changed

- **Streamlined Sidebar & Batch Selection:** Moved **Select All / Deselect All** and a **Clear** button into the sidebar filter bar, added a **Build Outdated** action to the bottom toolbar, and allowed **Build Selected** (`⌘B`) to build multi-highlighted rows directly when no checkboxes are ticked.
- **Clearer Log Scope & Failure Badges:** Renamed log scope tabs to **Game Log** and **Session Log**, added warning icons and exit-code tooltips to **Failed** status pills, and disabled **Follow Active Build** while viewing **Session Log**.
- **Safer `build.sh` Deletion:** Added a **Delete build.sh…** button with confirmation in the `build.sh` editor, and prevented empty `build.sh` files from running or remaining on disk.

## [1.1.0] - 2026-12-07

### Added

- **Custom Build Scripts (`build.sh`):** Drop a `build.sh` script into any game folder (even folders without standard `.nsp`, `.xci`, `.nsz`, or `.nup` files) to run your own build steps instead of the default pipeline, then automatically copy the resulting `.app` to your output folder. Great for applying IPS patches, mods, or custom pre/post-processing steps.
- **Built-in `build.sh` Editor:** View, create, or edit a game's `build.sh` directly inside nxCompile—complete with automatic executable permissions—so you don't have to open Terminal or remember `chmod` commands. Accessible from the **Custom Build** badge, **Technical Details**, or the **Edit / Create build.sh…** menu item.
- **Live Stage Progress & Time Estimates (ETA):** Builds now show per-stage progress and estimated time remaining in both the queue and log view, making it easier to see what a build is doing and roughly when it will finish.
- **Expanded Setup Checks:** Preflight diagnostics now catch more environment and Python configuration issues early, helping prevent mid-build failures.

### Changed

- **Thorough Build Folder Cleanup:** **Delete Build Folders** and **Clean All Build Folders** now also remove leftover `.app.key` files in your game source folders so everything stays tidy.
- **Clearer Setup, Settings & `env.txt` Safeguards:** Refined the onboarding flow, settings layout, and sidebar controls, and added a warning banner to the `env.txt` editor window to help prevent accidental configuration mistakes.

## [1.0.0] - 2026-12-01

### Added

- **Native macOS App:** Initial public release built specifically for macOS 14+ with a clean, responsive SwiftUI interface.
- **Automatic Game Scanning & Update Tracking:** Scans your library for `.nsp`, `.xci`, `.nsz`, and `.nup` files, automatically groups Base games, Updates, and DLC, and flags when a newer update is available compared to your already-built `.app`.
- **Multi-Game Folder Support:** Automatically detects folders containing multiple games and splits them into separate entries so every title can be built cleanly on its own.
- **Per-Game Controls:** Customize builds per title with `Auto`, `Switch 1 (Keys)`, and `Switch 2` platform modes, editable & copyable Title IDs, custom `.app` output names, a built-in `env.txt` editor, and a per-game `readme.md` viewer.
- **Automatic Mac App Icons:** Finds game artwork and formats it into crisp, rounded-corner `1024×1024` macOS icons so built apps look right at home in Finder and Launchpad.
- **Build Queue & Searchable Live Logs:** Queue multiple games to build one after another (with cancel, retry, and resume), follow color-coded live logs, filter down to just warnings/errors with **Issues**, search logs (`⌘F`), adjust text wrapping/font size, and export logs to share when troubleshooting.
- **Guided Setup & One-Click Cleanup:** First-run onboarding, preflight health checks to verify your tools and keys before building, and cleanup actions for temporary build folders and `.app` bundles.
- **User Guides & Automated Releases:** Includes setup documentation (`README.md`, `Docs/HOWTO.md`), contributor guidelines, and automated GitHub testing and macOS release packaging.
