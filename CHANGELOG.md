# Changelog

All notable changes to **nxCompile** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-07

### Added

- **Custom `build.sh` Override:** Automatic detection of `build.sh` in source game folders (including folders without `.nsp`, `.xci`, `.nsz`, or `.nup` files) to override the default `nxnative` build process, executing `/bin/bash build.sh` in the game folder and deploying any produced `.app` bundle to the configured output directory. Useful for applying ips patches, custom build scripts, or other pre/post-processing steps not supported by nxnative.
- **Custom `build.sh` Editor:** Built-in `CustomBuildScriptEditorSheet` to view, edit, or create `build.sh` (with `0755` permissions), accessible from the **Custom Build** badge in `GameHeaderCard`, the **Technical Details** popover, and the **Edit / Create build.sh…** menu item.
- **Structured Build Progress & ETA:** Added NDJSON `--progress json` event parsing (`BuildProgressEvent`) with per-stage progress and ETA reporting across `BuildManager`, `BuildQueueView`, and `LogPaneView`.
- **Preflight & Lint Coverage:** Expanded `PreflightChecker` diagnostics and added `Tests/PreflightCheckerTests.swift`, plus SwiftFormat and SwiftLint checks in CI (`.github/workflows/ci.yml`).

### Changed

- **Build Artifact Cleanup:** `Delete Build Folders` and `Clean All Build Folders` now also detect and remove `*.app.key` artifact files in game source folders.
- **Onboarding, Settings & `env.txt` Editor:** Refined `OnboardingSetupSheet`, `SettingsView`, `PreflightDiagnosticsView`, `SidebarPaneView`, and added a warning banner to the `env.txt` editor window.

## [1.0.0] - 2026-12-01

### Added

- **Native macOS SwiftUI App:** Initial public release targeting macOS 14+ with Swift 6 tools (`Package.swift`, `build.sh`).
- **Library Scanning & Update Tracking:** Automatic scanning of `.nsp`, `.xci`, `.nsz`, and `.nup` packages with Base / Update / DLC detection and installed `.app` version comparison.
- **Multi-Game Package Support:** Automatic splitting of folders containing multiple `Application` Title IDs and grouping by 13-character Title ID prefix.
- **Per-Game Controls:** `Auto`, `Switch 1 (Keys)`, and `Switch 2` platform mode selector, editable & copyable `Title ID`, custom `App` output name overrides, built-in `env.txt` editor, and per-title `readme.md` viewer.
- **Icon Normalization & Brand Assets:** Automatic discovery and normalization of folder/per-title artwork into `1024×1024` rounded-corner macOS PNGs, plus `nxCompile` app icons and asset catalog (`Assets.xcassets`, `AppIcon.icns`, `nxCompile*.svg`).
- **Build Queue & Rich Live Logs:** Sequential single/batch build queue (with cancel, retry, and resume), ANSI SGR color rendering, semantic log highlighting, non-destructive **Issues** filter, line-wrap & font-size controls, multi-match search (`⌘F`), plain-text log export, preflight diagnostics, onboarding setup sheet, and `.app` / temporary build folder cleanup actions.
- **Unit Test Suite:** Swift Testing suite covering package parsing, version comparison, queue state, `env.txt` management, icon normalization, preflight checks, and log formatting (`Tests/NXNativeBuilderTests.swift`).
- **Documentation & Community Templates:** GPL-3.0 `LICENSE`, `README.md` with screenshots (`Docs/screenshots/`), `Docs/HOWTO.md`, `CONTRIBUTING.md`, and GitHub issue templates.
- **GitHub Automation:** CI workflow (`.github/workflows/ci.yml`) for `swift build` / `swift test` and tag-triggered release workflow (`.github/workflows/release.yml`).
