//
//  TouchErgonomicsTests.swift
//  PocketKitTests
//

import Foundation
import SwiftUI
import Testing
@testable import PocketKitCore

private final class LockedBool: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Bool

    init(_ initialValue: Bool) {
        self.storage = initialValue
    }

    var value: Bool {
        get { lock.withLock { storage } }
        set { lock.withLock { storage = newValue } }
    }
}

@Suite("Touch Ergonomics Foundation")
struct TouchErgonomicsTests {

    @Test("Default environment preferences are false and storage key matches contract")
    func defaultEnvironmentAndStorageKey() {
        var environment = EnvironmentValues()

        #expect(environment.touchComfortEnabled == false)
        #expect(environment.isTouchscreenHardwareSupported == false)
        #expect(environment.touchMetrics == TouchErgonomics.metrics(touchComfort: false))
        #expect(TouchErgonomics.storageKey == "pocketkit.ui.touchComfortEnabled")

        environment.touchComfortEnabled = true
        environment.isTouchscreenHardwareSupported = true
        #expect(environment.touchComfortEnabled == true)
        #expect(environment.isTouchscreenHardwareSupported == true)
        #expect(environment.touchMetrics == TouchErgonomics.metrics(touchComfort: true))
    }

    @Test("Standard and comfort metrics satisfy hit-target, grab-handle, and monotonic scaling invariants")
    func standardVsComfortMetricsInvariants() {
        let standard = TouchErgonomics.metrics(touchComfort: false)
        let comfort = TouchErgonomics.metrics(touchComfort: true)

        #expect(standard.minHitTarget >= 36)
        #expect(comfort.minHitTarget >= 44)
        #expect(standard.toolbarHitTarget >= 36)
        #expect(comfort.toolbarHitTarget >= 44)

        #expect(standard.splitGrabWidth >= 18)
        #expect(comfort.splitGrabWidth >= 24)

        #expect(comfort.minHitTarget > standard.minHitTarget)
        #expect(comfort.toolbarHitTarget > standard.toolbarHitTarget)
        #expect(comfort.sidebarRowMinHeight > standard.sidebarRowMinHeight)
        #expect(comfort.listRowMinHeight > standard.listRowMinHeight)
        #expect(comfort.controlSpacing > standard.controlSpacing)
        #expect(comfort.sectionSpacing > standard.sectionSpacing)
        #expect(comfort.cardPadding > standard.cardPadding)
        #expect(comfort.splitGrabWidth > standard.splitGrabWidth)
        #expect(comfort.chipMinSize > standard.chipMinSize)
        #expect(comfort.hoverActionRestingOpacity > standard.hoverActionRestingOpacity)
    }

    @Test("Hover-free action opacity never hides actions at rest and brightens to 1.0 on hover or selection")
    func hoverFreeOpacityContract() {
        let standardResting = TouchErgonomics.actionOpacity(
            isHovered: false,
            isSelected: false,
            touchComfort: false
        )
        let comfortResting = TouchErgonomics.actionOpacity(
            isHovered: false,
            isSelected: false,
            touchComfort: true
        )

        #expect(standardResting > 0.4)
        #expect(standardResting < 1.0)
        #expect(comfortResting > standardResting)
        #expect(comfortResting < 1.0)

        #expect(TouchErgonomics.actionOpacity(isHovered: true, isSelected: false, touchComfort: false) == 1.0)
        #expect(TouchErgonomics.actionOpacity(isHovered: true, isSelected: false, touchComfort: true) == 1.0)
        #expect(TouchErgonomics.actionOpacity(isHovered: false, isSelected: true, touchComfort: false) == 1.0)
        #expect(TouchErgonomics.actionOpacity(isHovered: false, isSelected: true, touchComfort: true) == 1.0)
        #expect(TouchErgonomics.actionOpacity(isHovered: true, isSelected: true, touchComfort: false) == 1.0)
        #expect(TouchErgonomics.actionOpacity(isHovered: true, isSelected: true, touchComfort: true) == 1.0)
    }

