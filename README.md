# PocketKit

**Everyday Mac Utilities — Built 100% Native for macOS**

PocketKit is an **offline-first**, zero-dependency macOS utility suite built with **Swift**, **SwiftUI**, and **Swift 6 strict concurrency**. Designed around Apple Human Interface Guidelines (HIG), it brings three core daily utilities—**QR Code Studio**, **Smart Unit Converter**, and **Developer Tools**—together in one fast, lightweight native Mac app with **Menu Bar Quick Access**.

![macOS](https://img.shields.io/badge/macOS-15.6%2B-000000?logo=apple&logoColor=white)
![Hardware](https://img.shields.io/badge/Hardware-Apple%20Silicon-1D1D1F?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6%20Strict%20Concurrency-F05138?logo=swift&logoColor=white)
![Architecture](https://img.shields.io/badge/Architecture-Offline--First-2E7D32)
![Dependencies](https://img.shields.io/badge/Third--Party%20Dependencies-Zero-0A66C2)
![Tests](https://img.shields.io/badge/Tests-1%2C310%20Passing-2E7D32)
![Milestone](https://img.shields.io/badge/Milestone-v0.4--core--hardened-6A1B9A)

---

## Core Design Principles

a. **Offline-First Architecture:** All core QR generation, reverse parsing, unit conversion, developer text/data processing, styling, export, and local persistence run 100% offline on-device with zero telemetry or cloud accounts. Optional network conveniences—such as live `MapKit` previews in Location QR codes (with automatic offline fallback) and 1-click browser link verification in Social QR codes—never block offline workflows.

b. **Zero Third-Party Dependencies:** Built exclusively on native Apple frameworks (`SwiftUI`, `AppKit`, `CoreImage`, `Vision`, `MapKit`, `UniformTypeIdentifiers`).

c. **Native macOS Craft:** Clean `NavigationSplitView` layout, unified `PocketTypography` desktop scale (`11.5pt–15pt`), Light & Dark Mode contrast polish (including Increased Contrast support), native Liquid Glass controls, conflict-free macOS menu bar commands, and `1040 × 730` minimum window safety.

d. **Standalone-Ready Modularity:** Each core workspace (**QR Code Studio**, **Unit Converter**, **Developer Tools**) is strictly decoupled with independent models, services, private atomic JSON stores (`0o600` files / `0o700` directories), and view models.

---

## Features & Current Progress

### 1. QR Code Studio — Complete & Audit-Hardened (`v0.2` → `v0.4`)

A studio-grade, offline-first QR generator, designer, organizer, and batch exporter organized in a balanced **55% / 45% Bento workspace**.

#### 9 Offline-First Templates

a. **URL / Text** — Links and arbitrary UTF-8 text.

b. **Wi-Fi** — WPA/WPA2, WEP, and Open network credentials with hidden SSID support.

c. **Contact (vCard)** — Structured contact cards with country/region catalog support.

d. **Email** — Recipient, subject, and body encoding.

e. **Phone / SMS** — Unified template with native Liquid Glass `Call | SMS` segmented switch (`tel:` and `SMSTO:` with full UTF-8 support).

f. **Event** — Calendar event payloads with a custom macOS date/time picker sheet.

g. **Location** — Coordinate-based location QR codes with live `MapKit` preview and graceful offline fallback.

h. **WhatsApp** — Click-to-chat (`wa.me`) links with RFC 3986 percent-encoding and full UTF-8 message support.

i. **Social** — 9 platforms (**LinkedIn, GitHub, Instagram, X, Threads, Reddit, YouTube, Facebook, Telegram**) featuring a 3×3 offline vector brand logo grid, smart URL/handle normalization, live generated link card (`Copy Link` & `Open`), and a 1-click undoable **Quick Brand Kit** (`Brand Color`, `Center Logo`, `Quick Caption`).

#### Preview, Inspector, Library, Export & Hardening

a. **Live Scan-Verified Preview:** Real-time contrast verification (`Scan-Verified`), error correction & byte metadata pills, and 1-click `Copy Image` (dual PNG + TIFF), `Export`, and `Share`.

b. **Styling Inspector & Presets:** Full `Style`, `Center`, and `Caption` Inspector with reusable presets (`Save Style`), gradients, transparent background, module/eye shapes, quiet zone control, and full Undo/Redo (`⌘Z` / `⇧⌘Z`).

c. **Saved QR Folders & Library:** Collapsible `FOLDERS` sidebar section, 1-click `Save` / `New Folder & Save` from Preview with duplicate-name protection, and `QRFolderGalleryView` with in-memory thumbnails, multi-select (`⌘+Click`, drag marquee, `⌘+A`), `Open in Studio`, `Copy PNG`, rename, move, and confirmed delete—persisted atomically on disk with write-failure protection.

d. **History, Reverse Import & High-Res / Batch Export:** Lossy-recoverable local History with `.corrupt-` quarantine backups, reverse payload parser (`Import`) supporting all 9 template types, crisp **PNG** (`512 px`, `1,024 px`, `2,048 px`, `4,096 px`), vector **SVG**, **PDF**, and **Batch QR Export** from CSV/TXT or multi-line input.

### 2. Smart Unit Converter — Complete & Audit-Hardened (`v0.3` → `v0.4`)

A fast, offline-first measurement workspace with natural-language query parsing, inline math evaluation, atomic local persistence, and a standalone-ready Swift 6 module architecture.

#### 15 Offline Categories in 3 Collapsible Sidebar Groups

a. **Everyday (7):** Length, Weight, Temperature (including Rankine `°R` & absolute-zero guard), Area, Volume (including Imperial Pint `imp pt` & Imperial Gallon `imp gal`), Time, and Speed (including `Mach` & knots `kn`).

b. **Science & Engineering (5):** Pressure, Energy, Power, Angle, and Frequency.

c. **Computing & Design (3):** Digital Storage (`SI 1000` vs `IEC 1024`), Data Rate, and CSS & Print (`px`, `pt`, `pc`, `rem`, `in`, `mm`, `cm` with configurable `rem` base).

#### Pure-Swift Engine, Smart Bar & Hardened Persistence

a. **Pure-Swift Offline Engine:** Overflow/underflow-safe typed scaling (`UnitScale`), cached `NSLock`-protected POSIX formatters, inline math expression evaluator (`+ - * / ^ ( )`, scientific notation, and feet-and-inches `5'11"` with NBSP support), live conversion formulas, and compound readouts (`ft + in`, `lb + oz`, `d h m s`).

b. **Natural Query Parser (`⌘K`) & Cross-Category Search:** Instant parsing of everyday and technical queries—such as `180 cm to ft`, `250 mbps -> mb/s`, `5' 11" to cm`, `25℃ to ℉`, and `1 gib to gb`—with alias resolution, Unicode normalization (`μ`/`℃`/`℉`), and 512-character input ceilings across all 15 categories.

c. **Offline Atomic Persistence:** Disk-backed private JSON store (`Application Support/PocketKit/UnitConverter/`, `0o600` permissions, 10 MB read guard, lossy element recovery, and `didFailToLoad*` overwrite protection) for searchable History, Pinned Favorite Pairs, per-category last-used units, and a 50-step window-scoped Undo/Redo stack (`⌘Z` / `⇧⌘Z`, Caps-Lock-safe).

d. **Native macOS UX & Standalone Architecture:** Bidirectional Hero Card, Compare-All Matrix with alias filtering, scrollable responsive Guide sheet, and zero third-party dependencies ready for independent extraction.

### 3. Developer Tools — Core Engine & Audit-Hardened (`v0.4` — Testing & UI/UX Polish Next)

A comprehensive offline developer workspace backed by dedicated Swift 6 services, smart clipboard detection, and atomic local persistence (exhaustive matrix/round-trip testing and final UI/UX polish scheduled next).

a. **JSON Studio Pro & Data Formats:** Custom line-numbered JSON editor (`LineNumberedJSONEditor`), read-only code output (`ReadOnlyCodeOutputView`), large-file handling (`LargeFileManager`), formatting/minifying/inspection (`DeveloperToolService+JSONPro`), format conversion (`DevFormatConverterService`), and structured diffing (`DevDiffService`).

b. **Web, Encoders & Escaping:** Base64/Hex/encoding transforms (`DevEncodingService`), URL inspector & parser (`DevURLInspectorService`), and string escape/unescape utilities (`DevEscapeService`).

c. **Security, Crypto & Identifiers:** Offline cryptographic hashing (`DevCryptoHashService`), JWT inspection & decoding (`DevJWTService`), and developer identifier/secret generation (`DevIdentifierService`).

d. **Engineering, SQL & Text Utilities:** Number base conversions (`DevNumberBaseService`), color conversions (`DevColorService`), regex testing (`DevRegexService`), timestamp & cron utilities (`DevTimeCronService`), SQL & text utilities (`DevSQLAndTextService`), and Smart Paste auto-detection (`DevSmartDetectorService`).

e. **Workspace Persistence & Quick Navigation:** `⌘K` Quick Jump bar, pinned tools, searchable History, reusable Snippets, and atomic local storage (`DevToolsStorageService`).

### 4. Menu Bar Quick Access & Core App Shell — Hardened (`v0.4`)

A lightweight, always-ready macOS menu bar companion (`MenuBarQuickAccessView`, `wrench.and.screwdriver`) and hardened multi-window app shell.

a. **Quick Convert, Quick QR & Quick Dev:** Instant unit conversions with pinned pairs & smart queries (512-char sanitized ceiling), debounced Quick QR generation (4,096-char ceiling) with PNG+TIFF clipboard copy, and background-threaded Quick Dev JSON/Base64/URL tools (100 KB Quick Access guard).

b. **Deterministic Multi-Window Routing:** `MainWindowRegistry` and `PendingWindowNavigationStore` ensure `Open Full Window` and `⌘1`/`⌘2`/`⌘3` route accurately to the real main workspace window—never mistaking `About PocketKit`, popovers, or sheets for a main window.

c. **Native macOS Lifecycle & Focus Safety:** Reference-counted click-outside focus dismissal (`ClickOutsideFocusDismissal`) that respects system panels (`NSSavePanel`, `NSOpenPanel`, `NSColorPanel`, `NSFontPanel`) and titlebar controls, single-instance `About PocketKit` window (`AboutPocketKitView`), and conflict-free scene-scoped menu commands.

---

## Codebase Audit & Verification Status

All four architectural layers (**Developer Tools**, **QR Code Studio**, **Unit Converter**, and **Shared App & Core Shell**) have completed line-by-line code audits and batch hardening on `develop`:

| Metric | Current Verified Status |
| :--- | :--- |
| **App Source (`PocketKit/`)** | 107 Swift files (88,583 lines) |
| **Test Suite (`PocketKitTests/`)** | 45 Swift files (35,563 lines) |
| **Automated Tests** | **1,310 / 1,310 passing** (352 XCTest + 958 Swift Testing) |
| **Concurrency & Build** | Swift 6 Strict Concurrency — **0 errors, 0 warnings** (parallel & sequential `swift test`) |
| **Module Decoupling** | **0 cross-module references** between QR Code Studio, Unit Converter, Developer Tools, and Shared Utils |

---

## Menu Bar Commands & Keyboard Shortcuts

| Menu | Command | Shortcut | Scope / Action |
| :--- | :--- | :--- | :--- |
| **Tools** | QR Code Studio | `⌘1` | Switch to (or open) QR Code Studio |
| **Tools** | Smart Unit Converter | `⌘2` | Switch to (or open) Smart Unit Converter |
| **Tools** | Developer Tools | `⌘3` | Switch to (or open) Developer Tools |
| **File** | Save QR as PNG... | `⌘S` | QR Studio: Export active QR code as PNG |
| **File** | Save Conversion to History | `⌘S` | Unit Converter: Save active conversion to History |
| **File** | Save QR Style Preset... | `⌥⌘S` | QR Studio: Save current QR style as a reusable preset |
| **File** | Batch Export QR Codes... | `⇧⌘B` | QR Studio: Open Batch QR Export sheet |
| **File** | Print QR Code... | `⌘P` | QR Studio: Print active QR code |
| **Edit** | Copy QR Image / Copy Converted Value | `⇧⌘C` | QR Studio: Copy PNG+TIFF / Unit Converter: Copy result |
| **Edit** | Copy Conversion Equation | `⌥⌘C` | Unit Converter: Copy formatted conversion equation |
| **Edit** | Paste & Decode QR Image | `⇧⌘V` | QR Studio: Decode a QR image from clipboard into Studio |
| **Edit** | Smart Paste from Clipboard | `⇧⌘V` | Developer Tools: Auto-detect and route clipboard content |
| **Edit** | Reset QR Style | — | QR Studio: Reset QR visual styling to defaults |
| **Edit** | Undo / Redo | `⌘Z` / `⇧⌘Z` | Undo or redo mutations (QR styles & 50-step Unit Converter stack) |
| **View** | Show History | `⌘Y` | Toggle History popover (QR Studio, Unit Converter, or Developer Tools) |
| **Converter** | Focus Smart Quick Bar | `⌘K` | Unit Converter: Focus natural-language Smart Quick Bar |
| **Converter** | Swap Units | `⇧⌘S` | Unit Converter: Swap source and target units |
| **Converter** | Pin / Unpin Current Pair | `⌘D` | Unit Converter: Toggle current unit pair in Favorites |
| **Converter** | Show Pinned Pairs / Guide | `⌥⌘P` / `⌥⌘G` | Unit Converter: Toggle Pinned Pairs popover or Guide sheet |
| **Developer** | Focus Quick Jump | `⌘K` | Developer Tools: Focus Quick Jump tool launcher |
| **Developer** | Pin / Unpin Current Tool | `⌘D` | Developer Tools: Toggle active developer tool in Pinned section |
| **Developer** | Developer Tools Guide | `⌥⌘G` | Developer Tools: Open Developer Tools Guide |

---

## Project Structure

~~~text
PocketKit/
├── Package.swift
├── CHANGELOG.md
├── PocketKit/
│   ├── PocketKitApp.swift                       # App scenes, conflict-free menu commands, background temp cleanup
│   ├── ContentView.swift                        # NavigationSplitView shell, MainWindowRegistry, sidebar & folder actions
│   ├── Models/
│   │   ├── ToolSection.swift                    # Decoupled ToolSection, SidebarDestination, PocketKitNavigation
│   │   ├── AddressRegionCatalog.swift           # Country/region catalog for Contact QR
│   │   ├── DeveloperTool.swift                  # Developer tool catalog & groups
│   │   ├── DevToolsPersistenceModels.swift      # Developer Tools history, snippet & preference models
│   │   ├── TextToolModel.swift
│   │   ├── QRBatchModels.swift
│   │   ├── QRCodeModel.swift
│   │   ├── QRDesignSnapshot.swift
│   │   ├── QRHistoryEntry.swift
│   │   ├── QRStylePreset.swift
│   │   └── UnitConverterModel.swift             # 15 cached categories, typed scales, resilient persistence models
│   ├── Services/
│   │   ├── DeveloperToolService*.swift          # Core + JSON Studio Pro
│   │   ├── Dev*Service.swift                    # Color, CryptoHash, Diff, Encoding, Escape, FormatConverter,
│   │   │                                        # Identifier, JWT, NumberBase, Regex, SQLAndText, SmartDetector,
│   │   │                                        # TimeCron, ToolsStorage, URLInspector
│   │   ├── LargeFileManager.swift               # Large-file streaming & safety limits
│   │   ├── QRBatchExporter.swift & QRBatchParser.swift
│   │   ├── QRCodeService*.swift                 # Core, Parser, PDF, Rendering, SVG
│   │   ├── QRHistoryStore.swift & QRStylePresetStore.swift
│   │   ├── HistoryStorageService.swift          # Unit Converter atomic JSON store with lossy recovery
│   │   ├── UnitConversionService.swift          # Overflow/underflow-safe conversion & cached formatters
│   │   ├── UnitExpressionParser.swift           # Inline math & feet-and-inches evaluator
│   │   ├── UnitFormulaAndCompoundService.swift  # Live formulas & compound readouts
│   │   └── UnitQueryParser.swift                # Natural query parser & cross-category unit search
│   ├── ViewModels/
│   │   ├── DeveloperToolsWorkspaceViewModel*.swift  # Core, Favorites, History, Snippets
│   │   ├── TextToolViewModel*.swift                 # Core, LargeFile, Operations
│   │   ├── QRCodeViewModel*.swift                   # Core, Batch, Export, Generation, History, Presets, Snapshot, Templates, Undo
│   │   └── UnitConverterViewModel*.swift            # Core, Favorites, History
│   ├── Views/
│   │   ├── AboutPocketKitView.swift             # Single-instance About window
│   │   ├── MenuBarQuickAccessView.swift         # Menu Bar Quick Access (Convert, QR, Dev)
│   │   ├── DevTools/                            # DeveloperToolsStudioView, JSON, Diff, Encoders, Crypto, JWT, Regex, SQL, Popovers
│   │   ├── LineNumberedJSONEditor.swift & ReadOnlyCodeOutputView.swift
│   │   ├── CountryPickerView.swift, QRBatchExportSheet.swift, QREventDateTimePickerSheet.swift, QRLocationMapPreview.swift
│   │   ├── QRCodeStudioView*.swift              # Bento Studio, Forms, Preview, Inspector, Popovers, Folder Gallery
│   │   └── UnitConverterView*.swift             # Core, SmartBar, HeroCard, CompareMatrix, History, Favorites, Guide
│   └── Utils/
│       ├── AdaptiveStyles.swift                 # Light/Dark & Increased Contrast styles
│       ├── ClickOutsideFocusDismissal.swift     # Reference-counted, panel-safe outside-click focus dismissal
│       ├── LiquidGlassSegmentedControl.swift    # Native macOS 27+ Liquid Glass tabs / segmented fallback
│       ├── PasteboardHelper.swift               # Dual PNG+TIFF image & text clipboard helper
│       ├── QRLocationSupport.swift
│       └── View+Extensions.swift                # Centralized PocketTypography scale & CopyButton
└── PocketKitTests/                              # 45 test files (1,310 tests: 352 XCTest + 958 Swift Testing)
    ├── Batch1AuditHardeningTests.swift … Batch6AuditHardeningTests.swift
    ├── Dev*.swift & DeveloperTools*.swift       # Core, Detector, Data/Formats, Engineering, Security/Crypto, Web, Persistence
    ├── QRBatch1AAuditHardeningTests.swift … QRBatch5CAuditHardeningTests.swift
    ├── QR*.swift                                # Core/Parser, BatchExport, HardeningV033, QuickActions, Studio, Undo, Snapshot, History, Presets
    ├── UnitBatch1AAuditHardeningTests.swift … UnitBatch3BAuditHardeningTests.swift
    ├── Unit*.swift                              # Converter, HardeningV032, Shortcuts/MenuBar, QueryParser, Storage/Favorites
    ├── SharedShellBatch1AuditHardeningTests.swift & SharedShellBatch2AuditHardeningTests.swift
    └── MenuBarAndRoutingTests.swift
~~~

---

## Requirements & Building

### System Requirements

a. **macOS 15.6 (Sequoia)** or later

b. **Mac with Apple Silicon**

c. **Xcode** with Swift 6 toolchain (for building from source)

### Run the App (Xcode)

1. Open `PocketKit.xcodeproj` in Xcode.
2. Select the `PocketKit` scheme (`My Mac`) and press **`⌘R`** to build and run.

### Run the Unit Test Suite (Terminal)

PocketKit maintains a comprehensive `PocketKitCore` SwiftPM test suite covering all three core utilities, shared app shell routing, persistence recovery, and audit hardening regressions:

~~~bash
swift test
~~~

For deterministic sequential execution:

~~~bash
swift test --no-parallel
~~~

---

## Roadmap

- [x] **v0.1** — Core macOS architecture, Menu Bar Quick Access, Unit Converter foundation, Developer Tools foundation
- [x] **v0.2 (`v0.2-qr-studio-complete`)** — Complete Offline-First QR Code Studio (9 templates, Quick Brand Kit, Saved QR Folders, Batch Export, App-Wide Typography Polish)
- [x] **v0.3 (`v0.3-unit-converter`)** — Complete Offline-First Smart Unit Converter (15 categories, inline math & natural query parser, atomic persistence, Compare-All Matrix, upgraded Menu Bar Quick Convert)
- [x] **v0.4 (Core Engine & Full 4-Layer Audit Hardening)** — Expanded Developer Tools engine + line-by-line audit and hardening across Developer Tools, QR Code Studio, Unit Converter, and Shared App/Core Shell (`1,310` passing tests, `0` warnings)
- [ ] **v0.4 (Next)** — Exhaustive Matrix & Round-Trip Test Suite across all three modules, followed by Developer Tools UI/UX polish (`feature/v0.4-dev-studio-ui`)
- [ ] **v1.0** — Final App Icon, QA pass, and Mac App Store submission
