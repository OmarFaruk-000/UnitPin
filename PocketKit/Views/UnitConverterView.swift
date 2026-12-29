//
//  UnitConverterView.swift
//  PocketKit
//

import AppKit
import SwiftUI

// MARK: - Focused Scene Menu Bar Command Target

/// Stable scene-level reference target published via `.focusedSceneValue` while
/// `UnitConverterView` is active. Keeping object identity (`===`) constant across
/// view updates prevents macOS menu re-diffing and flickering while open.
@Observable
@MainActor
final class UnitConverterCommandTarget: Equatable {
    var canSave: Bool = false
    var canCopyResult: Bool = false
    var canSwap: Bool = false
    var canUndo: Bool = false
    var canRedo: Bool = false

    @ObservationIgnored var focusSmartBar: () -> Void = {}
    @ObservationIgnored var swapUnits: () -> Void = {}
    @ObservationIgnored var saveToHistory: () -> Void = {}
    @ObservationIgnored var copyResult: () -> Void = {}
    @ObservationIgnored var copyEquation: () -> Void = {}
    @ObservationIgnored var togglePin: () -> Void = {}
    @ObservationIgnored var toggleHistory: () -> Void = {}
    @ObservationIgnored var toggleFavorites: () -> Void = {}
    @ObservationIgnored var toggleGuide: () -> Void = {}
    @ObservationIgnored var undo: () -> Void = {}
    @ObservationIgnored var redo: () -> Void = {}

    nonisolated static func == (lhs: UnitConverterCommandTarget, rhs: UnitConverterCommandTarget) -> Bool {
        lhs === rhs
    }

    func clearHandlers() {
        canSave = false
        canCopyResult = false
        canSwap = false
        canUndo = false
        canRedo = false

        focusSmartBar = {}
        swapUnits = {}
        saveToHistory = {}
        copyResult = {}
        copyEquation = {}
        togglePin = {}
        toggleHistory = {}
        toggleFavorites = {}
        toggleGuide = {}
        undo = {}
        redo = {}
    }
}

private struct UnitConverterCommandTargetKey: FocusedValueKey {
    typealias Value = UnitConverterCommandTarget
}

extension FocusedValues {
    var unitConverterCommandTarget: UnitConverterCommandTarget? {
        get { self[UnitConverterCommandTargetKey.self] }
        set { self[UnitConverterCommandTargetKey.self] = newValue }
    }
}

// MARK: - Hosting Window Probe

/// Non-interactive background probe that reports the hosting `NSWindow` weakly
/// so the local undo/redo key monitor only handles key events belonging to this
/// converter's window.
private struct UnitConverterWindowAccessor: NSViewRepresentable {
    let onWindowChange: (NSWindow?) -> Void

    func makeNSView(context: Context) -> UnitConverterWindowProbeNSView {
        let view = UnitConverterWindowProbeNSView()
        view.onWindowChange = onWindowChange
        return view
    }

    func updateNSView(_ nsView: UnitConverterWindowProbeNSView, context: Context) {
        nsView.onWindowChange = onWindowChange
        nsView.reportCurrentWindowIfNeeded()
    }
}

@MainActor
private final class UnitConverterWindowProbeNSView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?
    private weak var lastReportedWindow: NSWindow?
    private var hasReportedInitialWindow: Bool = false

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        reportCurrentWindowIfNeeded()
    }

    func reportCurrentWindowIfNeeded() {
        if !hasReportedInitialWindow || lastReportedWindow !== window {
            hasReportedInitialWindow = true
            lastReportedWindow = window
            onWindowChange?(window)
        }
    }
}

// MARK: - Text-Field-Safe Scoped Undo/Redo Key Monitor

private nonisolated final class UnitConverterEventMonitorTokenBox: @unchecked Sendable {
    let token: Any

    nonisolated init(_ token: Any) {
        self.token = token
    }
}

/// Lifecycle-managed local key-down monitor that handles `⌘Z` / `⇧⌘Z` for
/// converter state undo/redo without intercepting native undo/redo inside text
/// controls, modal windows, attached sheets, or other windows.
@MainActor
final class UnitConverterUndoKeyMonitor {
    nonisolated(unsafe) private var eventMonitorBox: UnitConverterEventMonitorTokenBox?
    private(set) weak var hostWindow: NSWindow?
    private var onUndo: (() -> Bool)?
    private var onRedo: (() -> Bool)?

