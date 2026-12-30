//
//  SharedShellBatch2AuditHardeningTests.swift
//  UnitPinTests
//

import AppKit
import Foundation
import Testing
@testable import UnitPin

@MainActor
private final class MainCapableAboutTestWindow: NSWindow {
    override var canBecomeMain: Bool { true }
    override var isVisible: Bool { true }
}

@Suite("Shared Shell Batch 2 Audit Hardening Tests")
struct SharedShellBatch2AuditHardeningTests {

    // MARK: - 1. AppVersionInfo

    private nonisolated static func evaluateAppVersionInfoOffMainActor() -> (
        valid: AppVersionInfo,
        trimmed: AppVersionInfo,
        nilFallback: AppVersionInfo,
        emptyFallback: AppVersionInfo,
        whitespaceFallback: AppVersionInfo,
        partialFallback: AppVersionInfo,
        mainBundle: AppVersionInfo
    ) {
        (
            valid: AppVersionInfo(version: "2.4.1", build: "42"),
            trimmed: AppVersionInfo(version: "  2.4.1 \n", build: "\t 42  "),
            nilFallback: AppVersionInfo(version: nil, build: nil),
            emptyFallback: AppVersionInfo(version: "", build: ""),
            whitespaceFallback: AppVersionInfo(version: "   \n\t ", build: " \r\n "),
            partialFallback: AppVersionInfo(version: "3.0.0", build: "   "),
            mainBundle: AppVersionInfo(bundle: .main)
        )
    }

    @Test("AppVersionInfo formats trimmed versions, falls back on nil/blank values, and is nonisolated Sendable")
    func appVersionInfoFormattingAndFallbacks() {
        let snapshot = Self.evaluateAppVersionInfoOffMainActor()

        #expect(snapshot.valid.version == "2.4.1")
        #expect(snapshot.valid.build == "42")
        #expect(snapshot.valid.displayString == "Version 2.4.1 (42)")

        #expect(snapshot.trimmed == snapshot.valid)
        #expect(snapshot.trimmed.displayString == "Version 2.4.1 (42)")

        #expect(snapshot.nilFallback.version == "1.0.1")
        #expect(snapshot.nilFallback.build == "1")
        #expect(snapshot.nilFallback.displayString == "Version 1.0.1 (1)")

        #expect(snapshot.emptyFallback == snapshot.nilFallback)
        #expect(snapshot.whitespaceFallback == snapshot.nilFallback)
        #expect(snapshot.emptyFallback.displayString != "Version  ()")
        #expect(snapshot.whitespaceFallback.displayString != "Version  ()")

        #expect(snapshot.partialFallback.version == "3.0.0")
        #expect(snapshot.partialFallback.build == "1")
        #expect(snapshot.partialFallback.displayString == "Version 3.0.0 (1)")

        #expect(!snapshot.mainBundle.version.isEmpty)
        #expect(!snapshot.mainBundle.build.isEmpty)
        #expect(snapshot.mainBundle.displayString == "Version \(snapshot.mainBundle.version) (\(snapshot.mainBundle.build))")
    }

    // MARK: - 2. MenuBarQuickAccessView.sanitizeQuickConvertInput

    private nonisolated static func sanitizeConvertInputsOffMainActor() -> (
        maxLimit: Int,
        lineBreaks: String,
        controls: String,
        clamped: String,
        preservesNormal: String,
        idempotent: Bool
    ) {
        let lineBreakInput = "180\r\ncm\nto\rft\u{2028}+\u{2029}2"
        let controlInput = "\u{0000}12\u{0007}\t34\u{001B}\u{001F}5\u{007F}6"
        let oversizedInput = String(repeating: "9", count: MenuBarQuickAccessView.maxQuickConvertInputLength + 250)
        let normalInput = "5′ 10″ to cm "

        let sanitizedLineBreaks = MenuBarQuickAccessView.sanitizeQuickConvertInput(lineBreakInput)
        let sanitizedControls = MenuBarQuickAccessView.sanitizeQuickConvertInput(controlInput)
        let sanitizedOversized = MenuBarQuickAccessView.sanitizeQuickConvertInput(oversizedInput)
        let sanitizedNormal = MenuBarQuickAccessView.sanitizeQuickConvertInput(normalInput)
        let doubleSanitized = MenuBarQuickAccessView.sanitizeQuickConvertInput(sanitizedLineBreaks)

        return (
            maxLimit: MenuBarQuickAccessView.maxQuickConvertInputLength,
            lineBreaks: sanitizedLineBreaks,
            controls: sanitizedControls,
            clamped: sanitizedOversized,
            preservesNormal: sanitizedNormal,
            idempotent: doubleSanitized == sanitizedLineBreaks
        )
    }

    @Test("sanitizeQuickConvertInput collapses all line breaks, strips C0/DEL controls, and clamps to 512 chars")
    func quickConvertInputSanitizationAndClamping() {
        let result = Self.sanitizeConvertInputsOffMainActor()

        #expect(result.maxLimit == 512)
        #expect(result.maxLimit == UnitQueryParser.maxQueryLength)
        #expect(result.lineBreaks == "180 cm to ft + 2")
        #expect(result.controls == "123456")
        #expect(result.clamped.count == 512)
        #expect(result.preservesNormal == "5′ 10″ to cm ")
        #expect(result.idempotent == true)
    }

    // MARK: - 3. AboutUnitPinView Layout & Copy Contract

    @Test("AboutUnitPinView uses compact 280x200 framing and streamlined Lornwell Software copy")
    func aboutWindowLayoutAndCopyContract() {
        #expect(AboutUnitPinView.windowID == "about-unitpin")
        #expect(AboutUnitPinView.windowSize == CGSize(width: 280, height: 200))
        #expect(AboutUnitPinView.appName == "UnitPin")
        #expect(AboutUnitPinView.subtitle == "Fast Offline Unit Converter")
        #expect(AboutUnitPinView.copyright == "© 2026 Lornwell Software")
        #expect(!AboutUnitPinView.subtitle.localizedCaseInsensitiveContains("Zero-Network"))
    }

    // MARK: - 4. MainWindowRegistry vs AboutUnitPinView.windowID

    @Test("MainWindowRegistry.frontmostMainWindow ignores an unregistered About window even when canBecomeMain is true")
    @MainActor
    func mainWindowRegistryIgnoresUnregisteredAboutWindow() {
        _ = NSApplication.shared

        let aboutWindow: NSWindow = MainCapableAboutTestWindow(
            contentRect: NSRect(origin: .zero, size: AboutUnitPinView.windowSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        aboutWindow.isReleasedWhenClosed = false
        aboutWindow.identifier = NSUserInterfaceItemIdentifier(AboutUnitPinView.windowID)

        defer {
            MainWindowRegistry.unregister(aboutWindow)
        }

        #expect(AboutUnitPinView.windowID == "about-unitpin")
        #expect(aboutWindow.identifier == NSUserInterfaceItemIdentifier(AboutUnitPinView.windowID))
        #expect(!(aboutWindow is NSPanel))
        #expect(aboutWindow.canBecomeMain == true)
        #expect(aboutWindow.isVisible == true)
        #expect(!MainWindowRegistry.contains(aboutWindow))
        #expect(MainWindowRegistry.frontmostMainWindow() !== aboutWindow)
        #expect(MainWindowRegistry.resolveOwningMainWindow(for: aboutWindow) !== aboutWindow)
        #expect(MainWindowRegistry.frontmostMainWindow() == nil)
    }
}
