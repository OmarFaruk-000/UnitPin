//
//  TouchErgonomics.swift
//  PocketKit
//

import AppKit
import Combine
import Foundation
import IOKit
import SwiftUI

/// Shared two-tier hybrid pointer + touch ergonomics tokens, hardware capability
/// gating, and view modifiers.
///
/// - **Always-On Hybrid Baseline (`touchComfort == false`):** Preserves calm,
///   slim macOS desktop visual density while ensuring fingertip-friendly hit
///   targets (`>= 36pt`), generous invisible grab zones, and hover-free resting
///   visibility for secondary actions.
/// - **Opt-In Touch Comfort Mode (`touchComfort == true`, touchscreen hardware only):**
///   Visibly increases row heights (`>= 40-44pt`), hit targets (`>= 44pt`), and
///   control spacing for comfortable direct-touch workflows.
///
/// Strictly standalone (`SwiftUI`, `Foundation`, `AppKit`, `IOKit` only) so it
/// can be reused directly across independent macOS apps with zero cross-module
/// dependencies.
enum TouchErgonomics {
    /// `UserDefaults` / `@AppStorage` persistence key for Opt-In Touch Comfort Mode.
    static let storageKey = "pocketkit.ui.touchComfortEnabled"

    /// Layout, hit-target, and hover-free opacity metrics for the active interaction density.
    struct Metrics: Equatable, Sendable {
        let minHitTarget: CGFloat
        let toolbarHitTarget: CGFloat
        let sidebarRowMinHeight: CGFloat
        let listRowMinHeight: CGFloat
        let controlSpacing: CGFloat
        let sectionSpacing: CGFloat
        let cardPadding: CGFloat
        let splitGrabWidth: CGFloat
        let chipMinSize: CGFloat
        let hoverActionRestingOpacity: Double

        /// Default hybrid desktop baseline: calm macOS density with invisible touch ergonomics.
        static let standard = Metrics(
            minHitTarget: 36,
            toolbarHitTarget: 36,
            sidebarRowMinHeight: 30,
            listRowMinHeight: 34,
            controlSpacing: 8,
            sectionSpacing: 12,
            cardPadding: 14,
            splitGrabWidth: 18,
            chipMinSize: 28,
            hoverActionRestingOpacity: 0.58
        )

        /// Opt-in Touch Comfort density: visibly roomier rows, spacing, and 44pt hit targets.
        static let comfort = Metrics(
            minHitTarget: 44,
            toolbarHitTarget: 44,
            sidebarRowMinHeight: 40,
            listRowMinHeight: 44,
            controlSpacing: 12,
            sectionSpacing: 16,
            cardPadding: 18,
            splitGrabWidth: 26,
            chipMinSize: 38,
            hoverActionRestingOpacity: 0.80
        )
    }

    /// Resolves whether Touch Comfort Mode should actually take effect.
    ///
    /// Always evaluates to `false` on non-touchscreen Macs even if a stale or migrated
    /// `UserDefaults` entry has `userPreference == true`.
    static func resolveEffectiveTouchComfort(
        userPreference: Bool,
        isTouchscreenSupported: Bool
    ) -> Bool {
        isTouchscreenSupported && userPreference
    }

    /// Resolves the active ergonomics metrics for the given Touch Comfort preference.
    static func metrics(touchComfort: Bool) -> Metrics {
        touchComfort ? .comfort : .standard
    }

    /// Computes hover-free resting vs active opacity for secondary inline actions.
    ///
    /// Never returns `0.0`, ensuring actions remain calmly discoverable and tappable
    /// without requiring pointer hover.
    static func actionOpacity(isHovered: Bool, isSelected: Bool, touchComfort: Bool) -> Double {
        if isHovered || isSelected {
            return 1.0
        }
        return metrics(touchComfort: touchComfort).hoverActionRestingOpacity
    }
}

// MARK: - Sandbox-Safe Touchscreen Hardware Detection

/// Read-only IORegistry HID capability probe for touchscreen displays.
///
/// Uses strictly read-only `IOServiceGetMatchingServices` + `IORegistryEntryCreateCFProperty`
/// inspection (`kIOMainPortDefault`) with zero private APIs and zero `IOHIDManagerOpen` calls,
/// avoiding macOS TCC / Input Monitoring permission prompts under App Sandbox.
enum TouchscreenCapabilityDetector {
    /// USB HID Digitizer usage page (`kHIDPage_Digitizer`).
    nonisolated static let digitizerUsagePage = 0x0D
    /// USB HID Touch Screen usage (`kHIDUsage_Dig_TouchScreen`), distinct from Touch Pad / Trackpad (`0x05`).
    nonisolated static let touchScreenUsage = 0x04

