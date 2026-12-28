//
//  UnitBatch3BAuditHardeningTests.swift
//  PocketKitTests
//

import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import PocketKitCore

@Suite("Unit Converter Batch 3B — Views Part 2 (UnitConverterView, SmartBar, HistoryPopover)")
struct UnitBatch3BAuditHardeningTests {

    // MARK: - 1. Window-Scoped, Caps-Lock-Safe Undo/Redo Key Event Matching

    @Test("shouldHandleUndoKeyEvent handles Cmd+Z and Shift+Cmd+Z with and without Caps Lock")
    func undoKeyEventHandlesUndoAndRedoEvenWithCapsLock() {
        let plainUndo = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: .command,
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(plainUndo.shouldHandle == true)
        #expect(plainUndo.isRedo == false)

        let capsLockUndo = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "Z",
            modifierFlags: [.command, .capsLock],
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(capsLockUndo.shouldHandle == true)
        #expect(capsLockUndo.isRedo == false)

        let plainRedo = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: [.command, .shift],
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(plainRedo.shouldHandle == true)
        #expect(plainRedo.isRedo == true)

        let capsLockRedo = UnitConverterUndoKeyMonitor.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "Z",
            modifierFlags: [.command, .shift, .capsLock],
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(capsLockRedo.shouldHandle == true)
        #expect(capsLockRedo.isRedo == true)
    }

    @Test("shouldHandleUndoKeyEvent rejects other windows, modals, sheets, text responders, and extra modifiers")
    func undoKeyEventRejectsInvalidContextsAndModifiers() {
        let wrongWindow = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: .command,
            isSameWindow: false,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(wrongWindow.shouldHandle == false)

        let modalActive = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: .command,
            isSameWindow: true,
            hasModalWindow: true,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(modalActive.shouldHandle == false)

        let sheetAttached = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: [.command, .shift],
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: true,
            isTextResponder: false
        )
        #expect(sheetAttached.shouldHandle == false)

