---
name: nxCompile
description: "A clean and lightweight native macOS 14+ builder for nxnative and nxLaunch."
colors:
  crimson-brand: "#F05252"
  carmine-deep: "#BE2238"
  panel-content: "#FFFFFF"
  panel-chrome: "#F4F5F5"
  ink-primary: "#1D1D1F"
  ink-secondary: "#6E6E73"
  pill-tint: "rgba(110, 110, 115, 0.12)"
  status-success: "#28CD41"
  status-warning: "#FF9500"
  status-error: "#FF3B30"
typography:
  headline:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "13px"
    fontWeight: 700
    lineHeight: 1.3
    letterSpacing: "0em"
  callout:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "13px"
    fontWeight: 500
    lineHeight: 1.35
    letterSpacing: "0em"
  caption:
    fontFamily: "-apple-system, BlinkMacSystemFont, 'SF Pro Text', sans-serif"
    fontSize: "11px"
    fontWeight: 500
    lineHeight: 1.3
    letterSpacing: "0em"
  caption-mono:
    fontFamily: "'SF Mono', ui-monospace, Menlo, monospace"
    fontSize: "11px"
    fontWeight: 500
    lineHeight: 1.35
    letterSpacing: "0em"
rounded:
  xs: "4px"
  sm: "6px"
  md: "7px"
  lg: "8px"
  pill: "9999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
components:
  button-bordered:
    backgroundColor: "{colors.panel-chrome}"
    textColor: "{colors.ink-primary}"
    typography: "{typography.caption}"
    rounded: "{rounded.sm}"
    padding: "4px 10px"
  button-prominent:
    backgroundColor: "{colors.carmine-deep}"
    textColor: "{colors.panel-content}"
    typography: "{typography.caption}"
    rounded: "{rounded.sm}"
    padding: "4px 12px"
  metadata-pill:
    backgroundColor: "{colors.pill-tint}"
    textColor: "{colors.ink-secondary}"
    typography: "{typography.caption}"
    rounded: "{rounded.pill}"
    padding: "3px 7px"
  panel-header:
    backgroundColor: "{colors.panel-chrome}"
    textColor: "{colors.ink-primary}"
    typography: "{typography.caption}"
    padding: "6px 12px"
    height: "36px"
  queue-row:
    backgroundColor: "{colors.panel-content}"
    textColor: "{colors.ink-primary}"
    typography: "{typography.callout}"
    rounded: "{rounded.md}"
    padding: "6px 8px"
---

# Design System: nxCompile

## Overview

**Creative North Star: "The Native Workbench"**

nxCompile is a utility-first macOS 14+ desktop application built for crisp, low-chrome precision. Rather than wrapping a game-builder pipeline in heavy custom skins or decorative flourishes, the interface leans on native AppKit and SwiftUI conventions—semantic surfaces, persistent split panes, tabular monospaced readouts, and restrained capsule pills—so long batch-build sessions stay calm, scannable, and predictable.

Visual personality comes from disciplined hierarchy and exact alignment rather than visual noise. Brand warmth lives in the crimson-to-carmine app icon gradient (`#F05252` → `#BE2238`), while the workspace itself defers to macOS system appearance, Dynamic Type, and the user's system accent color.

**Key Characteristics:**
- Native macOS multi-pane layout backed by autosaved `NSSplitViewController` dividers (`PersistentSplitView`).
- Flat tonal layering using semantic system surfaces (`textBackgroundColor` and `controlBackgroundColor`) rather than decorative drop shadows.
- Refined, restrained controls: standard `.bordered` and `.borderedProminent` buttons, compact `Capsule()` metadata pills, and SF Symbols paired with every status color.
- Monospaced precision (`SF Mono` / `.monospacedDigit()`) for Title IDs, build durations, queue counts, and live log streams.

## Colors

The palette pairs a focused crimson brand mark with macOS semantic surfaces and accessible status hues, adapting automatically between Light and Dark Mode.

### Primary
- **Crimson Brand** (`#F05252`): Upper stop of the app icon gradient and focal highlight for brand identity assets.
- **Carmine Deep** (`#BE2238`): Lower stop of the app icon gradient and high-contrast anchor for brand-tinted primary states when not deferring to the user's macOS `Color.accentColor`.

