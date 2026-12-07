# Agent Guidelines

This file defines repository-specific standards and verification rules for AI coding assistants working in **nxCompile**. For human contributor guidelines, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Shared Skills

General Swift, SwiftUI, Concurrency, Testing, and macOS architecture/packaging standards are provided by installed skills—follow them alongside the repo-specific rules below:

- **Architecture & Decisions:** `macos-app-architecture` (MV pattern, flat `@Observable` properties, subprocess exit-code handling, TextKit 2 vs 1, SwiftPM boundaries)
- **Language & Frameworks:** `swiftui-expert-skill` (project-local), `write-swift`, `swift-concurrency`, `swift-testing-expert`, `axiom-macos`, `macos-spm-app-packaging`

**Architecture Override:** Keep `nxCompile`'s existing folder layout (`Sources/App`, `Sources/Models`, `Sources/Services`, `Sources/Views`, `Tests/`, `Resources/`, `docs/`) rather than switching to `Features/` + `Stores/`.

## Product & Design Context

- **Product & Design Docs:** `docs/PRODUCT.md` and `docs/DESIGN.md` (with `.impeccable/design.json` sidecar) live inside `docs/` rather than the repository root. Always read and update them at `docs/PRODUCT.md` and `docs/DESIGN.md`, and do not recreate duplicates at the root.

## Build & Test

- **Platform:** macOS 14+ (`Package.swift` uses `swift-tools-version: 6.0` with `.swiftLanguageMode(.v5)`).
- **Commands:** `swift build`, `swift test`, or `make` (`make run`, `make install`, `make test`, `make clean`; outputs to `dist/nxCompile.app`).
- **Lint & Format (CI):** Run `swiftformat --lint .` and `swiftlint lint` after Swift edits (`swiftformat .` to auto-format).

## Repo-Specific Guardrails

### 1. Concurrency, State & Safety

- Use Swift Concurrency (`Task`, `async`/`await`, `@MainActor`) rather than `DispatchQueue.main.async` or completion handlers; never use `@unchecked Sendable` without a verified lock, and isolate only UI-bound state to `@MainActor`.
- Use `@Observable` with `@State` (never `ObservableObject`, `@Published`, `@StateObject`, or `@ObservedObject`).
- Never force-unwrap (`!`), use `try!`, or write empty `catch {}` blocks.

### 2. Design Tokens & Native macOS UI

- **Never** use hardcoded hex colors, `Color(red:green:blue:)`, fixed `.font(.system(size:))`, or arbitrary spacing magic numbers.
- **Always** use `DesignSpacing` (`xs`, `sm`, `md`, `lg` in `SharedComponents.swift`), semantic colors (`Color.primary`, `.secondary`, `Color.accentColor`, `Color(nsColor: .controlBackgroundColor)`), and Dynamic Type text styles (`.caption`, `.callout`, `.body`, `.headline`).
- **Always** prefer native macOS containers and repo helpers (`NavigationSplitView`, `Settings`, `.toolbar`, `.sheet`, `.inspector`, `PersistentSplitView`, `PanelHeader`), with `.help(...)` tooltips and resizable panes.

### 3. UX States, Destructive Actions & Accessibility

- **Never** execute destructive actions (deleting files, clearing caches, cancelling active builds) without a `.confirmationDialog` or explicit user confirmation.
- **Never** leave views without explicit empty (`ContentUnavailableView`), loading (`ProgressView`), and actionable error states, or rely on color alone to communicate state.
- **Always** provide `.accessibilityLabel(...)` / `.accessibilityHint(...)` on icon-only controls and composite rows, keyboard shortcuts (`.keyboardShortcut(...)`), and `#Preview` blocks covering edge cases.

### 4. Testing

- Write all unit tests with Apple's `Testing` framework (`@Suite`, `@Test`, `#expect`, `#require`) in focused files under `Tests/` (never `XCTest` unless testing UI with `XCUIApplication`).