        let textResponder = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: .command,
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: true
        )
        #expect(textResponder.shouldHandle == false)

        let optionCommandZ = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: [.command, .option],
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(optionCommandZ.shouldHandle == false)

        let controlCommandZ = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "z",
            modifierFlags: [.command, .control],
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(controlCommandZ.shouldHandle == false)

        let wrongKey = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: "y",
            modifierFlags: .command,
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(wrongKey.shouldHandle == false)

        let nilKey = UnitConverterView.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: nil,
            modifierFlags: .command,
            isSameWindow: true,
            hasModalWindow: false,
            hasAttachedSheet: false,
            isTextResponder: false
        )
        #expect(nilKey.shouldHandle == false)
    }

    // MARK: - 2. UnitConverterCommandTarget.clearHandlers()

    @Test("UnitConverterCommandTarget.clearHandlers resets all capability flags and closures")
    @MainActor
    func commandTargetClearHandlersResetsFlagsAndClosures() {
        let target = UnitConverterCommandTarget()
        var invokedCount = 0

        target.canSave = true
        target.canCopyResult = true
        target.canSwap = true
        target.canUndo = true
        target.canRedo = true

        target.focusSmartBar = { invokedCount += 1 }
        target.swapUnits = { invokedCount += 1 }
        target.saveToHistory = { invokedCount += 1 }
        target.copyResult = { invokedCount += 1 }
        target.copyEquation = { invokedCount += 1 }
        target.togglePin = { invokedCount += 1 }
        target.toggleHistory = { invokedCount += 1 }
        target.toggleFavorites = { invokedCount += 1 }
        target.toggleGuide = { invokedCount += 1 }
        target.undo = { invokedCount += 1 }
        target.redo = { invokedCount += 1 }

        target.clearHandlers()

        #expect(target.canSave == false)
        #expect(target.canCopyResult == false)
        #expect(target.canSwap == false)
        #expect(target.canUndo == false)
        #expect(target.canRedo == false)

        target.focusSmartBar()
        target.swapUnits()
        target.saveToHistory()
        target.copyResult()
        target.copyEquation()
        target.togglePin()
        target.toggleHistory()
        target.toggleFavorites()
        target.toggleGuide()
        target.undo()
        target.redo()

        #expect(invokedCount == 0)
    }

    // MARK: - 3. SmartBar Query Sanitization & Length Ceiling

    @Test("sanitizeSmartQueryInput collapses line breaks, strips C0 controls, and clamps length")
    func smartBarSanitizesLineBreaksControlsAndLength() {
        typealias SmartBar = UnitConverterSmartBarSection<EmptyView, EmptyView, EmptyView>

        // Collapse CRLF, LF, CR, U+2028, U+2029 to a single space each
        let multiline = "180\r\ncm\nto\rft\u{2028}in\u{2029}m"
        #expect(SmartBar.sanitizeSmartQueryInput(multiline) == "180 cm to ft in m")

        // Strip C0 control characters (0x00...0x1F) and DEL (0x7F)
        let withControls = "100\u{0000}\u{0007}\t\u{001B}km\u{001F} to \u{007F}mi"
        #expect(SmartBar.sanitizeSmartQueryInput(withControls) == "100km to mi")

        // Preserve valid unicode unit symbols and quotes
        let unicodeQuery = "5' 11\" to µm & 25 °C"
        #expect(SmartBar.sanitizeSmartQueryInput(unicodeQuery) == unicodeQuery)

        // Exact maxQueryLength passes unchanged
        let exactLimit = String(repeating: "a", count: UnitQueryParser.maxQueryLength)
        #expect(SmartBar.sanitizeSmartQueryInput(exactLimit) == exactLimit)
        #expect(SmartBar.sanitizeSmartQueryInput(exactLimit).count == UnitQueryParser.maxQueryLength)

        // Oversized multi-KB paste clamps cleanly to maxQueryLength (512)
        let oversized = String(repeating: "x", count: 10_000)
        let clamped = SmartBar.sanitizeSmartQueryInput(oversized)
        #expect(clamped.count == UnitQueryParser.maxQueryLength)
        #expect(clamped == String(repeating: "x", count: UnitQueryParser.maxQueryLength))

        // Mixed oversized multiline paste with controls clamps cleanly
        let messyOversized = String(repeating: "\u{0000}12\r\n", count: 400)
        let messySanitized = SmartBar.sanitizeSmartQueryInput(messyOversized)
        #expect(messySanitized.count == UnitQueryParser.maxQueryLength)
        #expect(!messySanitized.contains("\n"))
        #expect(!messySanitized.contains("\r"))
        #expect(!messySanitized.contains("\u{0000}"))
    }

    // MARK: - 4. Single-Delete Alert Equation Truncation

    @Test("truncatedDeleteAlertEquation preserves short equations and truncates long ones cleanly")
    func deleteAlertEquationTruncation() {
        let shortEquation = "180 cm = 5.91 ft"
        #expect(UnitConverterView.truncatedDeleteAlertEquation(shortEquation) == shortEquation)

        let exactBoundary = String(repeating: "9", count: 120)
        #expect(UnitConverterView.truncatedDeleteAlertEquation(exactBoundary) == exactBoundary)

        let overBoundary = String(repeating: "9", count: 121)
        let truncated = UnitConverterView.truncatedDeleteAlertEquation(overBoundary)
        #expect(truncated == String(repeating: "9", count: 120) + "…")
        #expect(truncated.count == 121)
        #expect(truncated.hasSuffix("…"))

        let customTruncated = UnitConverterView.truncatedDeleteAlertEquation("1234567890", maxLength: 5)
        #expect(customTruncated == "12345…")
    }

    // MARK: - 5. HistoryPopover Row Frame Merging & Pruning

    @Test("UnitHistoryPopoverView.mergedRowFrames preserves off-screen valid IDs, updates incoming, and prunes stale IDs")
    func historyPopoverMergedRowFramesPreservesUpdatesAndPrunes() {
        let offScreenValidID = UUID()
        let visibleUpdatedID = UUID()
        let staleDeletedID = UUID()
        let newlyVisibleID = UUID()
        let invalidIncomingID = UUID()

        let offScreenRect = CGRect(x: 0, y: 0, width: 380, height: 64)
        let oldVisibleRect = CGRect(x: 0, y: 72, width: 380, height: 64)
        let updatedVisibleRect = CGRect(x: 0, y: 80, width: 380, height: 68)
        let staleRect = CGRect(x: 0, y: 144, width: 380, height: 64)
        let newVisibleRect = CGRect(x: 0, y: 156, width: 380, height: 64)
        let invalidRect = CGRect(x: 0, y: 220, width: 380, height: 64)

        let existing: [UUID: CGRect] = [
            offScreenValidID: offScreenRect,
            visibleUpdatedID: oldVisibleRect,
            staleDeletedID: staleRect
        ]
        let incoming: [UUID: CGRect] = [
            visibleUpdatedID: updatedVisibleRect,
            newlyVisibleID: newVisibleRect,
            invalidIncomingID: invalidRect
        ]
        let validIDs: Set<UUID> = [offScreenValidID, visibleUpdatedID, newlyVisibleID]

        let merged = UnitHistoryPopoverView.mergedRowFrames(
            existing: existing,
            incoming: incoming,
            validIDs: validIDs
        )

        #expect(merged.count == 3)
        #expect(merged[offScreenValidID] == offScreenRect)
        #expect(merged[visibleUpdatedID] == updatedVisibleRect)
        #expect(merged[newlyVisibleID] == newVisibleRect)
        #expect(merged[staleDeletedID] == nil)
        #expect(merged[invalidIncomingID] == nil)
    }
}