### Neutral
- **Panel Content** (`#FFFFFF` in light mode; `Color(nsColor: .textBackgroundColor)`): Primary reading and working canvas for the game library list, log viewer, and monospaced code/readme editors.
- **Panel Chrome** (`#F4F5F5` in light mode; `Color(nsColor: .controlBackgroundColor)`): Structural background for `PanelHeader` bars (`36px` min-height) and panel toolbars (`34px` min-height).
- **Ink Primary** (`#1D1D1F` in light mode; SwiftUI `.primary`): Game titles, section headings, active queue labels, and primary button text.
- **Ink Secondary** (`#6E6E73` in light mode; SwiftUI `.secondary`): Supporting metadata, timestamps, SF Symbol header icons, and subdued captions.
- **Pill Tint** (`rgba(110, 110, 115, 0.12)`–`0.14`; `Color.secondary.opacity(0.12)`): Translucent neutral fill behind `MetadataPill` tags and `PanelHeader` count badges.

### Semantic Status
- **Status Success** (`#28CD41`; SwiftUI `.green`): Completed builds, passing preflight checks, and copied-to-clipboard confirmation.
- **Status Warning** (`#FF9500`; SwiftUI `.orange`): Available game updates, missing optional paths, and non-blocking preflight warnings.
- **Status Error** (`#FF3B30`; SwiftUI `.red`): Failed builds, invalid scripts, and blocking preflight diagnostics.

### Named Rules
**The Semantic Surface Rule.** Never hardcode hex values or `Color(red:green:blue:)` in SwiftUI views; always bind to `DesignSurface.panelContent`, `DesignSurface.panelChrome`, `.primary`, `.secondary`, or `Color.accentColor` so Light and Dark Mode adapt natively.
**The Symbol-Paired Status Rule.** Never communicate build, update, or preflight state with color alone—every `.green`, `.orange`, or `.red` indicator must pair with an SF Symbol or explicit text label.

## Typography

**Display & Body Font:** San Francisco (`-apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif`) via SwiftUI Dynamic Type styles.
**Label/Mono Font:** SF Mono (`"SF Mono", ui-monospace, Menlo, monospace`) via `.monospaced()` and `.monospacedDigit()`.

**Character:** Crisp, high-legibility macOS system typography that prioritizes scannability at compact desktop sizes (`10px`–`13px`) and prevents layout jitter during live build timers through tabular monospaced digits.

### Hierarchy
- **Headline** (`700` bold, `13px`, `1.3` line-height; SwiftUI `.headline`): Sheet headers and modal titles (`EnvEditorSheet`, `CustomBuildScriptEditorSheet`).
- **Callout** (`500` medium / `600` semibold, `13px`, `1.35` line-height; SwiftUI `.callout`): Primary list rows, queue header titles, and preflight diagnostic item labels.
- **Caption** (`500` medium / `600` semibold, `11px`, `1.3` line-height; SwiftUI `.caption`): `PanelHeader` titles, `MetadataPill` labels, secondary descriptions, and compact bordered button labels.
- **Caption Mono** (`500` medium, `11px`, `1.35` line-height; SwiftUI `.caption.monospaced()` / `.monospacedDigit()`): 16-character Title IDs, build elapsed timers, file paths, and log stream lines.

### Named Rules
**The Tabular Digits Rule.** All live timers, queue counters, and file sizes must use `.monospacedDigit()` so numbers never shift horizontally as builds progress.

## Layout

nxCompile uses a desktop-first, multi-pane split architecture (`minWidth: 1100`, `idealWidth: 1320`, `minHeight: 680`) driven by `PersistentSplitView` (`NSSplitViewController` with autosaved divider positions) and a strict `4pt` spatial scale (`DesignSpacing`: `xs = 4px`, `sm = 8px`, `md = 12px`, `lg = 16px`).

- **Primary Horizontal Split (`MainWindowHSplitView`):** Defaults to a 50/50 split (`minFirstThickness: 550px` for the library sidebar and Game Card, `minSecondThickness: 420px` for the build queue and logs).
- **Secondary Vertical Split (`RightPaneVSplitView`):** Places `BuildQueueView` above `LogPaneView`, defaulting the top pane to `252px` (`DesignLayout.gameCardHeight`, `minFirstThickness: 140px`, `minSecondThickness: 220px`).
- **Tag Wrapping:** `FlowLayout` (`spacing: 6px`, `rowSpacing: 6px`) wraps `MetadataPill` collections cleanly inside narrow or resized panes without clipping.

## Elevation & Depth

nxCompile relies on **flat tonal layering** rather than drop shadows. Depth and hierarchy are conveyed by contrasting `DesignSurface.panelChrome` (`controlBackgroundColor`) headers and toolbars against `DesignSurface.panelContent` (`textBackgroundColor`) work areas, separated by native split-view dividers and subtle `1px` borders on code/readme containers. Native macOS windows, `.sheet` modals, and `.confirmationDialog` alerts handle their own system elevation.

