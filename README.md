<p align="left">
  <img src="BrandAssets/UnitPin/AppIcon.appiconset/icon_128x128@2x.png" width="96" height="96" alt="UnitPin App Icon" />
</p>

# UnitPin

**Fast Offline Unit Converter — Built Natively for macOS**

UnitPin is an **offline-first**, zero-dependency macOS unit converter by **Lornwell Software**, built with **Swift**, **SwiftUI**, and **Swift 6 strict concurrency**. Designed around Apple Human Interface Guidelines (HIG), it pairs a pure-Swift precision conversion engine across **15 measurement categories** with natural-language query parsing (`⌘K`), inline math evaluation, a Compare-All Matrix, Pinned Pairs, atomic local persistence, and **Menu Bar Quick Convert**.

![Publisher](https://img.shields.io/badge/Publisher-Lornwell%20Software-1D1D1F)
![macOS](https://img.shields.io/badge/macOS-15.6%2B-000000?logo=apple&logoColor=white)
![Hardware](https://img.shields.io/badge/Hardware-Apple%20Silicon-1D1D1F?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6%20Strict%20Concurrency-F05138?logo=swift&logoColor=white)
![Architecture](https://img.shields.io/badge/Architecture-Fully%20Offline-2E7D32)
![Dependencies](https://img.shields.io/badge/Third--Party%20Dependencies-Zero-0A66C2)
![Tests](https://img.shields.io/badge/Tests-443%20Passing-2E7D32)
![License](https://img.shields.io/badge/License-MIT-6A1B9A)

---

## Core Design Principles

a. **Fully Offline & Zero-Network Privacy:** Every conversion, natural-language query, inline expression, formula, compound readout, and local preference runs entirely on-device with zero network entitlements, zero telemetry, and zero cloud accounts.

b. **Zero Third-Party Dependencies:** Built exclusively on native Apple frameworks (`SwiftUI`, `AppKit`, `Foundation`, `Observation`, `IOKit`) for instant launch, minimal footprint, and long-term platform stability.

c. **Native macOS Craft & Adaptive Polish:** Clean `NavigationSplitView` workspace (`1040 × 730` minimum window safety, `1120 × 760` default), centralized `UnitPinTypography` desktop scale (`11.5pt–15pt`), WCAG-tuned Light & Dark Mode adaptive contrast (`AdaptiveStyles`, including Increased Contrast support), native Liquid Glass segmented controls (`LiquidGlassSegmentedControl`), conflict-free scene-scoped menu commands, and a single-instance `280 × 200` About window (`AboutUnitPinView`).

d. **Touch-Ready Hybrid Ergonomics:** Always-on hybrid pointer + touch baseline (`TouchErgonomics`) preserves calm macOS desktop density while providing `≥ 36pt` fingertip hit targets and hover-free secondary action visibility, paired with hardware-gated opt-in **Touch Comfort Spacing** (`44pt` hit targets and roomier rows) on touchscreen-capable Macs.

---

## Features & Capabilities

### 1. 15 Offline Categories Across 3 Collapsible Sidebar Groups

All 15 measurement categories live in cached zero-allocation unit catalogs (`UnitConverterModel.swift`) organized into three collapsible sidebar groups:

| Group | Category | Units & Highlights |
| :--- | :--- | :--- |
| **Everyday (7)** | **Length** | `nm`, `µm`, `mm`, `cm`, `m`, `km`, `in`, `ft`, `yd`, `mi`, `nmi` — plus feet-and-inches (`5' 11"`) parsing & compound readout |
| | **Weight** | `µg`, `mg`, `g`, `kg`, `t`, `oz`, `lb`, `st`, `ton` — plus automatic `lb + oz` compound readout |
| | **Temperature** | `°C`, `°F`, `K`, `°R` (Rankine) — with absolute-zero physics guard (`< 0 K`) and offset cancellation cleanup |
| | **Area** | `mm²`, `cm²`, `m²`, `ha`, `km²`, `in²`, `ft²`, `yd²`, `ac`, `mi²` |
| | **Volume** | `mL`, `cL`, `L`, `m³`, `tsp`, `tbsp`, `fl oz`, `cup`, `pt`, `qt`, `gal`, `in³`, `ft³`, `imp pt`, `imp gal` |
| | **Time** | `ns`, `µs`, `ms`, `s`, `min`, `hr`, `day`, `wk`, `mo`, `yr` — plus automatic `d h m s` compound readout |
| | **Speed** | `m/s`, `km/h`, `mph`, `ft/s`, `kn`, `Mach` |
| **Science & Engineering (5)** | **Pressure** | `Pa`, `kPa`, `MPa`, `bar`, `mbar`, `atm`, `psi`, `mmHg` |
| | **Energy** | `J`, `kJ`, `MJ`, `cal`, `kcal`, `Wh`, `kWh`, `BTU`, `eV` |
| | **Power** | `mW`, `W`, `kW`, `MW`, `hp`, `PS` |
| | **Angle** | `°`, `rad`, `grad`, `′`, `″`, `rev` |
| | **Frequency** | `Hz`, `kHz`, `MHz`, `GHz`, `RPM` |
| **Computing & Design (3)** | **Digital Storage** | `b`, `B`, `KB`–`PB` (`SI 1000`) and `KiB`–`PiB` (`IEC 1024`) toggle — with cross-standard `GiB ⇄ GB` conversions |
| | **Data Rate** | `bps`, `Kbps`, `Mbps`, `Gbps`, `Tbps`, `B/s`, `KB/s`, `MB/s`, `GB/s` — with case-sensitive bit-vs-byte precision |
| | **CSS & Print** | `px`, `pt`, `pc`, `rem`, `in`, `mm`, `cm` — with configurable `rem` root font size (default `16 px`) |

### 2. Pure-Swift Precision Engine, Smart Bar & Inline Math

a. **Bidirectional Hero Card (`UnitConverterView+HeroCard.swift`):** Edit either the source or target field directly without rounding-loop drift, swap units (`⇧⌘S`), adjust decimal precision, inspect live conversion formulas and exact scale factors (`UnitFormulaAndCompoundService`), and read automatic compound splits (`ft + in`, `lb + oz`, `d h m s`).

b. **Smart Quick Bar & Natural-Language Query Parser (`⌘K`, `UnitQueryParser`):** Instantly parse everyday and technical queries across all 15 categories—such as `180 cm to ft`, `250 mbps -> mb/s`, `5' 11" to cm`, `25℃ to ℉`, and `1 gib to gb`—with alias resolution, Unicode normalization (`μ`/`℃`/`℉`), cross-category unit search, case-sensitive bit-vs-byte and SI prefix conflict guards, and a 512-character input ceiling.

c. **Inline Mathematical Expression Evaluator (`UnitExpressionParser`):** Evaluate arithmetic directly inside inputs—supporting `+ - * / ^ ( )`, scientific notation (`1.5e-3`), feet-and-inches notation (`5'11"`, NBSP & curly quotes), division-by-zero checks, and nesting depth guards (`maxParenthesisDepth = 32`, `maxPowerDepth = 64`).

d. **Overflow/Underflow & Physics Guards (`UnitConversionService`):** Typed scaling (`UnitScale`), zero floating-point identity drift, subnormal/overflow fallback paths, cached `NSLock`-protected `en_US_POSIX` formatters, precision-respecting scientific notation (`≥ 1e12` or tiny decimals), and `isBelowAbsoluteZero` temperature validation.

### 3. Compare-All Matrix, Pinned Pairs, History & Guide

a. **Compare-All Matrix (`UnitConverterView+CompareMatrix.swift`):** View simultaneous conversions across every unit in the active category with per-category search/alias filtering (`mcg`, `kph`, `sqm`, `torr`, Unicode symbols) and 1-click copy.

b. **Pinned Favorite Pairs (`UnitConverterView+FavoritesPopover.swift`):** Pin/unpin go-to unit pairs (`⌘D`), reorder favorites, and jump straight to saved pairs (`⌥⌘P`) with live cross-surface synchronization between the main window and Menu Bar Quick Convert.

c. **Searchable Conversion History (`UnitConverterView+HistoryPopover.swift`):** Filter past conversions (`⌘Y`, up to 200 entries), restore entries verbatim, deduplicate consecutive saves (`⌘S`), and bulk-delete via native Edit-mode multi-select.

d. **Interactive Guide Sheet (`UnitConverterView+GuidePopover.swift`):** Scrollable, parent-window-responsive quick reference (`⌥⌘G`) covering Smart Bar queries, inline math syntax, SI metric prefixes, categories, and keyboard shortcuts.

e. **50-Step Window-Scoped Undo/Redo:** Full state snapshots (`UnitConverterSnapshot`, `maxUndoDepth = 50`) covering category, storage mode, units, precision, `rem` base, and bidirectional input state—backed by a text-field-safe, Caps-Lock-safe key monitor (`UnitConverterUndoKeyMonitor`).

### 4. Menu Bar Quick Convert & Native macOS Shell

a. **Menu Bar Quick Convert (`MenuBarExtra` & `MenuBarQuickAccessView`):** Always-ready menu bar companion (`arrow.left.arrow.right`) for instant conversions, Smart Query input (512-character sanitized ceiling), live-synced Pinned Pairs, and 1-click `Open Full Window`.

b. **Deterministic Multi-Window Routing (`MainWindowRegistry`):** Weakly tracks live main workspace windows so menu bar actions and commands always target a real workspace window—never mistaking `About UnitPin`, Settings, popovers, or sheets for a main window.

c. **Native Focus & Adaptive Controls:** Reference-counted click-outside focus dismissal (`ClickOutsideFocusDismissal`) that respects system panels, native `.tabs` Liquid Glass capsule controls on macOS 27+ with `.segmented` fallback (`LiquidGlassSegmentedControl`), and hardware-gated **Touch Comfort Spacing** in `Settings` (`⌘,`) and the `View` menu.

---

## Codebase Audit & Verification Status

UnitPin's standalone codebase has completed full line-by-line audit hardening, exhaustive matrix round-trip verification, and Swift 6 strict concurrency validation:

| Metric | Current Verified Status |
| :--- | :--- |
| **Bundle Identifier** | `com.lornwell.unitpin` (Version `1.0`) |
| **App Source (`UnitPin/`)** | 26 Swift files (14,118 lines) |
| **Test Suite (`UnitPinTests/`)** | 15 Swift files (10,149 lines) |
| **Automated Tests** | **443 / 443 passing** (213 XCTest + 230 Swift Testing) |
| **Concurrency & Build** | Swift 6 Strict Concurrency (`complete`) — **0 errors, 0 warnings** |
| **Third-Party Dependencies** | **0** (Apple frameworks only) |

---

## Menu Bar Commands & Keyboard Shortcuts

| Menu | Command | Shortcut | Action |
| :--- | :--- | :--- | :--- |
| **UnitPin** | About UnitPin | — | Open single-instance `280 × 200` About window |
| **UnitPin** | Settings... | `⌘,` | Open Interaction settings (`Touch Comfort Spacing`) |
| **File** | Save Conversion to History | `⌘S` | Save the active conversion to persistent History |
| **Edit** | Copy Converted Value | `⇧⌘C` | Copy the formatted converted result to the clipboard |
| **Edit** | Copy Conversion Equation | `⌥⌘C` | Copy the full formatted conversion equation |
| **Edit** | Undo / Redo | `⌘Z` / `⇧⌘Z` | Step through the 50-step converter Undo/Redo stack (text-field-safe) |
| **View** | Show / Hide Sidebar | `⌃⌘S` | Toggle the collapsible 3-group category sidebar |
| **View** | Show Conversion History | `⌘Y` | Toggle the searchable Conversion History popover |
| **View** | Touch Comfort Spacing | — | Toggle roomier touch spacing (enabled on touchscreen Macs) |
| **Converter** | Focus Smart Quick Bar | `⌘K` | Focus the natural-language Smart Quick Bar |
| **Converter** | Swap Units | `⇧⌘S` | Swap source and target units cleanly |
| **Converter** | Pin / Unpin Current Pair | `⌘D` | Toggle the current unit pair in Pinned Pairs |
| **Converter** | Show Pinned Pairs | `⌥⌘P` | Toggle the Pinned Pairs popover |
| **Converter** | UnitPin Guide | `⌥⌘G` | Toggle the responsive UnitPin Guide sheet |
| **Converter** | Undo / Redo Conversion | — | Invoke converter state Undo or Redo directly from the menu |

---

## Privacy & Security

UnitPin is engineered as a strictly sandboxed, zero-network offline utility:

| Security Control | Verified Implementation |
| :--- | :--- |
| **App Sandbox (`UnitPin/UnitPin.entitlements`)** | `com.apple.security.app-sandbox = true` — **zero** network client/server, location, printing, camera, microphone, or external file-access entitlements |
| **Local Storage Path** | `~/Library/Application Support/UnitPin/UnitConverter/` (`history.json`, `favorites.json`, `preferences.json`) |
| **File & Directory Permissions** | Private POSIX permissions (`0o700` directories, `0o600` files) enforced on creation and replacement |
| **Atomic Persistence & Recovery** | Temp-file + POSIX atomic `rename` writes, 10 MB regular-file read guard, lossy per-element JSON array recovery, `.corrupt-` quarantine backups (`0o600`), and `didFailToLoad*` overwrite protection |

---

## Project Structure

~~~text
UnitPin/
├── Package.swift                                    # Standalone SwiftPM library & unit test manifest
├── CHANGELOG.md                                     # Release & engineering history
├── LICENSE                                          # MIT License (Lornwell Software)
├── BrandAssets/
│   └── UnitPin/
│       ├── BrandMark.svg                            # Vector UnitPin brand mark
│       ├── AppIcon.appiconset/                      # Locked macOS app icon set (16px–1024px)
│       └── Layered/                                 # Layered icon source assets
├── UnitPin.xcodeproj/                               # Native macOS Xcode project (com.lornwell.unitpin)
├── UnitPin/
│   ├── UnitPinApp.swift                             # Scenes (WindowGroup, About, MenuBarExtra, Settings) & commands
│   ├── ContentView.swift                            # NavigationSplitView shell, 3-group sidebar, MainWindowRegistry
│   ├── Info.plist                                   # Bundle display metadata & copyright
│   ├── UnitPin.entitlements                         # Strict App Sandbox (zero network entitlements)
│   ├── Assets.xcassets/                             # AppIcon & accent resources
│   ├── Models/
│   │   └── UnitConverterModel.swift                 # 15 cached categories, typed UnitScale, persistence models
│   ├── Services/
│   │   ├── HistoryStorageService.swift              # Private atomic JSON store (0o600/0o700) & lossy recovery
│   │   ├── UnitConversionService.swift              # Overflow/underflow-safe math, absolute-zero guard, POSIX formatters
│   │   ├── UnitExpressionParser.swift               # Inline math & feet-and-inches evaluator with depth guards
│   │   ├── UnitFormulaAndCompoundService.swift      # Live conversion formulas & compound readouts
│   │   └── UnitQueryParser.swift                    # Natural-language query parser & cross-category unit search
│   ├── ViewModels/
│   │   ├── UnitConverterViewModel.swift             # @Observable converter state, bidirectional sync, 50-step Undo/Redo
│   │   ├── UnitConverterViewModel+Favorites.swift   # Pinned pairs management & cross-surface sync
│   │   └── UnitConverterViewModel+History.swift     # Searchable history, deduplication & persistence coordination
│   ├── Views/
│   │   ├── AboutUnitPinView.swift                   # Single-instance 280×200 About window
│   │   ├── MenuBarQuickAccessView.swift             # Menu Bar Quick Convert popover & pinned pairs
│   │   ├── UnitConverterView.swift                  # Main converter canvas, command target, Undo/Redo key monitor
│   │   ├── UnitConverterView+SmartBar.swift         # Natural-language Smart Quick Bar (⌘K)
│   │   ├── UnitConverterView+HeroCard.swift         # Bidirectional Hero Card, precision, formulas & compound readout
│   │   ├── UnitConverterView+CompareMatrix.swift    # Compare-All Matrix with alias filtering
│   │   ├── UnitConverterView+FavoritesPopover.swift # Pinned Pairs popover & reordering
│   │   ├── UnitConverterView+HistoryPopover.swift   # Searchable History popover & Edit-mode multi-select
│   │   └── UnitConverterView+GuidePopover.swift     # Responsive Guide sheet
│   └── Utils/
│       ├── AdaptiveStyles.swift                     # Light/Dark & Increased Contrast adaptive styles
│       ├── ClickOutsideFocusDismissal.swift         # Reference-counted, panel-safe outside-click focus dismissal
│       ├── LiquidGlassSegmentedControl.swift        # Native macOS 27+ Liquid Glass .tabs / .segmented fallback
│       ├── PasteboardHelper.swift                   # Clipboard text & dual PNG+TIFF image helper
│       ├── TouchErgonomics.swift                    # Two-tier hybrid touch metrics & IOKit hardware gating
│       └── View+Extensions.swift                    # Centralized UnitPinTypography scale & CopyButton
└── UnitPinTests/                                    # 15 test files (443 tests: 213 XCTest + 230 Swift Testing)
    ├── UnitConverterTests.swift                     # Core conversion accuracy & formatting
    ├── UnitQueryParserTests.swift                   # Natural-language query & cross-category search
    ├── UnitStorageAndFavoritesTests.swift           # Atomic persistence, permissions, favorites & recovery
    ├── UnitConverterShortcutsAndMenuBarTests.swift  # Menu commands, shortcuts & Menu Bar Quick Convert
    ├── UnitConverterHardeningV032Tests.swift        # Deep edge-case & regression hardening
    ├── UnitExhaustiveMatrixRoundTripTests.swift     # Exhaustive 15-category matrix & round-trip verification
    ├── UnitBatch1AAuditHardeningTests.swift … UnitBatch3BAuditHardeningTests.swift
    ├── SharedShellBatch1AuditHardeningTests.swift & SharedShellBatch2AuditHardeningTests.swift
    ├── TouchErgonomicsTests.swift                   # Hardware-gated touch metrics & density contracts
    └── MenuBarAndRoutingTests.swift                 # MainWindowRegistry & multi-window routing
~~~

---

## Requirements & Building

### System Requirements

a. **macOS 15.6 (Sequoia)** or later

b. **Mac with Apple Silicon**

c. **Xcode** with Swift 6 toolchain (for building from source)

### Run the App (Xcode)

1. Open `UnitPin.xcodeproj` in Xcode.
2. Select the `UnitPin` scheme (`My Mac`) and press **`⌘R`** to build and run.

Or build from Terminal via `xcodebuild`:

~~~bash
xcodebuild -project UnitPin.xcodeproj -scheme UnitPin -configuration Debug build
~~~

### Run the Unit Test Suite (Terminal)

UnitPin ships with a fast, zero-dependency SwiftPM test suite covering all 15 unit categories, natural query parsing, inline math, atomic storage recovery, touch ergonomics, and shell routing (**443 tests: 213 XCTest + 230 Swift Testing**):

~~~bash
swift test
~~~

For deterministic sequential execution:

~~~bash
swift test --no-parallel
~~~

---

## Lornwell Software Suite

UnitPin is part of **Lornwell Software**'s suite of focused, native, offline-first macOS utilities:

| App | Focus | Repository |
| :--- | :--- | :--- |
| **UnitPin** | Offline Smart Unit Converter & Natural Query Bar | [OmarFaruk-000/UnitPin](https://github.com/OmarFaruk-000/UnitPin) |
| **QRDraft** | Offline QR Code Studio, Brand Kit & Batch Exporter | [OmarFaruk-000/QRDraft](https://github.com/OmarFaruk-000/QRDraft) |
| **DevTill** | Offline JSON, JWT & Developer Tools (`14` utilities + Large-File JSON) | [OmarFaruk-000/DevTill](https://github.com/OmarFaruk-000/DevTill) |

---

## License

Released under the **MIT License**. See [LICENSE](LICENSE) for details.
