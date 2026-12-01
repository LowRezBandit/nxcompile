# Contributing to nxCompile

Thanks for your interest in contributing to **nxCompile**!

## Reporting Issues

- Use the **Bug Report** or **Feature Request** templates in the **[Issues](https://github.com/LowRezBandit/nxcompile/issues)** tab on GitHub.
- Include your macOS version, nxCompile version, and a sanitized Build Log snippet.
- **Never** attach `prod.keys`, game files, or unredacted personal file paths.

## Development Setup

- **Platform:** macOS 14.0+ (Sonoma or newer) with Xcode installed.
- **Swift Package:** `Package.swift` uses `swift-tools-version: 6.0` with `.swiftLanguageMode(.v5)`.

Useful commands:

```bash
swift build     # Compile the package
swift test      # Run the unit test suite
./build.sh      # Build the macOS .app bundle into dist/nxCompile.app
```

## Code & UI Standards

To keep the codebase idiomatic and consistent with native macOS conventions:

- **Concurrency & State:** Use Swift Concurrency (`async`/`await`, `Task`) and `@Observable` with `@State` rather than `DispatchQueue.main.async` or `ObservableObject` / `@Published`.
- **SwiftUI & macOS Ergonomics:** Use `NavigationStack` / `NavigationSplitView`, `.foregroundStyle(...)`, `.clipShape(.rect(cornerRadius:))`, `DesignSpacing` tokens (`SharedComponents.swift`), semantic colors, and Dynamic Type text styles. Provide `.help(...)` tooltips and `.accessibilityLabel(...)` on icon-only controls, and guard destructive actions with `.confirmationDialog`.
- **Safety & Error Handling:** Avoid force-unwraps (`!`), `try!`, and empty `catch {}` blocks; surface actionable errors.
- **Testing:** Write unit tests using Apple's `Testing` framework (`@Test`, `#expect`, `#require`) rather than `XCTest`.

If you use an AI coding assistant, see [AGENTS.md](AGENTS.md) for the full list of automated code-generation rules.

## Pull Requests

1. Keep PRs focused on a single bug fix or feature.
2. Add or update unit tests in `Tests/` for logic changes and verify `swift test` and `./build.sh` pass locally.
3. Describe the **why** behind your change and include screenshots for UI updates.