    @Test("Effective Touch Comfort resolution enforces hardware gate truth table")
    func effectiveTouchComfortResolutionTruthTable() {
        // Stale or migrated userPreference = true MUST NOT bypass missing touchscreen hardware.
        #expect(
            TouchErgonomics.resolveEffectiveTouchComfort(
                userPreference: true,
                isTouchscreenSupported: false
            ) == false
        )
        #expect(
            TouchErgonomics.resolveEffectiveTouchComfort(
                userPreference: false,
                isTouchscreenSupported: false
            ) == false
        )
        #expect(
            TouchErgonomics.resolveEffectiveTouchComfort(
                userPreference: false,
                isTouchscreenSupported: true
            ) == false
        )
        #expect(
            TouchErgonomics.resolveEffectiveTouchComfort(
                userPreference: true,
                isTouchscreenSupported: true
            ) == true
        )
    }

    @Test("HID descriptor classifier matches direct touchscreens and excludes trackpads, pens, mice, and keyboards")
    func hidDescriptorClassification() {
        // Primary Digitizer Touch Screen (0x0D / 0x04)
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: 0x0D,
                primaryUsage: 0x04,
                usagePairs: []
            ) == true
        )

        // Multi-collection DeviceUsagePairs containing (0x0D, 0x04) alongside non-touch usages
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: 0x01,
                primaryUsage: 0x02,
                usagePairs: [
                    (page: 0x01, usage: 0x02),
                    (page: 0x0D, usage: 0x05),
                    (page: 0x0D, usage: 0x04)
                ]
            ) == true
        )

        // Trackpad / Touch Pad (0x0D / 0x05) MUST return false
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: 0x0D,
                primaryUsage: 0x05,
                usagePairs: [(page: 0x0D, usage: 0x05)]
            ) == false
        )

        // Pen-only digitizer (0x0D / 0x02) MUST return false
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: 0x0D,
                primaryUsage: 0x02,
                usagePairs: [(page: 0x0D, usage: 0x02)]
            ) == false
        )

        // Keyboard (0x01 / 0x06) MUST return false
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: 0x01,
                primaryUsage: 0x06,
                usagePairs: [(page: 0x01, usage: 0x06)]
            ) == false
        )

        // Mouse (0x01 / 0x02) MUST return false
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: 0x01,
                primaryUsage: 0x02,
                usagePairs: [(page: 0x01, usage: 0x02)]
            ) == false
        )

        // Empty / nil descriptors MUST return false
        #expect(
            TouchscreenCapabilityDetector.matchesTouchscreenHIDDescriptor(
                primaryUsagePage: nil,
                primaryUsage: nil,
                usagePairs: []
            ) == false
        )
    }

    @Test("TouchscreenCapabilityMonitor supports injectable detectors and live refresh")
    @MainActor
    func monitorInjectabilityAndRefresh() {
        let unsupportedMonitor = TouchscreenCapabilityMonitor(detector: { false })
        #expect(unsupportedMonitor.isTouchscreenSupported == false)

        let supportedMonitor = TouchscreenCapabilityMonitor(detector: { true })
        #expect(supportedMonitor.isTouchscreenSupported == true)

        let simulatedHardware = LockedBool(false)
        let dynamicMonitor = TouchscreenCapabilityMonitor(detector: { simulatedHardware.value })
        #expect(dynamicMonitor.isTouchscreenSupported == false)

        simulatedHardware.value = true
        dynamicMonitor.refresh()
        #expect(dynamicMonitor.isTouchscreenSupported == true)

        simulatedHardware.value = false
        dynamicMonitor.refresh()
        #expect(dynamicMonitor.isTouchscreenSupported == false)
    }

    @Test("Live read-only IORegistry hardware touchscreen probe runs safely without crashing")
    func liveHardwareProbeSmokeCheck() {
        let firstRead = TouchscreenCapabilityDetector.detectHardwareTouchscreenSupport()
        let secondRead = TouchscreenCapabilityDetector.detectHardwareTouchscreenSupport()
        #expect(firstRead == secondRead)
    }
}

@Suite("Developer Tools Touch Ergonomics")
struct DevToolsTouchErgonomicsTests {

