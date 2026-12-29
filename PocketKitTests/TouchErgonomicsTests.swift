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
