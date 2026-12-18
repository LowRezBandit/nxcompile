# Changelog

All notable changes to **nxCompile** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.6.0] - 2026-12-18

### Added

- **Drag & Drop from Game List to Build Queue:** Drag single or multiple highlighted games directly from the game list into an empty, staged, or active Build Queue, with cursor-anchored stacked previews and positional insertion indicators.
- **Build Queue Multi-Select & Keyboard Actions:** Select multiple queue items with `Cmd + click` or `Shift + click`, navigate with `Up`/`Down` arrows, remove selected items with `Delete`, use bulk **Retry Selected** / **Remove Selected** context menu actions, or **Move to Top** on queued rows.
- **Detailed Failure Troubleshooting Steps:** Build failure banners now include a collapsible **Troubleshooting steps** list with actionable recovery guidance and a quick **Reveal Source Folder** button for file-access errors.

### Changed

- **Inline Interrupted Queue Restoration:** Removed the interrupted-queue notification banner; interrupted builds now restore directly into the queue as **Stopped** (with their inline **Retry** button) alongside remaining queued items and a **Restart Queue** header action.
- **Streamlined Build Queue & Context Menus:** Consolidated idle queue header controls to **Start Queue** / **Retry All** and **Clear**, renamed ambiguous **Stage** / **Add** context menu actions to **Build Selected** and **Add Selected to Queue**, and hid **Check** / **Uncheck Selected** when not applicable.
- **Instant Session Log on Queue Start:** Clicking **Start Queue** or **Restart Queue** immediately switches the Build Log to the **Session Log** so live output is visible regardless of sidebar selection.
- **Eager Cached Game Sizes & Smooth Scrolling:** Preserved cached `.app` sizes across scans, populated missing bundle sizes in the background, and added a zero-I/O in-memory thumbnail fast path to eliminate scroll stutter.

### Fixed

- **Game List Drag Freeze & Selection:** Replaced `List(selection:)` with a `LazyVStack` and AppKit `NSDraggingSource` overlay to eliminate `NSTableView` `mouseDown` hangs, unclickable row gaps, and cursor-offset drag previews.
- **Clean Child Process Termination on Quit:** Terminates the active build process tree synchronously on **Cmd + Q** so orphaned `python3` / `nx_extract` processes do not hold file locks across restarts.
- **Build Selected, Build Single & Active-Queue Drop Ordering:** Choosing **Build Selected** or **Build `<Game>`** with staged items prioritizes those items at the top of the queue, and dropping at the top of an active queue inserts immediately after the building item.
- **Pill Layout Stability & Error Misdiagnosis:** Normalized sidebar capsule pill padding to prevent row height shifts, and fixed Python tracebacks containing `build_ipa_from_nsp.py` from being misdiagnosed as missing NXNative scripts.

## [1.5.0] - 2026-12-17

### Added

- **Instant Warm Startup & Offline Library Cache:** Persists a versioned library snapshot (`library_snapshot.json`) so cached games appear immediately on launch and remain browsable with a non-blocking **Reconnect Drive** / **Retry Scan** banner when a network source volume is unmounted.
- **Icon Thumbnail Cache:** Downscales and caches game cover thumbnails in `~/Library/Caches/nxCompile/icons/` asynchronously, eliminating eager full-size image decoding during library scans.
- **Toolchain Freshness Indicator:** Compares each built `.app` bundle's `DMChain` and `DMCommit` against the active `nxnative` checkout, showing an informational **Toolchain updated** pill in the Game Card and commit-distance details in the toolchain tooltip.

### Changed

- **Parallel Single-Pass Library Scanner:** Scans game folders concurrently with bounded parallelism, reduces each folder to a single directory read with prefetched attributes, caches `.nup` package headers, and defers recursive `.app` bundle size calculations until a game is inspected.
- **UI Copy Refinements:** Polished Settings and library status copy.

### Fixed

- **New DLC & Update File Detection:** Detects newly added `.dlc` packages and unversioned or same-version `.update` files dropped into a built game's folder after the `.app` was created.
- **`prod.keys` Auto-Discovery Edge Cases:** Rejects directories and symlinks during `prod.keys` validation, resolves `<dir>/prod.keys` when a folder path is saved or set via environment variables, and re-runs auto-discovery during preflight checks.

## [1.4.0] - 2026-12-10

### Added

- **Direct Output & Flat Custom Layout:** Standard builds write directly to the configured output folder (`-o`). Custom output folders support an optional flat layout (`<Folder>/<GameName>.app`) in addition to the default subfolder layout.
- **Configurable Intermediate Build Folder (`--build-root`):** Store temporary build files inside each game's source folder or in a dedicated folder (such as a local SSD when game sources are on an SMB/NAS share).
- **Intermediate Retention Policy:** Replaced the binary cleanup toggle with a 3-way **After Successful Build** policy (**Keep All**, **Keep Shader Cache Only**, or **Delete All**) with per-game overrides.
- **Volume Mount Checks & SMB Reconnect:** Detects unmounted `/Volumes/` drives before building to prevent stray folders, shows performance tips for SMB network shares, and adds **Reconnect Drive**, **Open Network in Finder**, and an opt-in **Reconnect network drives on launch** setting using saved macOS drive bookmarks.

