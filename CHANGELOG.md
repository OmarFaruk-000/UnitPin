# Changelog

All notable changes to **UnitPin** are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) conventions.

---

## [1.0.0] - 2026-12-30 — Standalone UnitPin Release

Extracted **UnitPin** (`Fast Offline Unit Converter`) from the archived `PocketKit` monolith (`v0.5-monolith-archive`) into a dedicated, standalone macOS app published under **Lornwell Software** (`com.lornwell.unitpin`).

### Added

a. **Standalone Identity & Locked Brand Iconography:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Established standalone `UnitPin.xcodeproj` and `Package.swift` under **Lornwell Software** (`com.lornwell.unitpin`).

&nbsp;&nbsp;&nbsp;&nbsp;ii. Integrated locked Phase 2 macOS brand iconography (`BrandAssets/UnitPin/AppIcon.appiconset`, `Layered/`, and `BrandMark.svg`).

b. **Streamlined Native App Shell:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Added ultra-minimalist single-instance `280 × 200` `About UnitPin` window (`AboutUnitPinView`) aligned across the Lornwell Software macOS suite.

&nbsp;&nbsp;&nbsp;&nbsp;ii. Added dedicated `Settings` scene (`⌘,`) and `View` menu controls for hardware-gated **Touch Comfort Spacing**.

c. **Hardware-Gated Touch-Ready Ergonomics (`TouchErgonomics`):**

&nbsp;&nbsp;&nbsp;&nbsp;i. Introduced a two-tier hybrid pointer + touch architecture with an always-on desktop baseline (`≥ 36pt` fingertip hit targets, hover-free resting visibility for secondary actions) and opt-in **Touch Comfort Spacing** (`44pt` hit targets, roomier rows) gated via sandbox-safe IOKit touchscreen detection.

&nbsp;&nbsp;&nbsp;&nbsp;ii. Added `TouchErgonomicsTests` verifying density tokens, hardware gating, and hover-free opacity contracts.

d. **Strict Zero-Network Sandbox:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Configured `UnitPin/UnitPin.entitlements` with `com.apple.security.app-sandbox = true` and **zero** network, location, printing, or external file-access entitlements.

&nbsp;&nbsp;&nbsp;&nbsp;ii. Migrated private atomic persistence path cleanly to `~/Library/Application Support/UnitPin/UnitConverter/`.

e. **Verified Standalone Test Suite:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Verified **443 / 443 passing tests** (213 XCTest + 230 Swift Testing across 15 test files) with zero errors and zero warnings under Swift 6 strict concurrency.

---

## [0.4.0] - 2026-12-26 — Full Audit Hardening & Exhaustive Round-Trip Verification

Completed line-by-line code audits, batch hardening, and exhaustive cross-category round-trip testing across Unit Converter and Shared App Shell layers.

### Added

a. **Exhaustive Matrix & Round-Trip Verification:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Added `UnitExhaustiveMatrixRoundTripTests` covering all 15 unit categories, SI/IEC digital storage modes, case-sensitive data rates, and isolated storage round-trips.

b. **Multi-Batch Audit Hardening:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Added `UnitBatch1AAuditHardeningTests` through `UnitBatch3BAuditHardeningTests`, `UnitConverterHardeningV032Tests`, and `SharedShellBatch1AuditHardeningTests` / `SharedShellBatch2AuditHardeningTests`.

&nbsp;&nbsp;&nbsp;&nbsp;ii. Hardened target-input bidirectional editing (exact unrounded state with zero rounding-loop drift), cross-standard `GiB ⇄ GB` conversions, case-sensitive bit-vs-byte & SI prefix conflict guards, POSIX decimal & scientific formatting, and private `0o600`/`0o700` storage error recovery.

c. **Hardened App Shell & Adaptive Contrast:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Added `MainWindowRegistry` for deterministic multi-window routing, reference-counted panel-safe `ClickOutsideFocusDismissal`, `AdaptiveStyles` (Light/Dark + Increased Contrast), and `LiquidGlassSegmentedControl` (native `.tabs` capsule on macOS 27+ with `.segmented` fallback).

---

