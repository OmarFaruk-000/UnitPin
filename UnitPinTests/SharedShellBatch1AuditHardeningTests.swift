//
//  SharedShellBatch1AuditHardeningTests.swift
//  UnitPinTests
//

import AppKit
import Foundation
import Testing
@testable import UnitPin

@Suite("Shared Shell Batch 1 Audit Hardening Tests")
struct SharedShellBatch1AuditHardeningTests {

    // MARK: - 1. UnitPinNavigation

    private nonisolated static func readNavigationMetadataOffMainActor() -> (
        windowID: String,
        minSize: CGSize
    ) {
        (
            windowID: UnitPinNavigation.mainWindowID,
            minSize: UnitPinNavigation.mainWindowMinSize
        )
    }

    @Test("UnitPinNavigation exposes nonisolated canonical window constants")
    func navigationConstants() {
        let snapshot = Self.readNavigationMetadataOffMainActor()

        #expect(snapshot.windowID == "main")
        #expect(snapshot.minSize == CGSize(width: 1040, height: 730))
    }

    // MARK: - 2. MainWindowRegistry

    @Test("MainWindowRegistry tracks registered main windows, ignores unregistered windows, and resolves child windows to their parent")
    @MainActor
    func mainWindowRegistryRegistrationAndParentResolution() {
        _ = NSApplication.shared

        let mainWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        let aboutWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 240),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let childWindow = NSWindow(
            contentRect: NSRect(x: 40, y: 40, width: 240, height: 180),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        defer {
            mainWindow.removeChildWindow(childWindow)
            MainWindowRegistry.unregister(mainWindow)
            MainWindowRegistry.unregister(aboutWindow)
            MainWindowRegistry.unregister(childWindow)
        }

        #expect(!MainWindowRegistry.contains(mainWindow))
        #expect(!MainWindowRegistry.contains(aboutWindow))

        MainWindowRegistry.register(mainWindow)
        #expect(MainWindowRegistry.contains(mainWindow))
        #expect(!MainWindowRegistry.contains(aboutWindow))

        // Direct resolution returns the registered main window
        #expect(MainWindowRegistry.resolveOwningMainWindow(for: mainWindow) === mainWindow)

        // Child window (e.g. popover/floating panel attached to mainWindow) resolves back to mainWindow
        mainWindow.addChildWindow(childWindow, ordered: .above)
        #expect(childWindow.parent === mainWindow)
        #expect(MainWindowRegistry.resolveOwningMainWindow(for: childWindow) === mainWindow)

        // Unregistered window (such as About UnitPin) must never be returned as a main workspace window
        let resolvedFromAbout = MainWindowRegistry.resolveOwningMainWindow(for: aboutWindow)
        #expect(resolvedFromAbout !== aboutWindow)

        // Unregistering removes mainWindow cleanly
        MainWindowRegistry.unregister(mainWindow)
        #expect(!MainWindowRegistry.contains(mainWindow))
        #expect(MainWindowRegistry.resolveOwningMainWindow(for: childWindow) !== mainWindow)
    }

    // MARK: - 3. ClickOutsideFocusDismissalManager & Controller

    @Test("ClickOutsideFocusDismissalManager ignores system panels and allows normal workspace windows")
    @MainActor
    func focusDismissalIgnoresSystemPanels() {
        _ = NSApplication.shared

        let normalWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let savePanel = NSSavePanel()
        let openPanel = NSOpenPanel()
        let colorPanel = NSColorPanel.shared
        let fontPanel = NSFontPanel.shared

        #expect(ClickOutsideFocusDismissalManager.shouldIgnoreWindow(normalWindow) == false)
        #expect(ClickOutsideFocusDismissalManager.shouldIgnoreWindow(savePanel) == true)
        #expect(ClickOutsideFocusDismissalManager.shouldIgnoreWindow(openPanel) == true)
        #expect(ClickOutsideFocusDismissalManager.shouldIgnoreWindow(colorPanel) == true)
        #expect(ClickOutsideFocusDismissalManager.shouldIgnoreWindow(fontPanel) == true)
    }

    @Test("ClickOutsideFocusDismissalController synchronously releases monitor in deinit on the main thread")
    @MainActor
    func focusDismissalControllerDeinitSynchronousReleaseOnMainThread() {
        let manager = ClickOutsideFocusDismissalManager.shared
        let initialCount = manager.retainCount

        var controller: ClickOutsideFocusDismissalController? = ClickOutsideFocusDismissalController()
        controller?.start()

        #expect(manager.retainCount == initialCount + 1)
        #expect(manager.isMonitoring == true)

        // Deallocate on the main thread without calling stop() explicitly;
        // release must happen synchronously without awaiting an async Task turn.
        controller = nil

        #expect(manager.retainCount == initialCount)
        if initialCount == 0 {
            #expect(manager.isMonitoring == false)
        }
    }

    // MARK: - 4. PasteboardHelper (Isolated Unique Pasteboard)

    @Test("PasteboardHelper copies UTF-8 text and dual PNG + TIFF image representations onto an isolated pasteboard")
    @MainActor
    func pasteboardHelperTextAndDualImageRepresentations() {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }

        let expectedText = "UnitPin Offline — UTF-8 ✓ 🚀"
        let didCopyText = PasteboardHelper.copy(text: expectedText, pasteboard: pasteboard)
        #expect(didCopyText == true)
        #expect(pasteboard.string(forType: .string) == expectedText)

        let bitmapRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 16,
            pixelsHigh: 16,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        #expect(bitmapRep != nil)

        if let bitmapRep {
            bitmapRep.setColor(NSColor(deviceRed: 0.1, green: 0.5, blue: 0.95, alpha: 1.0), atX: 4, y: 4)
            let image = NSImage(size: NSSize(width: 16, height: 16))
            image.addRepresentation(bitmapRep)

            let didCopyImage = PasteboardHelper.copy(image: image, pasteboard: pasteboard)
            #expect(didCopyImage == true)

            let pngData = pasteboard.data(forType: .png)
            let tiffData = pasteboard.data(forType: .tiff)

            #expect(pngData != nil)
            #expect(tiffData != nil)
            #expect((pngData?.count ?? 0) > 8)
            #expect((tiffData?.count ?? 0) > 8)

            // Verify PNG signature bytes: 89 50 4E 47 0D 0A 1A 0A
            let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            if let pngData {
                #expect(Array(pngData.prefix(8)) == pngSignature)
            }
        }
    }
}