### Named Rules
**The Flat-Workbench Rule.** Panes, queue rows, and metadata pills remain flat at rest; never add custom drop shadows to cards or list rows when tonal surface contrast already separates them.

## Shapes

Form language follows macOS desktop geometry: crisp, compact radii scaled to container size, paired with full capsules for inline metadata.

- **Inline Thumbnails (`4px` radius):** Small app/game icon previews inside queue rows.
- **Code Blocks & Compact Controls (`6px` radius):** Inline code snippets in `GameReadmeSheet` and standard bordered controls.
- **Interactive Queue Rows (`7px` radius):** Selection and hover hit-targets in `BuildQueueView`.
- **Editor & Viewer Containers (`8px` radius):** Monospaced script/env editors (`CustomBuildScriptEditorSheet`) and `GameReadmeSheet` content frames.
- **Pills & Count Badges (`9999px` / `Capsule()`):** `MetadataPill` and `PanelHeader` item counts.

## Components

Components are refined and restrained, built from native SwiftUI controls and small reusable primitives.

### Buttons
- **Shape:** Standard macOS bordered geometry (`6px` radius).
- **Primary:** `.buttonStyle(.borderedProminent)` tinted with system accent (or `Carmine Deep` `#BE2238` in brand contexts) for primary build/save actions (`padding: 4px 12px`).
- **Secondary / Utility:** `.buttonStyle(.bordered)` on `Panel Chrome` (`#F4F5F5`) for secondary actions like retry, clear, or open folder (`padding: 4px 10px`). Icon-only buttons always include `.help(...)` tooltips and `.accessibilityLabel(...)`.

### Chips (`MetadataPill`)
- **Style:** Full `Capsule()` (`9999px` radius) with `Pill Tint` (`rgba(110, 110, 115, 0.12)`) background, `3px` vertical / `7px` horizontal padding, and `4px` gap between SF Symbol (`caption2`) and single-line `caption.weight(.medium)` text.
- **State:** Tinted icon (`tint: Color`) communicates platform (`Switch 1` / `Switch 2`), version, or update availability without changing the neutral capsule background.

### Cards / Containers (`PanelHeader` & `BuildQueueRow`)
- **Corner Style:** `PanelHeader` sits flush edge-to-edge (`minHeight: 36px`) at the top of each pane; `BuildQueueRow` uses `7px` rounded corners (`padding: 6px 8px`).
- **Background:** `PanelHeader` uses `Panel Chrome` (`#F4F5F5` / `controlBackgroundColor`); `BuildQueueRow` rests on `Panel Content` (`#FFFFFF` / `textBackgroundColor`).
- **Shadow Strategy:** Flat tonal layering (no custom shadows).

### Inputs / Fields
- **Style:** Monospaced `TextEditor` / text containers use `Panel Content` (`textBackgroundColor`) clipped to `8px` rounded corners with a subtle `1px` hairline border.
- **Focus & Error:** Native macOS focus ring; inline validation errors appear below the editor in `Status Error` (`#FF3B30` / `.red`) paired with a descriptive message.

### Navigation (`PersistentSplitView`)
- **Style:** Native `NSSplitViewController` dividers with autosaved positions (`MainWindowHSplitView`, `RightPaneVSplitView`) and `resetLayout` notification support, paired with `Settings` (`⌘,`) and `.sheet` modals for focused editing.

## Do's and Don'ts

### Do:
- **Do** use `DesignSpacing` (`4px`, `8px`, `12px`, `16px`) and `DesignSurface` (`panelContent`, `panelChrome`) tokens consistently across all views.
- **Do** pair every status color (`.green`, `.orange`, `.red`) with an SF Symbol or clear text label.
- **Do** guard destructive actions (deleting build folders, moving `.app` bundles to Trash, cancelling active builds) with `.confirmationDialog`.
- **Do** provide explicit `ContentUnavailableView` empty states, `ProgressView` loading states, and actionable error states.

### Don't:
- **Don't** hardcode hex colors, `Color(red:green:blue:)`, or fixed `.font(.system(size:))` in SwiftUI views.
- **Don't** apply iOS-isms such as 44×44pt touch-target minimums, mobile bottom tab bars, or custom navigation chrome.
- **Don't** add custom drop shadows to flat workbench panes, queue rows, or metadata pills.
- **Don't** use `ForEach` inside a plain `VStack`/`HStack` for unbounded lists (use `List`, `Table`, or `LazyVStack`).