    /// Pure HID descriptor classifier for deterministic unit testing without physical hardware.
    ///
    /// Matches direct touchscreen digitizers (`0x0D / 0x04`) while excluding trackpads (`0x0D / 0x05`),
    /// pen-only digitizers (`0x0D / 0x02`), keyboards, mice, Touch Bars, and missing descriptors.
    nonisolated static func matchesTouchscreenHIDDescriptor(
        primaryUsagePage: Int?,
        primaryUsage: Int?,
        usagePairs: [(page: Int, usage: Int)]
    ) -> Bool {
        if primaryUsagePage == digitizerUsagePage && primaryUsage == touchScreenUsage {
            return true
        }
        return usagePairs.contains { pair in
            pair.page == digitizerUsagePage && pair.usage == touchScreenUsage
        }
    }

    /// Detects whether the current Mac has a built-in or connected HID touchscreen display.
    ///
    /// Dedicated hardware adapter point: if a future macOS release exposes a first-party
    /// `NSScreen` / AppKit touchscreen capability API, it can be queried directly here.
    nonisolated static func detectHardwareTouchscreenSupport() -> Bool {
        #if DEBUG
        if let simulated = debugSimulatedTouchscreenOverride() {
            return simulated
        }
        #endif

        guard let matching = IOServiceMatching("IOHIDDevice") else {
            return false
        }

        var iterator: io_iterator_t = 0
        let status = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard status == KERN_SUCCESS else {
            return false
        }
        defer {
            IOObjectRelease(iterator)
        }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
            }

            let primaryUsagePage = intProperty("PrimaryUsagePage", from: service)
            let primaryUsage = intProperty("PrimaryUsage", from: service)
            let usagePairs = usagePairsProperty(from: service)

            if matchesTouchscreenHIDDescriptor(
                primaryUsagePage: primaryUsagePage,
                primaryUsage: primaryUsage,
                usagePairs: usagePairs
            ) {
                return true
            }

            service = IOIteratorNext(iterator)
        }

        return false
    }

    nonisolated private static func intProperty(_ key: String, from service: io_object_t) -> Int? {
        guard let unmanaged = IORegistryEntryCreateCFProperty(
            service,
            key as CFString,
            kCFAllocatorDefault,
            0
        ) else {
            return nil
        }
        let value = unmanaged.takeRetainedValue()
        return (value as? NSNumber)?.intValue
    }

    nonisolated private static func usagePairsProperty(from service: io_object_t) -> [(page: Int, usage: Int)] {
        guard let unmanaged = IORegistryEntryCreateCFProperty(
            service,
            "DeviceUsagePairs" as CFString,
            kCFAllocatorDefault,
            0
        ) else {
            return []
        }
        let value = unmanaged.takeRetainedValue()
        guard let rawPairs = value as? [[String: Any]] else {
            return []
        }
        return rawPairs.compactMap { pair in
            guard let page = (pair["DeviceUsagePage"] as? NSNumber)?.intValue,
                  let usage = (pair["DeviceUsage"] as? NSNumber)?.intValue else {
                return nil
            }
            return (page: page, usage: usage)
        }
    }

    #if DEBUG
    nonisolated private static func debugSimulatedTouchscreenOverride() -> Bool? {
        let key = "PocketKitSimulateTouchscreen"
        let arguments = ProcessInfo.processInfo.arguments
        if let flagIndex = arguments.firstIndex(of: "-\(key)"),
           flagIndex + 1 < arguments.count {
            let value = arguments[flagIndex + 1]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if ["yes", "true", "1"].contains(value) {
                return true
            }
            if ["no", "false", "0"].contains(value) {
                return false
            }
        }
        if UserDefaults.standard.bool(forKey: key) {
            return true
        }
        return nil
    }
    #endif
}

/// Main-actor observable monitor that tracks touchscreen display hardware capability
/// and refreshes automatically when display configurations change (no background polling).
@MainActor
final class TouchscreenCapabilityMonitor: ObservableObject {
    @Published private(set) var isTouchscreenSupported: Bool

    private let detector: @Sendable () -> Bool
    nonisolated(unsafe) private var screenParametersObserver: NSObjectProtocol?

