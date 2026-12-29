import AppKit
import Foundation
import Testing
@testable import PocketKitCore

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

    // MARK: - 3. MenuBarQuickAccessView.clampQuickQRInput

    private nonisolated static func clampQRInputsOffMainActor() -> (
        maxChars: Int,
        overCapacityPreserved: String,
        exactLimitPreserved: String,
        hugeClamped: String,
        emojiClamped: String
    ) {
        let overCapacity = String(repeating: "Q", count: 3_000)
        let exactLimit = String(repeating: "X", count: MenuBarQuickAccessView.maxQuickQRInputCharacters)
        let huge = String(repeating: "A", count: 50_000)
        let emojiHuge = String(repeating: "🚀", count: MenuBarQuickAccessView.maxQuickQRInputCharacters + 128)

        return (
            maxChars: MenuBarQuickAccessView.maxQuickQRInputCharacters,
            overCapacityPreserved: MenuBarQuickAccessView.clampQuickQRInput(overCapacity),
            exactLimitPreserved: MenuBarQuickAccessView.clampQuickQRInput(exactLimit),
            hugeClamped: MenuBarQuickAccessView.clampQuickQRInput(huge),
            emojiClamped: MenuBarQuickAccessView.clampQuickQRInput(emojiHuge)
        )
    }

    @Test("clampQuickQRInput preserves over-capacity inputs up to 4096 chars and clamps huge pastes safely")
    func quickQRInputClamping() {
        let result = Self.clampQRInputsOffMainActor()

        #expect(result.maxChars == 4_096)
        #expect(result.overCapacityPreserved.count == 3_000)
        #expect(result.overCapacityPreserved.utf8.count > QRCodeService.byteCapacity(for: .medium, hasLogo: false))
        #expect(result.exactLimitPreserved.count == 4_096)
        #expect(result.hugeClamped.count == 4_096)
        #expect(result.emojiClamped.count == 4_096)
    }

    // MARK: - 4. MenuBarQuickAccessView.exceedsQuickDevLimit

    private nonisolated static func evaluateQuickDevLimitsOffMainActor() -> (
        maxBytes: Int,
        emptyExceeds: Bool,
        exactASCIIExceeds: Bool,
        overASCIIExceeds: Bool,
        exactMultibyteExceeds: Bool,
        overMultibyteExceeds: Bool
    ) {
        let exactASCII = String(repeating: "a", count: 100_000)
        let overASCII = String(repeating: "a", count: 100_001)
        // "🚀" is 4 UTF-8 bytes: 25,000 * 4 == 100,000 bytes; 25,001 * 4 == 100,004 bytes.
        let exactMultibyte = String(repeating: "🚀", count: 25_000)
        let overMultibyte = String(repeating: "🚀", count: 25_001)

        return (
            maxBytes: MenuBarQuickAccessView.maxQuickDevInputBytes,
            emptyExceeds: MenuBarQuickAccessView.exceedsQuickDevLimit(""),
            exactASCIIExceeds: MenuBarQuickAccessView.exceedsQuickDevLimit(exactASCII),
            overASCIIExceeds: MenuBarQuickAccessView.exceedsQuickDevLimit(overASCII),
            exactMultibyteExceeds: MenuBarQuickAccessView.exceedsQuickDevLimit(exactMultibyte),
            overMultibyteExceeds: MenuBarQuickAccessView.exceedsQuickDevLimit(overMultibyte)
        )
    }

    @Test("exceedsQuickDevLimit enforces the 100,000 UTF-8 byte ceiling including multibyte characters")
    func quickDevInputByteCeiling() {
        let result = Self.evaluateQuickDevLimitsOffMainActor()

        #expect(result.maxBytes == 100_000)
        #expect(result.emptyExceeds == false)
        #expect(result.exactASCIIExceeds == false)
        #expect(result.overASCIIExceeds == true)
        #expect(result.exactMultibyteExceeds == false)
        #expect(result.overMultibyteExceeds == true)
    }

    // MARK: - 5. QuickAccessTab & QuickDevMode

    private nonisolated static func readQuickAccessEnumsOffMainActor() -> (
        tabIDs: [String],
        tabIcons: [String],
        tabSections: [ToolSection],
        uniqueTabs: Set<QuickAccessTab>,
        devModeIDs: [String],
        uniqueDevModes: Set<QuickDevMode>
    ) {
        let tabs = QuickAccessTab.allCases
        let modes = QuickDevMode.allCases
        return (
            tabIDs: tabs.map(\.id),
            tabIcons: tabs.map(\.icon),
            tabSections: tabs.map(\.toolSection),
            uniqueTabs: Set(tabs),
            devModeIDs: modes.map(\.id),
            uniqueDevModes: Set(modes)
        )
    }

    @Test("QuickAccessTab and QuickDevMode expose nonisolated Hashable Sendable metadata and tool mappings")
    func quickAccessTabAndDevModeMetadata() {
        let snapshot = Self.readQuickAccessEnumsOffMainActor()

        #expect(snapshot.tabIDs == ["Convert", "QR Code", "Dev Tools"])
        #expect(snapshot.tabIcons == ["arrow.left.arrow.right", "qrcode", "chevron.left.forwardslash.chevron.right"])
        #expect(snapshot.tabSections == [.unitConverter, .qrCode, .textTools])
        #expect(snapshot.uniqueTabs.count == 3)

        #expect(snapshot.devModeIDs == ["JSON", "Base64", "URL"])
        #expect(snapshot.uniqueDevModes.count == 3)
    }

    // MARK: - 6. MainWindowRegistry vs AboutPocketKitView.windowID

    @Test("MainWindowRegistry.frontmostMainWindow ignores an unregistered About window even when canBecomeMain is true")
    @MainActor
    func mainWindowRegistryIgnoresUnregisteredAboutWindow() {
        _ = NSApplication.shared

        let aboutWindow: NSWindow = MainCapableAboutTestWindow(
            contentRect: NSRect(origin: .zero, size: AboutPocketKitView.windowSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        aboutWindow.isReleasedWhenClosed = false
        aboutWindow.identifier = NSUserInterfaceItemIdentifier(AboutPocketKitView.windowID)

        defer {
            MainWindowRegistry.unregister(aboutWindow)
        }

        #expect(AboutPocketKitView.windowID == "about-pocketkit")
        #expect(aboutWindow.identifier == NSUserInterfaceItemIdentifier(AboutPocketKitView.windowID))
        #expect(!(aboutWindow is NSPanel))
        #expect(aboutWindow.canBecomeMain == true)
        #expect(aboutWindow.isVisible == true)
        #expect(!MainWindowRegistry.contains(aboutWindow))
        #expect(MainWindowRegistry.frontmostMainWindow() !== aboutWindow)
        #expect(MainWindowRegistry.resolveOwningMainWindow(for: aboutWindow) !== aboutWindow)
        #expect(MainWindowRegistry.frontmostMainWindow() == nil)
    }
}