### Changed

- **Settings Layout & Resizable Window:** Grouped **General** settings into **Game Sources**, **Built Games Output**, **Intermediate Build Files**, and **Actions** sections, renamed tabs to **General**, **Build Tools**, and **Health Check**, and made the Settings window taller and resizable.
- **Onboarding Sheet:** Organized first-run setup into grouped sections with collapsible advanced output and build options inside a taller, resizable sheet.
- **Empty States & Storage Notes:** Matched the empty Game Card layout to the Game List, Build Queue, and Build Log empty states, and clarified APFS shared-space reporting in Library Storage and Technical Details.
- **Updated How-To Guide:** Reorganized `docs/HOWTO.md` with a Table of Contents, User Guide, Advanced & Technical Reference, and `1024 × 1024 px` icon guidelines.

### Fixed

- **SMB Free-Space Reporting:** Fixed Drive Space reporting zero free space on SMB and network shares by falling back to standard filesystem free-space queries when APFS-only queries are unsupported.
- **Built-Game Detection Across Layouts:** Fixed titles without a `DMTitleID` (such as Switch 2 or custom `build.sh` builds) showing as **Not Built** when switching between flat and subfolder custom output layouts.
- **Delete Dialog Size Calculation & Reset Settings:** Calculated build-folder sizes before opening delete confirmation dialogs so `(calculating size…)` no longer hangs, and fixed **Reset Settings…** dialog presentation.

## [1.3.0] - 2026-12-08

### Added

- **Available Disk Space Indicator:** View free space on your Sources and Output volumes directly in the sidebar and **Storage** popover.
- **Retry All for Incomplete Queue Items:** Added a **Retry All** button in the Build Queue header to re-queue all failed, cancelled, and stopped builds in their original order without re-running succeeded items.

### Changed

- **Decluttered Game Header:** Removed duplicate building/folder badges, collapsed version-update chains into a single pill, distinguished interactive chips from read-only badges, muted the **Untested** indicator, and adopted Dynamic Type sizing throughout.
- **Clearer Build Queue Header & Timers:** Grouped the remaining count and elapsed time next to **Build Queue**, and labeled active timers explicitly (`Elapsed …` and `~… left`) to distinguish queue-level and item-level progress.
- **Polished Build Log Readability:** Dimmed timestamps, file paths, and `Running:` command lines, bolded step headers, highlighted CLI flags and `Auto-cleaned` summaries, and tightened post-deploy spacing.
- **Consistent `env.txt` Cleanup:** Empty or whitespace-only `env.txt` files are now deleted on save and ignored in the game header, matching `build.sh` behavior.

## [1.2.0] - 2026-12-07

### Added

- **Storage Management & Disk Usage:** View disk space used by source packages, built `.app` bundles, and intermediate build folders (`*_build` / `*_survey`) from a new sidebar **Storage** popover or per-game **Technical Details**, complete with pre-deletion size estimates and one-click cleanup.
- **Automatic Post-Build Cleanup:** Automatically remove intermediate build folders after a successful build via **Settings → General** (or configure per-game overrides in **Technical Details**). Folders from failed or cancelled builds are always preserved for debugging.
- **Failure Diagnosis & Quick Recovery:** Failed builds now display an inline banner above the log identifying common causes—such as missing `prod.keys`, incomplete Python environments, Xcode license issues, full disks, code-signing errors, or missing `nxnative` scripts—alongside quick actions to open **Build Tools**, **Health Check**, **Delete Build Folders…**, or **Jump to Error**.
- **Finder & `env.txt` Shortcuts:** Added **Reveal in Finder** buttons for built `.app` bundles and source folders in the game header, plus an `env.txt` shortcut pill and leftover build-folder count badges.
- **Example `build.sh` Script:** Included a documented template (`docs/demo-build.sh`) demonstrating how to apply custom patches or mods during a build.

### Changed

- **Streamlined Sidebar & Batch Selection:** Moved **Select All / Deselect All** and **Clear** into the sidebar filter bar, added a **Build Outdated** action to the bottom toolbar, and updated **Build Selected (`⌘B`)** to build highlighted rows directly when no checkboxes are ticked.
- **Clearer Log Scope & Failure Indicators:** Renamed log tabs to **Game Log** and **Session Log**, added warning icons and exit-code tooltips to **Failed** status pills, and disabled **Follow Active Build** while viewing the Session Log.
- **Safer `build.sh` Handling:** Added a **Delete `build.sh`…** button with confirmation inside the script editor, and prevented empty `build.sh` files from executing or remaining on disk.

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