    @Test("DevSplitDividerLayout resets to 50/50 and clamps against pane minimums")
    func splitDividerResetAndClamping() {
        #expect(DevSplitDividerLayout.defaultRatio == 0.5)
        #expect(DevSplitDividerLayout.resetRatio() == 0.5)

        // Interior proposal passes through unchanged
        let interior = DevSplitDividerLayout.clampedRatio(
            proposed: 0.42,
            availableSize: 1000,
            leadingMin: 260,
            trailingMin: 280
        )
        #expect(abs(interior - 0.42) < 0.0001)

        // Extreme low / high proposals clamp to leadingMin / trailingMin bounds
        let clampedLow = DevSplitDividerLayout.clampedRatio(
            proposed: 0.05,
            availableSize: 1000,
            leadingMin: 260,
            trailingMin: 280
        )
        #expect(abs(clampedLow - 0.26) < 0.0001)

        let clampedHigh = DevSplitDividerLayout.clampedRatio(
            proposed: 0.95,
            availableSize: 1000,
            leadingMin: 260,
            trailingMin: 280
        )
        #expect(abs(clampedHigh - 0.72) < 0.0001)

        // Narrow container falls back proportionally without exceeding [0.1, 0.9]
        let narrowRatio = DevSplitDividerLayout.clampedRatio(
            proposed: 0.15,
            availableSize: 400,
            leadingMin: 300,
            trailingMin: 200
        )
        #expect(abs(narrowRatio - 0.6) < 0.0001)

        // Degenerate / non-finite inputs fall back safely to 0.5
        #expect(
            DevSplitDividerLayout.clampedRatio(
                proposed: 0.3,
                availableSize: 0,
                leadingMin: 260,
                trailingMin: 260
            ) == 0.5
        )
        #expect(
            DevSplitDividerLayout.clampedRatio(
                proposed: .nan,
                availableSize: 1000,
                leadingMin: 260,
                trailingMin: 260
            ) == 0.5
        )
        #expect(
            DevSplitDividerLayout.clampedRatio(
                proposed: 0.5,
                availableSize: .infinity,
                leadingMin: 260,
                trailingMin: 260
            ) == 0.5
        )
    }

    @Test("DevSplitDividerLayout computes non-negative pane sizes across standard and narrow containers")
    func splitDividerPaneSizes() {
        let even = DevSplitDividerLayout.paneSizes(
            ratio: DevSplitDividerLayout.resetRatio(),
            totalSize: 1012,
            dividerVisualSpace: 12,
            leadingMin: 260,
            trailingMin: 260
        )
        #expect(even.leading == 500)
        #expect(even.trailing == 500)

        let clamped = DevSplitDividerLayout.paneSizes(
            ratio: 0.95,
            totalSize: 1012,
            dividerVisualSpace: 12,
            leadingMin: 260,
            trailingMin: 280
        )
        #expect(clamped.leading == 720)
        #expect(clamped.trailing == 280)
        #expect(clamped.leading + clamped.trailing == 1000)

        // Narrow container where totalSize < leadingMin + trailingMin + dividerVisualSpace
        let narrow = DevSplitDividerLayout.paneSizes(
            ratio: 0.2,
            totalSize: 212,
            dividerVisualSpace: 12,
            leadingMin: 300,
            trailingMin: 300
        )
        #expect(narrow.leading >= 0)
        #expect(narrow.trailing >= 0)
        #expect(narrow.leading + narrow.trailing == 200)

        // Zero and negative containers never produce negative pane dimensions
        let zero = DevSplitDividerLayout.paneSizes(
            ratio: 0.5,
            totalSize: 0,
            dividerVisualSpace: 12,
            leadingMin: 260,
            trailingMin: 260
        )
        #expect(zero.leading == 0)
        #expect(zero.trailing == 0)

        let negative = DevSplitDividerLayout.paneSizes(
            ratio: 0.5,
            totalSize: -50,
            dividerVisualSpace: 12,
            leadingMin: 260,
            trailingMin: 260
        )
        #expect(negative.leading == 0)
        #expect(negative.trailing == 0)
    }

    @Test("DevHistoryMarqueeIntent protects vertical scrolling and disables marquee in Touch Comfort Mode")
    func historyMarqueeIntentClassification() {
        #expect(DevHistoryMarqueeIntent.minimumDistance == 12)
        #expect(DevHistoryMarqueeIntent.horizontalRatioThreshold == 0.55)

        // Sub-threshold movement remains pending in desktop mode
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 6, dy: 4, touchComfortEnabled: false) == .pending
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 0, dy: 11.9, touchComfortEnabled: false) == .pending
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: .nan, dy: 20, touchComfortEnabled: false) == .pending
        )

        // Predominantly vertical drags latch to scroll rather than starting marquee selection
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 4, dy: 24, touchComfortEnabled: false) == .latchVerticalScroll
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 0, dy: -30, touchComfortEnabled: false) == .latchVerticalScroll
        )

        // Horizontal and clear diagonal drags activate desktop marquee selection
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 16, dy: 10, touchComfortEnabled: false) == .activateMarquee
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: -20, dy: 0, touchComfortEnabled: false) == .activateMarquee
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 12, dy: 20, touchComfortEnabled: false) == .activateMarquee
        )

        // Touch Comfort Mode ALWAYS latches to vertical scroll regardless of drag direction or distance
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 0, dy: 0, touchComfortEnabled: true) == .latchVerticalScroll
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 24, dy: 0, touchComfortEnabled: true) == .latchVerticalScroll
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 16, dy: 10, touchComfortEnabled: true) == .latchVerticalScroll
        )
        #expect(
            DevHistoryMarqueeIntent.classify(dx: 4, dy: 24, touchComfortEnabled: true) == .latchVerticalScroll
        )
    }
}