    func attach(window: NSWindow?) {
        hostWindow = window
    }

    func start(
        onUndo: @escaping () -> Bool,
        onRedo: @escaping () -> Bool
    ) {
        self.onUndo = onUndo
        self.onRedo = onRedo
        guard eventMonitorBox == nil else { return }

        if let token = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard Thread.isMainThread else { return event }
            let handled = MainActor.assumeIsolated {
                self?.handleKeyDown(event) ?? false
            }
            return handled ? nil : event
        }) {
            eventMonitorBox = UnitConverterEventMonitorTokenBox(token)
        }
    }

    func stop() {
        onUndo = nil
        onRedo = nil
        guard let monitorBox = eventMonitorBox else { return }
        NSEvent.removeMonitor(monitorBox.token)
        eventMonitorBox = nil
    }

    deinit {
        guard let monitorBox = eventMonitorBox else { return }
        eventMonitorBox = nil
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                NSEvent.removeMonitor(monitorBox.token)
            }
        } else {
            Task { @MainActor in
                NSEvent.removeMonitor(monitorBox.token)
            }
        }
    }

    nonisolated static func shouldHandleUndoKeyEvent(
        charactersIgnoringModifiers: String?,
        modifierFlags: NSEvent.ModifierFlags,
        isSameWindow: Bool,
        hasModalWindow: Bool,
        hasAttachedSheet: Bool,
        isTextResponder: Bool
    ) -> (shouldHandle: Bool, isRedo: Bool) {
        guard charactersIgnoringModifiers?.lowercased() == "z" else {
            return (false, false)
        }

        // Mask strictly to primary command modifiers so Caps Lock (or numeric pad/function flags)
        // never breaks ⌘Z / ⇧⌘Z matching.
        let modifiers = modifierFlags.intersection([.command, .option, .control, .shift])
        let isUndo = modifiers == .command
        let isRedo = modifiers == [.command, .shift]
        guard isUndo || isRedo else {
            return (false, false)
        }

        guard isSameWindow, !hasModalWindow, !hasAttachedSheet, !isTextResponder else {
            return (false, false)
        }

        return (true, isRedo)
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        guard let targetWindow = hostWindow else {
            return false
        }

        let decision = Self.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: event.charactersIgnoringModifiers,
            modifierFlags: event.modifierFlags,
            isSameWindow: event.window === targetWindow,
            hasModalWindow: NSApp.modalWindow != nil,
            hasAttachedSheet: targetWindow.attachedSheet != nil || !targetWindow.sheets.isEmpty,
            isTextResponder: Self.isTextInputResponder(targetWindow.firstResponder)
        )
        guard decision.shouldHandle else {
            return false
        }

        return decision.isRedo ? (onRedo?() ?? false) : (onUndo?() ?? false)
    }

    private static func isTextInputResponder(_ responder: NSResponder?) -> Bool {
        responder is NSTextView || responder is NSTextField || responder is NSText
    }
}

struct UnitConverterView: View {
    private struct CommandSyncState: Equatable {
        let fromValueString: String
        let toValueString: String
        let fromUnitIndex: Int
        let toUnitIndex: Int
        let selectedCategory: ConversionCategory
        let digitalStorageMode: DigitalStorageMode
        let decimalPrecision: Int
        let typographyBasePx: Double
        let activeInputSide: UnitConverterViewModel.ActiveInputSide
        let canUndo: Bool
        let canRedo: Bool
    }

    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    @State private var viewModel: UnitConverterViewModel
    @State private var commandTarget = UnitConverterCommandTarget()
    @State private var undoKeyMonitor = UnitConverterUndoKeyMonitor()
    @FocusState private var isSmartBarFocused: Bool

    @State private var isFavoritesPresented: Bool = false
    @State private var isHistoryPresented: Bool = false
    @State private var isGuidePresented: Bool = false

    @State private var showFeedback: Bool = false
    @State private var feedbackMessage: String = ""
    @State private var feedbackIsError: Bool = false
    @State private var feedbackTask: Task<Void, Never>?

