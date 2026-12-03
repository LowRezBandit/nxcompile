# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

- **Primary users:** macOS gamers using `nxnative` and `nxLaunch` who want a zero-terminal native GUI to scan, configure, and batch-build game packages into macOS `.app` bundles.

## Product Purpose

nxCompile is a lightweight native macOS 14+ (Swift 6.0 / SwiftUI) frontend builder for `nxnative` and companion to `nxLaunch`. It turns `.nsp`, `.xci`, `.nsz`, and `.nup` game packages into ready-to-launch macOS `.app` bundles without requiring users to juggle CLI flags, hidden folders, or manual icon/update prep.

Success means a user can point nxCompile at a game sources folder, immediately see an organized library with update status and per-title notes, queue single or batch builds with live diagnostics, and output `.app` bundles directly into `/Applications` or a custom folder ready for `nxLaunch`.

## Positioning

A zero-friction native macOS frontend for `nxnative`: it automatically organizes game sources (including multi-game packages and Base/Update/DLC grouping), normalizes game artwork into macOS rounded-corner icons, manages batch build queues with live color-coded logs and `env.txt` / `readme.md` integration, and outputs `.app` bundles tailored for `nxLaunch`.

## Operating Context

- **Target OS & Runtime:** Native macOS 14.0+ (Sonoma or newer) desktop application built with Swift 6.0 / SwiftUI (`.swiftLanguageMode(.v5)`).
- **External Dependencies (user-supplied at runtime):** Xcode (`xcodebuild`), Git, Python 3 (`.venv/bin/python3` or `PATH`), a local `nxnative` checkout (`scripts/build_ipa_from_nsp.py`), and `prod.keys` (for Switch 1 builds and `nx_extract --contents` scanning).
- **Source & Output Layout:** Reads one subfolder per game from a configured Game Sources Folder; outputs `.app` bundles to `/Applications/<Game Name>.app` or `<Custom Folder>/<Game Name>/<Game Name>.app`.
- **Companion Ecosystem:** Built to feed directly into `nxLaunch` (fullscreen TV-mode launcher) and surface per-title `nxnative/dm/games/<TITLE_ID>/readme.md` notes and `env.txt` runtime overrides.

## Capabilities and Constraints

- **Library Scanning & Metadata:** Auto-detects `.nsp`, `.xci`, `.nsz`, and `.nup` packages; splits multi-game folders; groups Base, Update, and DLC files; flags newer available updates; auto-detects Switch 1 vs. Switch 2 (e.g., `0400` Title IDs or `.nup` sources); supports custom Title ID overrides and custom `.app` output names.
- **Icon Pipeline:** Accepts `.png`, `.jpg`, `.jpeg`, `.webp`, `.heic`, and `.icns` (including per-title `<name>-<TITLE_ID>.<ext>`), normalizes to `1024×1024` macOS rounded-corner PNGs, and supports drag-and-drop replacement on the Game Card.
- **Batch Build Queue & Diagnostics:** Supports single and library-wide queued builds with cancel, retry, resume, live color-coded log filtering (warnings/errors), preflight environment diagnostics (`nxnative` repo, sources folder, Python 3, Xcode/Git, `prod.keys`), and temporary build artifact cleanup.
- **Per-Game Controls:** Built-in `env.txt` override editor, per-title `readme.md` viewer, and custom build script support.
- **macOS Native Standards (`AGENTS.md`):** Must preserve native macOS desktop ergonomics (`NavigationSplitView`, `Settings`, `.toolbar`, `.sheet`, `.inspector`, resizable panes, `.help(...)` tooltips, `.confirmationDialog` for destructive actions, explicit empty/loading/error states, accessibility labels/hints, and keyboard shortcuts).
- **Legal & Licensing Boundary:** Licensed under GPL-3.0. Must never include or distribute copyrighted game files, firmware, or encryption keys (`prod.keys`); users supply their own legally owned backups and keys.

## Brand Commitments

- **Name:** nxCompile
- **Tagline / Positioning Copy:** "Drop In. Build Native."
- **App Icons & Brand Assets:** `Resources/nxCompile.svg`, `Resources/nxCompile-dark.svg`, `Resources/nxCompile-tinted.svg`, `Resources/AppIcon.icns`, `Resources/AppIcon.png`, and `Resources/Assets.xcassets`.
- **Ecosystem Links:** Designed alongside `nxnative` (`seedds/nxnative`) and `nxLaunch` (`LowRezBandit/nxlaunch`).

## Evidence on Hand

- Product documentation and user guide: `README.md`, `docs/HOWTO.md`
- UI screenshots of existing surfaces: `docs/screenshots/` (including `main-screen.png`, `build-queue.png`, `env-editor.png`, `nxnative-readme.png`, `settings.png`)
- Repository engineering & UI standards: `AGENTS.md`, `CONTRIBUTING.md`, `Package.swift`
- **Absences (do not fabricate):** No customer testimonials, usage telemetry, or external benchmarks are present.

## Product Principles

1. **Zero-Terminal Friction:** Every common `nxnative` workflow—scanning, icon prep, `env.txt` overrides, preflight checks, and batch builds—should be completable cleanly in the GUI.
2. **Native macOS Precision:** Behave like a first-class macOS 14+ utility—fast, lightweight, keyboard-accessible, and faithful to native split-view, toolbar, and settings conventions.
3. **Transparent Pipeline:** Surface build state, toolchain metadata (`DMCommit`/`DMChain`), preflight health, and color-coded logs clearly so failures are immediately actionable.
4. **Ecosystem Harmony:** Stay tightly aligned with `nxnative` conventions (`env.txt`, `readme.md`, package layout) and produce clean `.app` outputs ready for `nxLaunch`.
5. **Clear Legal Boundaries:** Keep the user-responsibility boundary for game backups, firmware, and `prod.keys` explicit and unambiguous.