    init(
        detector: @escaping @Sendable () -> Bool = {
            TouchscreenCapabilityDetector.detectHardwareTouchscreenSupport()
        }
    ) {
        self.detector = detector
        self.isTouchscreenSupported = detector()

        self.screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    deinit {
        if let observer = screenParametersObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Re-evaluates touchscreen display capability via the configured detector.
    func refresh() {
        let updated = detector()
        if isTouchscreenSupported != updated {
            isTouchscreenSupported = updated
        }
    }
}

// MARK: - SwiftUI Environment Integration

private struct TouchComfortEnabledEnvironmentKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct TouchscreenHardwareSupportedEnvironmentKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    /// Whether Opt-In Touch Comfort Mode is effectively active in the current view hierarchy.
    var touchComfortEnabled: Bool {
        get { self[TouchComfortEnabledEnvironmentKey.self] }
        set { self[TouchComfortEnabledEnvironmentKey.self] = newValue }
    }

    /// Whether the current Mac has built-in or connected touchscreen display hardware.
    var isTouchscreenHardwareSupported: Bool {
        get { self[TouchscreenHardwareSupportedEnvironmentKey.self] }
        set { self[TouchscreenHardwareSupportedEnvironmentKey.self] = newValue }
    }

    /// Resolved `TouchErgonomics.Metrics` derived from `touchComfortEnabled`.
    var touchMetrics: TouchErgonomics.Metrics {
        TouchErgonomics.metrics(touchComfort: touchComfortEnabled)
    }
}

// MARK: - Reusable Touch-Ready View Modifiers

private struct TouchHitTargetModifier: ViewModifier {
    @Environment(\.touchMetrics) private var touchMetrics

    let minWidth: CGFloat?
    let minHeight: CGFloat?

    func body(content: Content) -> some View {
        let resolvedWidth = max(minWidth ?? touchMetrics.minHitTarget, touchMetrics.minHitTarget)
        let resolvedHeight = max(minHeight ?? touchMetrics.minHitTarget, touchMetrics.minHitTarget)

        content
            .frame(minWidth: resolvedWidth, minHeight: resolvedHeight)
            .contentShape(Rectangle())
    }
}

private struct TouchToolbarButtonModifier: ViewModifier {
    @Environment(\.touchMetrics) private var touchMetrics

    func body(content: Content) -> some View {
        content
            .frame(
                minWidth: touchMetrics.toolbarHitTarget,
                minHeight: touchMetrics.toolbarHitTarget
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct TouchSidebarRowModifier: ViewModifier {
    @Environment(\.touchMetrics) private var touchMetrics

    func body(content: Content) -> some View {
        content
            .frame(
                maxWidth: .infinity,
                minHeight: touchMetrics.sidebarRowMinHeight,
                alignment: .leading
            )
            .contentShape(Rectangle())
    }
}

private struct TouchHoverRevealedModifier: ViewModifier {
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    let isHovered: Bool
    let isSelected: Bool

    func body(content: Content) -> some View {
        let resolvedOpacity = TouchErgonomics.actionOpacity(
            isHovered: isHovered,
            isSelected: isSelected,
            touchComfort: touchComfortEnabled
        )

        content
            .opacity(resolvedOpacity)
            .animation(.easeInOut(duration: 0.15), value: resolvedOpacity)
    }
}

extension View {
    /// Guarantees at least `touchMetrics.minHitTarget` tappable area with a full-bounds
    /// rectangular hit shape without distorting calm desktop visuals.
    func touchHitTarget(minWidth: CGFloat? = nil, minHeight: CGFloat? = nil) -> some View {
        modifier(TouchHitTargetModifier(minWidth: minWidth, minHeight: minHeight))
    }

    /// Ensures toolbar icon/action buttons have comfortable fingertip hit targets
    /// (`36pt` standard / `44pt` comfort) and a full-bounds rounded hit shape.
    func touchToolbarButton() -> some View {
        modifier(TouchToolbarButtonModifier())
    }

    /// Applies full-width tappable bounds and `touchMetrics.sidebarRowMinHeight`
    /// (`30pt` standard / `40pt` comfort) to sidebar navigation rows.
    func touchSidebarRow() -> some View {
        modifier(TouchSidebarRowModifier())
    }

    /// Keeps secondary actions calmly visible at resting opacity (`0.58` standard /
    /// `0.80` comfort) when unhovered and brightens smoothly to `1.0` on hover or selection.
    func touchHoverRevealed(isHovered: Bool, isSelected: Bool = false) -> some View {
        modifier(TouchHoverRevealedModifier(isHovered: isHovered, isSelected: isSelected))
    }
}