    @State private var pendingDeleteEntry: ConversionRecord?
    @State private var pendingBulkDeleteIDs: Set<UUID> = []
    @State private var showDeleteConfirmation: Bool = false
    @State private var showBulkDeleteConfirmation: Bool = false
    @State private var showClearConfirmation: Bool = false
    @State private var showInvalidInputAlert: Bool = false

    @MainActor
    init(viewModel: UnitConverterViewModel? = nil) {
        _viewModel = State(
            initialValue: viewModel ?? UnitConverterViewModel(storage: .shared, persistsChanges: true)
        )
    }

    nonisolated static func shouldHandleUndoKeyEvent(
        charactersIgnoringModifiers: String?,
        modifierFlags: NSEvent.ModifierFlags,
        isSameWindow: Bool,
        hasModalWindow: Bool,
        hasAttachedSheet: Bool,
        isTextResponder: Bool
    ) -> (shouldHandle: Bool, isRedo: Bool) {
        UnitConverterUndoKeyMonitor.shouldHandleUndoKeyEvent(
            charactersIgnoringModifiers: charactersIgnoringModifiers,
            modifierFlags: modifierFlags,
            isSameWindow: isSameWindow,
            hasModalWindow: hasModalWindow,
            hasAttachedSheet: hasAttachedSheet,
            isTextResponder: isTextResponder
        )
    }

    nonisolated static func truncatedDeleteAlertEquation(
        _ equation: String,
        maxLength: Int = 120
    ) -> String {
        let safeMaxLength = max(1, maxLength)
        guard equation.count > safeMaxLength else {
            return equation
        }
        return String(equation.prefix(safeMaxLength)) + "…"
    }

    private var bulkDeleteAlertTitle: String {
        let count = pendingBulkDeleteIDs.isEmpty
            ? viewModel.selectedHistoryIDs.count
            : pendingBulkDeleteIDs.count
        return count == 1 ? "Delete 1 Selected Entry?" : "Delete \(count) Selected Entries?"
    }