## [0.3.0] - 2026-12-22 — Smart Unit Converter

Completed the offline-first, zero-dependency **Smart Unit Converter** engine and workspace across Phases 3.1–3.5 with Swift 6 strict concurrency and a standalone-ready architecture.

### Added

a. **Phase 3.1 — 15 Offline Categories & Pure-Swift Conversion Engine:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Expanded measurement coverage to **15 offline categories** organized into **3 collapsible sidebar groups**:

&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;1. **Everyday:** Length, Weight, Temperature (with Rankine `°R` & absolute-zero guard), Area, Volume (with Imperial Pint `imp pt` & Imperial Gallon `imp gal`), Time, Speed (with `Mach` & knots `kn`).

&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;2. **Science & Engineering:** Pressure, Energy, Power, Angle, Frequency.

&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;3. **Computing & Design:** Digital Storage (`SI 1000` vs `IEC 1024`), Data Rate, CSS & Print (`px`/`pt`/`pc`/`rem`/`in`/`mm`/`cm` with configurable `rem` base).

&nbsp;&nbsp;&nbsp;&nbsp;ii. Introduced typed scaling (`UnitScale` / `UnitConversionService`), inline math expression evaluator (`UnitExpressionParser` supporting `+ - * / ^ ( )`, scientific notation, and feet-and-inches `5'11"`), live conversion formulas, and compound readouts (`ft + in`, `lb + oz`, `d h m s`) via `UnitFormulaAndCompoundService`.

b. **Phase 3.2 — Natural Query Parser & Cross-Category Search:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Added `UnitQueryParser` and Smart Bar (`⌘K`) supporting natural-language queries (e.g., `180 cm to ft`, `250 mbps -> mb/s`, `5' 11" to cm`, `1 gib to gb`) and cross-category alias search.

c. **Phase 3.3 — Offline Atomic Persistence, Favorites & Undo/Redo:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Added disk-backed atomic JSON storage (`HistoryStorageService`) for searchable conversion History (with native Edit-mode multi-select), Pinned Favorite Pairs, per-category last-used unit preferences, and a 50-step Undo/Redo stack (`UnitConverterSnapshot`).

d. **Phase 3.4 — Native macOS Workspace UX & Standalone Module Architecture:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Built modular SwiftUI workspace views (`UnitConverterView+SmartBar`, `+HeroCard`, `+CompareMatrix`, `+HistoryPopover`, `+FavoritesPopover`, `+GuidePopover`) and split ViewModels (`UnitConverterViewModel+Favorites`, `+History`) featuring a Bidirectional Hero Card, Compare-All Matrix, and centered Guide sheet.

&nbsp;&nbsp;&nbsp;&nbsp;ii. Decoupled Unit Converter models, services, view models, and views for clean standalone module extraction with zero third-party dependencies.

e. **Phase 3.5 — Menu Bar Quick Convert, Keyboard Shortcuts & Test Suite:**

&nbsp;&nbsp;&nbsp;&nbsp;i. Upgraded **Menu Bar Quick Access** (`MenuBarQuickAccessView`) with fast Quick Convert workflows.

&nbsp;&nbsp;&nbsp;&nbsp;ii. Added conflict-free macOS keyboard shortcuts (`⌘K`, `⇧⌘S`, `⌘S`, `⇧⌘C`, `⌥⌘C`, `⌘D`, `⌥⌘P`, `⌥⌘G`, `⌘Y`, `⌘Z`/`⇧⌘Z`).

&nbsp;&nbsp;&nbsp;&nbsp;iii. Expanded SwiftPM test coverage with `UnitQueryParserTests`, `UnitStorageAndFavoritesTests`, `UnitConverterShortcutsAndMenuBarTests`, and updated `UnitConverterTests`.

---

## [0.1.0] — Core Foundation

### Added

a. Initial native macOS SwiftUI `NavigationSplitView` architecture with Swift 6 strict concurrency and zero third-party dependencies.

b. **Menu Bar Quick Access** companion popover (`MenuBarQuickAccessView`).

c. Foundational **Unit Converter** models, services, and native macOS typography scale.