    private var commandSyncState: CommandSyncState {
        CommandSyncState(
            fromValueString: viewModel.fromValueString,
            toValueString: viewModel.toValueString,
            fromUnitIndex: viewModel.fromUnitIndex,
            toUnitIndex: viewModel.toUnitIndex,
            selectedCategory: viewModel.selectedCategory,
            digitalStorageMode: viewModel.digitalStorageMode,
            decimalPrecision: viewModel.decimalPrecision,
            typographyBasePx: viewModel.typographyBasePx,
            activeInputSide: viewModel.activeInputSide,
            canUndo: viewModel.canUndo,
            canRedo: viewModel.canRedo
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: touchComfortEnabled ? max(touchMetrics.sectionSpacing, 20) : 16) {
                    UnitConverterSmartBarSection(
                        viewModel: viewModel,
                        smartBarFocus: $isSmartBarFocused,
                        isFavoritesPresented: $isFavoritesPresented,
                        isHistoryPresented: $isHistoryPresented,
                        isGuidePresented: $isGuidePresented,
                        onApplySmartQuery: handleApplySmartQuery,
                        onCopySmartResult: { value in
                            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            PasteboardHelper.copy(text: trimmed)
                            triggerFeedback("Copied \(trimmed)")
                        },
                        onSelectSearchResult: handleSelectSearchResult,
                        onUndo: handleUndo,
                        onRedo: handleRedo,
                        favoritesPopover: { favoritesPopoverContent },
                        historyPopover: { historyPopoverContent },
                        guidePopover: {
                            UnitGuidePopoverView(initialParentWindow: undoKeyMonitor.hostWindow)
                        }
                    )

                    UnitConverterHeroCard(
                        viewModel: viewModel,
                        onCopyValue: { value, label in
                            let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmedValue.isEmpty else { return }
                            PasteboardHelper.copy(text: trimmedValue)
                            let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
                            triggerFeedback("Copied \(trimmedLabel.isEmpty ? trimmedValue : trimmedLabel)")
                        },
                        onSaveToHistory: handleSaveToHistory,
                        onTogglePin: handleTogglePin,
                        onInvalidInput: {
                            if !showInvalidInputAlert {
                                showInvalidInputAlert = true
                            }
                        },
                        onSwapUnits: handleSwapUnits
                    )

                    UnitCompareMatrixView(
                        viewModel: viewModel,
                        onCopyValue: { value, _ in
                            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            PasteboardHelper.copy(text: trimmed)
                            triggerFeedback("Copied \(trimmed)")
                        },
                        onSetAsSource: { index, _ in
                            guard index != viewModel.fromUnitIndex else { return }
                            viewModel.setSourceFromCompare(unitIndex: index)
                            if viewModel.fromUnitIndex == index {
                                triggerFeedback("Source set to \(viewModel.fromUnit.symbol)")
                            }
                        },
                        onSetAsTarget: { index in
                            guard viewModel.currentUnits.indices.contains(index),
                                  index != viewModel.toUnitIndex else {
                                return
                            }
                            viewModel.toUnitIndex = index
                            triggerFeedback("Target set to \(viewModel.toUnit.symbol)")
                        }
                    )
                }
                .padding(.horizontal, 22)
                .padding(.vertical, touchComfortEnabled ? 20 : 18)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollContentBackground(.hidden)
            .unitConverterHideTopScrollEdgeEffect()
            .clipped()

            if showFeedback {
                feedbackToastOverlay
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .background(AdaptiveWorkspaceCanvas())
        .background(
            UnitConverterWindowAccessor { window in
                undoKeyMonitor.attach(window: window)
            }
        )
        .focusedSceneValue(\.unitConverterCommandTarget, commandTarget)
        .onAppear {
            syncCommandTarget()
            startUndoKeyMonitor()
        }
        .onChange(of: commandSyncState) { _, _ in
            syncCommandTarget()
        }
        .onDisappear {
            undoKeyMonitor.stop()
            commandTarget.clearHandlers()
            feedbackTask?.cancel()
            feedbackTask = nil
            showFeedback = false
        }
        .onChange(of: isHistoryPresented) { _, isPresented in
            if !isPresented && !showBulkDeleteConfirmation {
                viewModel.isEditingHistory = false
                viewModel.deselectAllHistory()
                viewModel.historySearchText = ""
            }
        }
        .alert("Numbers & Math Only", isPresented: $showInvalidInputAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enter digits (0–9), decimal point (.), scientific notation (e), or math operators (+, −, ×, ÷, ^, parentheses). Use the Smart Bar above to type unit names.")
        }
        .alert("Delete History Entry?", isPresented: $showDeleteConfirmation, presenting: pendingDeleteEntry) { item in
            Button("Delete", role: .destructive) {
                pendingDeleteEntry = nil
                if viewModel.deleteHistoryItem(item) {
                    triggerFeedback("Deleted history entry")
                } else {
                    triggerFeedback("Couldn't delete history entry", isError: true)
                }
            }
            Button("Cancel", role: .cancel) { pendingDeleteEntry = nil }
        } message: { item in
            Text("Remove \"\(Self.truncatedDeleteAlertEquation(item.formattedEquation))\" from your conversion history?")
        }
        .alert(bulkDeleteAlertTitle, isPresented: $showBulkDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                let snapshotIDs = pendingBulkDeleteIDs
                pendingBulkDeleteIDs = []
                let count = snapshotIDs.isEmpty ? viewModel.selectedHistoryIDs.count : snapshotIDs.count
                if !snapshotIDs.isEmpty {
                    viewModel.selectedHistoryIDs = snapshotIDs
                }
                let deleted = viewModel.deleteSelectedHistory()
                if !isHistoryPresented {
                    viewModel.isEditingHistory = false
                    viewModel.deselectAllHistory()
                    viewModel.historySearchText = ""
                }
                if deleted {
                    triggerFeedback("Deleted \(count) \(count == 1 ? "entry" : "entries")")
                } else {
                    triggerFeedback("Couldn't delete selected entries", isError: true)
                }
            }
            Button("Cancel", role: .cancel) {
                pendingBulkDeleteIDs = []
                if !isHistoryPresented {
                    viewModel.isEditingHistory = false
                    viewModel.deselectAllHistory()
                    viewModel.historySearchText = ""
                }
            }
        } message: {
            Text("This will permanently remove the selected conversions from your history.")
        }
        .alert("Clear All History?", isPresented: $showClearConfirmation) {
            Button("Clear All", role: .destructive) {
                if viewModel.clearHistory() {
                    triggerFeedback("Cleared history")
                } else {
                    triggerFeedback("Couldn't clear history", isError: true)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove all saved conversions from your history.")
        }
    }

    // MARK: - Popovers

    private var favoritesPopoverContent: some View {
        UnitFavoritesPopoverView(
            viewModel: viewModel,
            onApply: { pair in
                viewModel.applyPinnedPair(pair)
                isFavoritesPresented = false
                triggerFeedback("Loaded \(pair.fromSymbol) ⇄ \(pair.toSymbol)")
            },
            onUnpin: { pair in
                if viewModel.unpinPair(pair) {
                    triggerFeedback("Unpinned pair")
                } else {
                    triggerFeedback("Couldn't update pinned pairs", isError: true)
                }
            },
            onMove: { sourceIndex, destinationIndex in
                if !viewModel.movePinnedPair(from: sourceIndex, to: destinationIndex) {
                    triggerFeedback("Couldn't reorder pinned pairs", isError: true)
                }
            }
        )
    }

    private var historyPopoverContent: some View {
        UnitHistoryPopoverView(
            viewModel: viewModel,
            onRestore: { record in
                viewModel.loadFromHistory(record)
                isHistoryPresented = false
                triggerFeedback("Restored conversion")
            },
            onCopyValue: { record in
                let value = viewModel.copyableValue(for: record).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { return }
                PasteboardHelper.copy(text: value)
                triggerFeedback("Copied \(value)")
            },
            onCopyEquation: { record in
                let equation = viewModel.copyableEquation(for: record).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !equation.isEmpty else { return }
                PasteboardHelper.copy(text: equation)
                triggerFeedback("Copied equation")
            },
            onRequestDelete: { record in
                pendingDeleteEntry = record
                showDeleteConfirmation = true
            },
            onRequestBulkDelete: {
                pendingBulkDeleteIDs = viewModel.selectedHistoryIDs
                guard !pendingBulkDeleteIDs.isEmpty else { return }
                showBulkDeleteConfirmation = true
            },
            onRequestClearAll: { showClearConfirmation = true }
        )
    }

    // MARK: - Toast Overlay

    private var feedbackToastOverlay: some View {
        HStack(spacing: 8) {
            Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(feedbackIsError ? Color.orange : Color.green)
            Text(feedbackMessage)
                .font(PocketTypography.controlMedium)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: Capsule())
        .overlay(
            Capsule()
                .stroke(feedbackIsError ? Color.orange.opacity(0.45) : Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 4)
        .padding(.top, 14)
        .transition(.move(edge: .top).combined(with: .opacity))
        .allowsHitTesting(false)
    }

    // MARK: - Command Synchronization & Undo Monitor

    private func syncCommandTarget() {
        let trimmedFrom = viewModel.fromValueString.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTo = viewModel.toValueString.trimmingCharacters(in: .whitespacesAndNewlines)

        commandTarget.canSave = viewModel.makeRecord() != nil
        commandTarget.canCopyResult = !trimmedFrom.isEmpty && !trimmedTo.isEmpty
        commandTarget.canSwap = viewModel.fromUnitIndex != viewModel.toUnitIndex
        commandTarget.canUndo = viewModel.canUndo
        commandTarget.canRedo = viewModel.canRedo

        commandTarget.focusSmartBar = { isSmartBarFocused = true }
        commandTarget.swapUnits = { handleSwapUnits() }
        commandTarget.saveToHistory = { handleSaveToHistory() }
        commandTarget.copyResult = { handleCopyResult() }
        commandTarget.copyEquation = { handleCopyEquation() }
        commandTarget.togglePin = { handleTogglePin() }
        commandTarget.toggleHistory = {
            let next = !isHistoryPresented
            if next {
                isFavoritesPresented = false
                isGuidePresented = false
            }
            isHistoryPresented = next
        }
        commandTarget.toggleFavorites = {
            let next = !isFavoritesPresented
            if next {
                isHistoryPresented = false
                isGuidePresented = false
            }
            isFavoritesPresented = next
        }
        commandTarget.toggleGuide = {
            let next = !isGuidePresented
            if next {
                isHistoryPresented = false
                isFavoritesPresented = false
            }
            isGuidePresented = next
        }
        commandTarget.undo = { handleUndo() }
        commandTarget.redo = { handleRedo() }
    }

    private func startUndoKeyMonitor() {
        undoKeyMonitor.start(
            onUndo: {
                guard !isHistoryPresented && !isFavoritesPresented && !isGuidePresented else {
                    return false
                }
                guard viewModel.canUndo else { return false }
                handleUndo()
                return true
            },
            onRedo: {
                guard !isHistoryPresented && !isFavoritesPresented && !isGuidePresented else {
                    return false
                }
                guard viewModel.canRedo else { return false }
                handleRedo()
                return true
            }
        )
    }

    // MARK: - Actions & Feedback

    private func handleApplySmartQuery() {
        let trimmedQuery = viewModel.smartQueryText.trimmingCharacters(in: .whitespacesAndNewlines)
        if viewModel.applySmartQuery() {
            viewModel.clearSmartQuery()
            isSmartBarFocused = false
            triggerFeedback("Applied \(viewModel.fromUnit.symbol) → \(viewModel.toUnit.symbol)")
        } else if !trimmedQuery.isEmpty {
            triggerFeedback("Couldn't parse conversion query", isError: true)
        }
    }

    private func handleSelectSearchResult(_ result: UnitSearchResult) {
        viewModel.selectSearchResult(result)
        viewModel.clearSmartQuery()
        isSmartBarFocused = false
        triggerFeedback("Switched to \(result.unit.name)")
    }

    private func handleSwapUnits() {
        guard viewModel.fromUnitIndex != viewModel.toUnitIndex else { return }
        viewModel.swapUnits()
        triggerFeedback("Swapped \(viewModel.fromUnit.symbol) ⇄ \(viewModel.toUnit.symbol)")
    }

    private func handleSaveToHistory() {
        switch viewModel.saveCurrentToHistoryOutcome() {
        case .saved:
            triggerFeedback("Saved to history")
        case .duplicate:
            triggerFeedback("Already saved in history")
        case .invalid:
            triggerFeedback("Nothing to save", isError: true)
        case .failed:
            triggerFeedback("Couldn't save to history", isError: true)
        }
    }

    private func handleCopyResult() {
        let rawResultText = viewModel.activeInputSide == .target
            ? viewModel.fromValueString
            : viewModel.toValueString
        let resultText = rawResultText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resultText.isEmpty else { return }
        PasteboardHelper.copy(text: resultText)
        triggerFeedback("Copied \(resultText)")
    }

    private func handleCopyEquation() {
        let fromText = viewModel.fromValueString.trimmingCharacters(in: .whitespacesAndNewlines)
        let toText = viewModel.toValueString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !fromText.isEmpty, !toText.isEmpty else { return }
        let equation: String
        if viewModel.activeInputSide == .target {
            equation = "\(toText) \(viewModel.toUnit.symbol) = \(fromText) \(viewModel.fromUnit.symbol)"
        } else {
            equation = "\(fromText) \(viewModel.fromUnit.symbol) = \(toText) \(viewModel.toUnit.symbol)"
        }
        PasteboardHelper.copy(text: equation)
        triggerFeedback("Copied equation")
    }

    private func handleTogglePin() {
        let wasPinned = viewModel.isCurrentPairPinned
        if viewModel.togglePinCurrentPair() {
            triggerFeedback(wasPinned ? "Unpinned pair" : "Pinned \(viewModel.fromUnit.symbol) ⇄ \(viewModel.toUnit.symbol)")
        } else {
            triggerFeedback("Couldn't update pinned pairs", isError: true)
        }
    }

    private func handleUndo() {
        guard viewModel.canUndo else { return }
        viewModel.undo()
        triggerFeedback("Undid change")
    }

    private func handleRedo() {
        guard viewModel.canRedo else { return }
        viewModel.redo()
        triggerFeedback("Redid change")
    }

    private func triggerFeedback(_ message: String, isError: Bool = false) {
        feedbackTask?.cancel()
        feedbackMessage = message
        feedbackIsError = isError
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            showFeedback = true
        }
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            feedbackTask = nil
            withAnimation(.easeOut(duration: 0.2)) {
                showFeedback = false
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func unitConverterHideTopScrollEdgeEffect() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}

#Preview {
    UnitConverterView(viewModel: UnitConverterViewModel(persistsChanges: false))
        .frame(width: 900, height: 700)
}
