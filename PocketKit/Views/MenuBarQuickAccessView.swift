//
//  MenuBarQuickAccessView.swift
//  PocketKit
//

import SwiftUI
import AppKit

nonisolated enum QuickAccessTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case convert = "Convert"
    case qr = "QR Code"
    case dev = "Dev Tools"

    nonisolated var id: String { rawValue }

    nonisolated var icon: String {
        switch self {
        case .convert: return "arrow.left.arrow.right"
        case .qr: return "qrcode"
        case .dev: return "chevron.left.forwardslash.chevron.right"
        }
    }

    nonisolated var toolSection: ToolSection {
        switch self {
        case .convert: return .unitConverter
        case .qr: return .qrCode
        case .dev: return .textTools
        }
    }
}

nonisolated enum QuickDevMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case json = "JSON"
    case base64 = "Base64"
    case url = "URL"

    nonisolated var id: String { rawValue }
}

struct MenuBarQuickAccessView: View {
    nonisolated static let maxQuickConvertInputLength: Int = UnitQueryParser.maxQueryLength
    nonisolated static let maxQuickQRInputCharacters: Int = 4_096
    nonisolated static let maxQuickDevInputBytes: Int = 100_000

    nonisolated static func sanitizeQuickConvertInput(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }

        var result = String()
        result.reserveCapacity(min(raw.utf8.count, maxQuickConvertInputLength))
        var count = 0

        for character in raw {
            if count >= maxQuickConvertInputLength {
                break
            }

            if character == "\r\n"
                || character == "\n"
                || character == "\r"
                || character == "\u{2028}"
                || character == "\u{2029}" {
                result.append(" ")
                count += 1
                continue
            }

            let scalars = character.unicodeScalars
            if scalars.count == 1, let scalar = scalars.first {
                let value = scalar.value
                if value <= 0x1F || value == 0x7F {
                    continue
                }
                result.append(character)
                count += 1
            } else {
                var cleanedScalars = String.UnicodeScalarView()
                var removedAny = false
                for scalar in scalars {
                    let value = scalar.value
                    if value == 0x0A || value == 0x0D || value == 0x2028 || value == 0x2029 {
                        cleanedScalars.append(" ")
                        removedAny = true
                    } else if value <= 0x1F || value == 0x7F {
                        removedAny = true
                    } else {
                        cleanedScalars.append(scalar)
                    }
                }
                if !removedAny {
                    result.append(character)
                    count += 1
                } else if !cleanedScalars.isEmpty {
                    for cleanedChar in String(cleanedScalars) {
                        if count >= maxQuickConvertInputLength {
                            break
                        }
                        result.append(cleanedChar)
                        count += 1
                    }
                }
            }
        }

        return result
    }

    nonisolated static func clampQuickQRInput(_ raw: String) -> String {
        guard let cutoff = raw.index(
            raw.startIndex,
            offsetBy: maxQuickQRInputCharacters,
            limitedBy: raw.endIndex
        ), cutoff < raw.endIndex else {
            return raw
        }
        return String(raw[..<cutoff])
    }

    nonisolated static func exceedsQuickDevLimit(_ text: String) -> Bool {
        text.utf8.count > maxQuickDevInputBytes
    }

    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    @State private var selectedTab: QuickAccessTab = .convert
    @State private var copyFeedbackText: String?
    @State private var copyFeedbackIsError: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>?

    // MARK: - Quick Convert State
    private let queryParser = UnitQueryParser.shared

    private struct SmartQueryCacheKey: Equatable {
        let text: String
        let storageMode: DigitalStorageMode
        let typographyBasePx: Double
    }

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static let editableNumberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 8
        return formatter
    }()

    @State private var convertCategory: ConversionCategory = .length
    @State private var digitalStorageMode: DigitalStorageMode = .siDecimal
    @State private var fromUnitIndex: Int = 4 // Meters
    @State private var toUnitIndex: Int = 7   // Feet
    @State private var fromValueText: String = "1"
    @State private var pinnedPairs: [PinnedConversionPair] = []
    @State private var preferredDecimalPrecision: Int = 2
    @State private var preferredTypographyBasePx: Double = 16.0
    @State private var cachedSmartQueryKey: SmartQueryCacheKey?
    @State private var cachedSmartQueryMatch: UnitQueryMatch?

    // MARK: - Quick QR State
    @State private var qrInputText: String = "https://apple.com"
    @State private var qrImage: NSImage?
    @State private var qrErrorMessage: String?
    @State private var qrGenerationCounter: UInt64 = 0
    @State private var qrRenderTask: Task<Void, Never>?
    @State private var lastRenderedQRInput: String?

    // MARK: - Quick Dev State
    @State private var devMode: QuickDevMode = .json
    @State private var devInputText: String = "{\"app\":\"PocketKit\",\"offline\":true}"
    @State private var devOutputText: String = ""
    @State private var devErrorMessage: String?
    @State private var devGenerationCounter: UInt64 = 0
    @State private var devOperationTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            headerBar
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            Picker("Quick Tool", selection: $selectedTab) {
                ForEach(QuickAccessTab.allCases) { tab in
                    Label(tab.rawValue, systemImage: tab.icon)
                        .tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Quick Tool")
            .padding(.horizontal, 14)
            .padding(.bottom, 10)

            Divider()

            Group {
                switch selectedTab {
                case .convert:
                    quickConvertView
                case .qr:
                    quickQRView
                case .dev:
                    quickDevView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(14)

            Divider()

            footerBar
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .frame(
            width: (touchComfortEnabled && selectedTab == .convert) ? 396 : 364,
            height: (touchComfortEnabled && selectedTab == .convert) ? 560 : 468
        )
        .onAppear {
            reloadPinnedPairs()
            reloadConverterPreferences()
            refreshCachedSmartQueryMatch()
            if selectedTab == .qr {
                regenerateQRCodeIfNeeded()
            }
        }
        .onDisappear {
            qrRenderTask?.cancel()
            qrRenderTask = nil
            cancelPendingDevOperation()
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
            copyFeedbackText = nil
            copyFeedbackIsError = false
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab == .convert {
                reloadPinnedPairs()
                reloadConverterPreferences()
                refreshCachedSmartQueryMatch()
            }
            if newTab == .qr {
                regenerateQRCodeIfNeeded()
            } else {
                qrRenderTask?.cancel()
                qrRenderTask = nil
            }
            if newTab != .dev {
                cancelPendingDevOperation()
            }
        }
        .onChange(of: fromValueText) { _, newValue in
            let sanitized = Self.sanitizeQuickConvertInput(newValue)
            if sanitized != newValue {
                fromValueText = sanitized
                return
            }
            refreshCachedSmartQueryMatch()
        }
        .onChange(of: digitalStorageMode) { _, _ in
            refreshCachedSmartQueryMatch()
        }
        .onChange(of: preferredTypographyBasePx) { _, _ in
            refreshCachedSmartQueryMatch()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: HistoryStorageService.favoritesDidChangeNotification)
        ) { notification in
            guard notification.userInfo?[HistoryStorageService.storePathUserInfoKey] as? String
                    == HistoryStorageService.shared.baseDirectoryURL.path else {
                return
            }
            reloadPinnedPairs()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: HistoryStorageService.preferencesDidChangeNotification)
        ) { notification in
            guard notification.userInfo?[HistoryStorageService.storePathUserInfoKey] as? String
                    == HistoryStorageService.shared.baseDirectoryURL.path else {
                return
            }
            reloadConverterPreferences()
        }
    }

    // MARK: - Header & Footer

    private var headerBar: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [.accentColor, .accentColor.opacity(0.8)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 26, height: 26)

                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 0) {
                Text("PocketKit")
                    .font(.system(size: 13, weight: .semibold))
                Text("Quick Access • Offline")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let feedback = copyFeedbackText {
                let feedbackColor: Color = copyFeedbackIsError ? .orange : .green
                let feedbackIcon = copyFeedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                HStack(spacing: 4) {
                    Image(systemName: feedbackIcon)
                        .font(.system(size: 10))
                    Text(feedback)
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(feedbackColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(feedbackColor.opacity(0.12), in: Capsule())
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Button {
                openFullWindow()
            } label: {
                Label("Open Full Window", systemImage: "macwindow")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .help("Quit PocketKit")
            .accessibilityLabel("Quit PocketKit")
        }
    }

    // MARK: - Mode 1: Quick Convert

    private struct QuickConvertResolution {
        let category: ConversionCategory
        let storageMode: DigitalStorageMode
        let inputValue: Double
        let fromUnit: NamedDimension
        let toUnit: NamedDimension
        let convertedValue: Double
        let smartQueryMatch: UnitQueryMatch?
    }

    private var currentUnits: [NamedDimension] {
        convertCategory.crossStandardUnits(primaryMode: digitalStorageMode)
    }

    private var safeFromUnit: NamedDimension {
        guard !currentUnits.isEmpty else {
            return NamedDimension(name: "Unit", symbol: "", baseValue: 1.0)
        }
        let clampedIndex = min(max(fromUnitIndex, 0), currentUnits.count - 1)
        return currentUnits[clampedIndex]
    }

    private var safeToUnit: NamedDimension {
        guard !currentUnits.isEmpty else {
            return NamedDimension(name: "Unit", symbol: "", baseValue: 1.0)
        }
        let clampedIndex = min(max(toUnitIndex, 0), currentUnits.count - 1)
        return currentUnits[clampedIndex]
    }

    private var categoryPickerBinding: Binding<ConversionCategory> {
        Binding(
            get: { convertCategory },
            set: { newCategory in
                guard newCategory != convertCategory else { return }
                if convertCategory == .length && newCategory != .length {
                    let trimmed = fromValueText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let feetValue = UnitExpressionParser.parseFeetAndInches(trimmed),
                       feetValue.isFinite {
                        fromValueText = formatEditableNumericValue(feetValue)
                    }
                }
                convertCategory = newCategory
                let units = newCategory.crossStandardUnits(primaryMode: digitalStorageMode)
                fromUnitIndex = 0
                toUnitIndex = units.count > 1 ? 1 : 0
            }
        )
    }

    private var storageModePickerBinding: Binding<DigitalStorageMode> {
        Binding(
            get: { digitalStorageMode },
            set: { newMode in
                guard newMode != digitalStorageMode else { return }
                let previousFromID = safeFromUnit.id
                let previousToID = safeToUnit.id
                digitalStorageMode = newMode
                let units = convertCategory.crossStandardUnits(primaryMode: newMode)
                if !units.isEmpty {
                    fromUnitIndex = units.firstIndex(where: { $0.id == previousFromID }) ?? 0
                    let fallbackTo = units.count > 1 ? 1 : 0
                    toUnitIndex = units.firstIndex(where: { $0.id == previousToID }) ?? fallbackTo
                }
            }
        )
    }

    private var fromUnitPickerBinding: Binding<Int> {
        Binding(
            get: { fromUnitIndex },
            set: { newIndex in
                guard newIndex != fromUnitIndex else { return }
                let units = currentUnits
                let wasLengthFeet = (convertCategory == .length && safeFromUnit.symbol == "ft")
                let nextIsFeet = units.indices.contains(newIndex) && units[newIndex].symbol == "ft"
                if wasLengthFeet && !nextIsFeet {
                    let trimmed = fromValueText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let feetValue = UnitExpressionParser.parseFeetAndInches(trimmed),
                       feetValue.isFinite {
                        fromValueText = formatEditableNumericValue(feetValue)
                    }
                }
                fromUnitIndex = newIndex
            }
        )
    }

    private var currentSmartQueryKey: SmartQueryCacheKey {
        SmartQueryCacheKey(
            text: fromValueText,
            storageMode: digitalStorageMode,
            typographyBasePx: preferredTypographyBasePx
        )
    }

    private func refreshCachedSmartQueryMatch() {
        let key = currentSmartQueryKey
        guard cachedSmartQueryKey != key else { return }
        cachedSmartQueryKey = key
        cachedSmartQueryMatch = queryParser.parse(
            key.text,
            preferredStorageMode: key.storageMode,
            typographyBasePx: key.typographyBasePx
        )
    }

    private var smartQueryMatch: UnitQueryMatch? {
        let key = currentSmartQueryKey
        if cachedSmartQueryKey == key {
            return cachedSmartQueryMatch
        }
        return queryParser.parse(
            key.text,
            preferredStorageMode: key.storageMode,
            typographyBasePx: key.typographyBasePx
        )
    }

    private var parsedFallbackInputValue: Double? {
        let trimmed = fromValueText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if convertCategory == .length && safeFromUnit.symbol == "ft" {
            if let feetValue = UnitExpressionParser.parseFeetAndInches(trimmed),
               feetValue.isFinite {
                return feetValue
            }
        }

        if let evaluated = UnitExpressionParser.parseValue(trimmed),
           evaluated.isFinite {
            return evaluated
        }

        return nil
    }

    private var activeConversionResolution: QuickConvertResolution? {
        if let match = smartQueryMatch {
            if let targetUnit = match.toUnit,
               let converted = match.convertedValue,
               converted.isFinite {
                return QuickConvertResolution(
                    category: match.category,
                    storageMode: match.storageMode,
                    inputValue: match.value,
                    fromUnit: match.fromUnit,
                    toUnit: targetUnit,
                    convertedValue: converted,
                    smartQueryMatch: match
                )
            }

            if match.toUnit == nil {
                let isAlreadyActiveFeetInchesInput =
                    match.category == convertCategory
                    && match.fromUnit.id == safeFromUnit.id
                    && match.rawValueExpression.trimmingCharacters(in: .whitespacesAndNewlines)
                        == fromValueText.trimmingCharacters(in: .whitespacesAndNewlines)

                if !isAlreadyActiveFeetInchesInput {
                    let targetUnits = match.category.crossStandardUnits(primaryMode: match.storageMode)
                    let resolvedTarget: NamedDimension
                    if match.category == convertCategory,
                       safeToUnit.id != match.fromUnit.id,
                       targetUnits.contains(where: { $0.id == safeToUnit.id }) {
                        resolvedTarget = safeToUnit
                    } else {
                        resolvedTarget = targetUnits.first(where: { $0.id != match.fromUnit.id }) ?? match.fromUnit
                    }

                    let converted = UnitConversionService.shared.convert(
                        value: match.value,
                        from: match.fromUnit,
                        to: resolvedTarget,
                        typographyBasePx: preferredTypographyBasePx
                    )
                    if converted.isFinite {
                        return QuickConvertResolution(
                            category: match.category,
                            storageMode: match.storageMode,
                            inputValue: match.value,
                            fromUnit: match.fromUnit,
                            toUnit: resolvedTarget,
                            convertedValue: converted,
                            smartQueryMatch: match
                        )
                    }
                }
            }
        }

        guard let inputValue = parsedFallbackInputValue else {
            return nil
        }

        let result = UnitConversionService.shared.convert(
            value: inputValue,
            from: safeFromUnit,
            to: safeToUnit,
            typographyBasePx: preferredTypographyBasePx
        )
        guard result.isFinite else {
            return nil
        }

        return QuickConvertResolution(
            category: convertCategory,
            storageMode: digitalStorageMode,
            inputValue: inputValue,
            fromUnit: safeFromUnit,
            toUnit: safeToUnit,
            convertedValue: result,
            smartQueryMatch: nil
        )
    }

    private func activeCompoundReadout(for resolved: QuickConvertResolution?) -> CompoundMeasurement? {
        guard let resolved else {
            return nil
        }
        return UnitFormulaAndCompoundService.shared.compoundReadout(
            value: resolved.convertedValue,
            unit: resolved.toUnit,
            category: resolved.category
        )
    }

    private func isTemperatureBelowAbsoluteZero(for resolved: QuickConvertResolution?) -> Bool {
        guard let resolved else {
            return false
        }
        return UnitConversionService.shared.isBelowAbsoluteZero(
            value: resolved.inputValue,
            unit: resolved.fromUnit
        )
    }

    private var quickConvertView: some View {
        let resolved = activeConversionResolution
        let formattedResult = resolved.map { formatNumericValue($0.convertedValue) } ?? "—"

        return VStack(alignment: .leading, spacing: touchComfortEnabled ? 8 : 6) {
            if !pinnedPairs.isEmpty {
                quickConvertPinnedStrip(activeSmartQueryMatch: resolved?.smartQueryMatch)
            }

            quickConvertCategoryRow
            quickConvertInputSection
            quickConvertResultCard(resolved: resolved, formattedResult: formattedResult)

            Spacer(minLength: 0)

            quickConvertActionRow(resolved: resolved, formattedResult: formattedResult)
        }
    }

    @ViewBuilder
    private var quickConvertCategoryRow: some View {
        HStack {
            Text("Category")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Picker("Category", selection: categoryPickerBinding) {
                ForEach(ConversionCategory.allCases) { category in
                    Text(category.rawValue).tag(category)
                }
            }
            .labelsHidden()
            .controlSize(touchComfortEnabled ? .large : .regular)
            .accessibilityLabel("Conversion Category")
            .frame(width: touchComfortEnabled ? 196 : 176)
            .frame(minHeight: touchComfortEnabled ? touchMetrics.listRowMinHeight : 28)
            .contentShape(Rectangle())
        }

        if convertCategory == .digitalStorage {
            HStack(spacing: 8) {
                Text("Standard")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Storage Standard", selection: storageModePickerBinding) {
                    ForEach(DigitalStorageMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Storage Standard")
                .controlSize(touchComfortEnabled ? .regular : .small)
                .frame(width: touchComfortEnabled ? 196 : 176)
                .frame(minHeight: touchComfortEnabled ? 36 : 24)
            }
        }
    }

    private func quickConvertPinnedStrip(activeSmartQueryMatch: UnitQueryMatch?) -> some View {
        let displayedPairs = Array(pinnedPairs.prefix(6))
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: touchComfortEnabled ? touchMetrics.controlSpacing : 6) {
                ForEach(displayedPairs) { pair in
                    pinnedPairChip(pair, activeSmartQueryMatch: activeSmartQueryMatch)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func pinnedPairChip(
        _ pair: PinnedConversionPair,
        activeSmartQueryMatch: UnitQueryMatch?
    ) -> some View {
        let isActive = isPinnedPairActive(pair, activeSmartQueryMatch: activeSmartQueryMatch)
        let label = "\(pair.fromSymbol) ⇄ \(pair.toSymbol)"
        let helpText = "\(pair.fromUnitName) ⇄ \(pair.toUnitName)"
        let accessibilityText = "\(pair.fromUnitName) to \(pair.toUnitName)"

        return Button {
            applyPinnedPair(pair)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.system(size: touchComfortEnabled ? 10 : 8.5, weight: .semibold))
                    .foregroundStyle(.orange)
                Text(label)
                    .font(.system(size: touchComfortEnabled ? 11.5 : 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, touchComfortEnabled ? 11 : 8)
            .padding(.vertical, touchComfortEnabled ? 8 : 4)
            .frame(minHeight: touchComfortEnabled ? touchMetrics.chipMinSize : nil)
            .background {
                if isActive {
                    Capsule()
                        .fill(Color.accentColor.opacity(0.14))
                } else {
                    Capsule()
                        .fill(AdaptiveCardBackground())
                }
            }
            .overlay {
                if isActive {
                    Capsule()
                        .stroke(Color.accentColor.opacity(0.45), lineWidth: 1)
                } else {
                    Capsule()
                        .stroke(AdaptiveBorderColor(), lineWidth: 1)
                }
            }
            .frame(minHeight: touchMetrics.listRowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel(accessibilityText)
    }

    private var quickConvertInputSection: some View {
        let indexedUnits = Array(currentUnits.enumerated())

        return VStack(alignment: .leading, spacing: touchComfortEnabled ? 8 : 6) {
            HStack(spacing: touchComfortEnabled ? 8 : 6) {
                TextField("Value, math, or e.g. 180 cm to ft", text: $fromValueText)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(touchComfortEnabled ? .large : .regular)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .onSubmit {
                        applySmartQueryIfMatched()
                    }

                if !fromValueText.isEmpty {
                    Button {
                        fromValueText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: touchComfortEnabled ? 14 : 12))
                            .foregroundStyle(.secondary)
                            .touchHitTarget()
                    }
                    .buttonStyle(.plain)
                    .help("Clear Input")
                    .accessibilityLabel("Clear Input")
                }

                Button {
                    guard let text = NSPasteboard.general.string(forType: .string) else {
                        showCopyFeedback("Clipboard empty", isError: true)
                        return
                    }
                    let sanitized = Self.sanitizeQuickConvertInput(text)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !sanitized.isEmpty else {
                        showCopyFeedback("Clipboard empty", isError: true)
                        return
                    }
                    fromValueText = sanitized
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: touchComfortEnabled ? 13.5 : 12))
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .touchHitTarget()
                .help("Paste value from Clipboard")
                .accessibilityLabel("Paste value from Clipboard")
            }

            HStack(spacing: touchMetrics.controlSpacing) {
                Picker("From", selection: fromUnitPickerBinding) {
                    quickConvertUnitPickerOptions(indexedUnits: indexedUnits)
                }
                .labelsHidden()
                .controlSize(touchComfortEnabled ? .large : .regular)
                .frame(minHeight: touchMetrics.minHitTarget)
                .contentShape(Rectangle())
                .accessibilityLabel("From Unit")

                Button {
                    if convertCategory == .length && safeFromUnit.symbol == "ft" && safeToUnit.symbol != "ft" {
                        let trimmed = fromValueText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let feetValue = UnitExpressionParser.parseFeetAndInches(trimmed),
                           feetValue.isFinite {
                            fromValueText = formatEditableNumericValue(feetValue)
                        }
                    }
                    let previousFrom = fromUnitIndex
                    fromUnitIndex = toUnitIndex
                    toUnitIndex = previousFrom
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: touchComfortEnabled ? 12.5 : 11, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .touchHitTarget()
                .disabled(fromUnitIndex == toUnitIndex)
                .help("Swap Units")
                .accessibilityLabel("Swap Units")

                Picker("To", selection: $toUnitIndex) {
                    quickConvertUnitPickerOptions(indexedUnits: indexedUnits)
                }
                .labelsHidden()
                .controlSize(touchComfortEnabled ? .large : .regular)
                .frame(minHeight: touchMetrics.minHitTarget)
                .contentShape(Rectangle())
                .accessibilityLabel("To Unit")
            }
        }
    }

    @ViewBuilder
    private func quickConvertUnitPickerOptions(
        indexedUnits: [(offset: Int, element: NamedDimension)]
    ) -> some View {
        let primaryCount = convertCategory == .digitalStorage
            ? min(convertCategory.units(mode: digitalStorageMode).count, indexedUnits.count)
            : 0

        if convertCategory == .digitalStorage, primaryCount > 0, primaryCount < indexedUnits.count {
            let primaryTitle = digitalStorageMode.rawValue
            let alternateTitle = (digitalStorageMode == .siDecimal
                ? DigitalStorageMode.binaryIEC
                : DigitalStorageMode.siDecimal).rawValue
            let primarySlice = Array(indexedUnits.prefix(primaryCount))
            let alternateSlice = Array(indexedUnits.dropFirst(primaryCount))

            Section(primaryTitle) {
                ForEach(primarySlice, id: \.offset) { index, unit in
                    Text(unit.name).tag(index)
                }
            }

            Section(alternateTitle) {
                ForEach(alternateSlice, id: \.offset) { index, unit in
                    Text(unit.name).tag(index)
                }
            }
        } else {
            ForEach(indexedUnits, id: \.offset) { index, unit in
                Text(unit.name).tag(index)
            }
        }
    }

    private func quickConvertResultHeader(resolved: QuickConvertResolution?) -> some View {
        let activeBadgeMatch = resolved?.smartQueryMatch
        let badgeText = activeBadgeMatch.map { "Smart Query • \($0.category.rawValue)" }
        let applyHelpText: String = {
            guard let match = activeBadgeMatch else { return "" }
            return match.toUnit == nil
                ? "Jump pickers to \(match.fromUnit.name)"
                : "Apply smart query to pickers"
        }()

        return HStack(spacing: 6) {
            Text("Result")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            if let match = activeBadgeMatch, let badgeText {
                Text(badgeText)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button("Apply") {
                    applySmartQuery(match)
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .regular : .small)
                .frame(minHeight: touchComfortEnabled ? touchMetrics.chipMinSize : 24)
                .contentShape(Rectangle())
                .help(applyHelpText)
            } else {
                Spacer()
            }
        }
    }

    private func quickConvertResultCard(
        resolved: QuickConvertResolution?,
        formattedResult: String
    ) -> some View {
        let targetSymbol = resolved?.toUnit.symbol ?? safeToUnit.symbol
        let compound = activeCompoundReadout(for: resolved)
        let belowAbsoluteZero = isTemperatureBelowAbsoluteZero(for: resolved)

        return VStack(alignment: .leading, spacing: 6) {
            quickConvertResultHeader(resolved: resolved)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(formattedResult)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .textSelection(.enabled)

                Text(targetSymbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()
            }

            if let compound {
                HStack(spacing: 5) {
                    Text(compound.label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.tertiary)
                    Text(compound.formatted)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .textSelection(.enabled)
                }
            }

            if belowAbsoluteZero {
                Label("Below absolute zero", systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.orange)
            }
        }
        .padding(touchComfortEnabled ? 14 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AdaptiveCardBackground(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AdaptiveBorderColor(), lineWidth: 1)
        )
    }

    private func quickConvertActionRow(
        resolved: QuickConvertResolution?,
        formattedResult: String
    ) -> some View {
        let trimmedResult = formattedResult.trimmingCharacters(in: .whitespacesAndNewlines)
        let isCopyDisabled = (resolved == nil || trimmedResult.isEmpty || formattedResult == "—")
        let isSaveDisabled = (resolved == nil)
        let targetSymbol = resolved?.toUnit.symbol ?? safeToUnit.symbol

        return HStack(spacing: touchMetrics.controlSpacing) {
            Button {
                let copyValue = targetSymbol.isEmpty ? formattedResult : "\(formattedResult) \(targetSymbol)"
                if PasteboardHelper.copy(text: copyValue) {
                    showCopyFeedback("Copied!")
                } else {
                    showCopyFeedback("Couldn't copy", isError: true)
                }
            } label: {
                Label("Copy Result", systemImage: "doc.on.doc")
                    .font(.system(size: touchComfortEnabled ? 13 : 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .frame(minHeight: touchMetrics.minHitTarget)
            .contentShape(Rectangle())
            .disabled(isCopyDisabled)

            Button {
                saveCurrentConversionToHistory()
            } label: {
                Label("Save", systemImage: "bookmark")
                    .font(.system(size: touchComfortEnabled ? 13 : 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .frame(minHeight: touchMetrics.minHitTarget)
            .contentShape(Rectangle())
            .disabled(isSaveDisabled)
        }
    }

    private func reloadPinnedPairs() {
        do {
            pinnedPairs = try HistoryStorageService.shared.loadFavoritesThrowing()
        } catch {
            // Preserve existing pinnedPairs on transient read failure.
        }
    }

    private func reloadConverterPreferences() {
        do {
            let prefs = try HistoryStorageService.shared.loadPreferencesThrowing()
            preferredDecimalPrecision = UnitConverterPreferences.sanitizedDecimalPrecision(prefs.decimalPrecision)
            preferredTypographyBasePx = UnitConverterPreferences.sanitizedTypographyBasePx(prefs.typographyBasePx)
        } catch {
            // Preserve existing preferences on transient read failure.
        }
    }

    private func isPinnedPairActive(
        _ pair: PinnedConversionPair,
        activeSmartQueryMatch: UnitQueryMatch?
    ) -> Bool {
        guard activeSmartQueryMatch == nil,
              pair.categoryRawValue == convertCategory.rawValue,
              pair.fromUnitID == safeFromUnit.id,
              pair.toUnitID == safeToUnit.id else {
            return false
        }
        if convertCategory == .digitalStorage {
            return pair.storageModeRawValue == digitalStorageMode.rawValue
        }
        return true
    }

    private func applyPinnedPair(_ pair: PinnedConversionPair) {
        guard let category = ConversionCategory(rawValue: pair.categoryRawValue) else {
            return
        }

        let resolvedStorageMode: DigitalStorageMode
        if category == .digitalStorage {
            resolvedStorageMode = DigitalStorageMode(rawValue: pair.storageModeRawValue) ?? digitalStorageMode
        } else {
            resolvedStorageMode = digitalStorageMode
        }

        let units = category.crossStandardUnits(primaryMode: resolvedStorageMode)
        guard !units.isEmpty else { return }

        let resolvedFromIndex =
            units.firstIndex(where: { $0.id == pair.fromUnitID })
            ?? category.unitIndex(
                matchingStoredName: pair.fromUnitName,
                mode: resolvedStorageMode,
                includeCrossStandard: true
            )
            ?? 0

        let fallbackToIndex = resolvedFromIndex == 0 ? (units.count > 1 ? 1 : 0) : 0
        let resolvedToIndex =
            units.firstIndex(where: { $0.id == pair.toUnitID })
            ?? category.unitIndex(
                matchingStoredName: pair.toUnitName,
                mode: resolvedStorageMode,
                includeCrossStandard: true
            )
            ?? fallbackToIndex

        let clampedFrom = min(max(resolvedFromIndex, 0), units.count - 1)
        let clampedTo = min(max(resolvedToIndex, 0), units.count - 1)

        let existingSmartMatch = smartQueryMatch

        convertCategory = category
        if category == .digitalStorage {
            digitalStorageMode = resolvedStorageMode
        }
        fromUnitIndex = clampedFrom
        toUnitIndex = clampedTo

        // Replace an active natural query with its numeric portion so the selected pinned pair takes effect immediately.
        if let match = existingSmartMatch {
            let trimmedRaw = match.rawValueExpression.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedRaw.isEmpty,
               (UnitExpressionParser.parseValue(trimmedRaw) != nil
                || (category == .length && units[clampedFrom].symbol == "ft")) {
                fromValueText = trimmedRaw
            } else {
                fromValueText = formatEditableNumericValue(match.value)
            }
        }
    }

    private func applySmartQueryIfMatched() {
        guard let match = smartQueryMatch else { return }
        applySmartQuery(match)
    }

    private func applySmartQuery(_ match: UnitQueryMatch) {
        let targetCategory = match.category
        let targetStorageMode = (targetCategory == .digitalStorage) ? match.storageMode : digitalStorageMode
        let targetUnits = targetCategory.crossStandardUnits(primaryMode: targetStorageMode)
        guard !targetUnits.isEmpty else { return }

        let resolvedFromIndex =
            targetUnits.firstIndex(where: { $0.id == match.fromUnit.id })
            ?? targetCategory.unitIndex(
                matchingStoredName: match.fromUnit.name,
                mode: targetStorageMode,
                includeCrossStandard: true
            )
            ?? 0

        let resolvedToIndex: Int
        if let toUnit = match.toUnit,
           let matchedToIndex = targetUnits.firstIndex(where: { $0.id == toUnit.id })
            ?? targetCategory.unitIndex(
                matchingStoredName: toUnit.name,
                mode: targetStorageMode,
                includeCrossStandard: true
            ) {
            resolvedToIndex = matchedToIndex
        } else if targetCategory == convertCategory,
                  let preservedTargetIndex = targetUnits.firstIndex(where: { $0.id == safeToUnit.id }),
                  preservedTargetIndex != resolvedFromIndex {
            resolvedToIndex = preservedTargetIndex
        } else {
            resolvedToIndex = resolvedFromIndex == 0 ? (targetUnits.count > 1 ? 1 : 0) : 0
        }

        convertCategory = targetCategory
        if targetCategory == .digitalStorage {
            digitalStorageMode = targetStorageMode
        }
        fromUnitIndex = min(max(resolvedFromIndex, 0), targetUnits.count - 1)
        toUnitIndex = min(max(resolvedToIndex, 0), targetUnits.count - 1)

        let trimmedRaw = match.rawValueExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRaw.isEmpty {
            if targetCategory == .length && targetUnits[fromUnitIndex].symbol == "ft",
               trimmedRaw.contains(where: \.isLetter),
               let canonicalQuote = UnitExpressionParser.canonicalFeetAndInchesQuoteString(trimmedRaw) {
                fromValueText = canonicalQuote
            } else {
                fromValueText = trimmedRaw
            }
        } else {
            fromValueText = formatEditableNumericValue(match.value)
        }
    }

    private func saveCurrentConversionToHistory() {
        guard let resolved = activeConversionResolution else { return }

        let rawEnteredFrom: String
        if let match = resolved.smartQueryMatch {
            rawEnteredFrom = match.rawValueExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            rawEnteredFrom = fromValueText.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let normalizedEnteredFrom: String
        if resolved.category == .length && resolved.fromUnit.symbol == "ft",
           rawEnteredFrom.contains(where: \.isLetter),
           let canonicalQuote = UnitExpressionParser.canonicalFeetAndInchesQuoteString(rawEnteredFrom) {
            normalizedEnteredFrom = canonicalQuote
        } else {
            normalizedEnteredFrom = rawEnteredFrom
        }
        let formattedFrom = (!normalizedEnteredFrom.isEmpty && resolved.inputValue.isFinite)
            ? normalizedEnteredFrom
            : formatNumericValue(resolved.inputValue)
        let formattedTo = formatNumericValue(resolved.convertedValue)
        let newRecord = ConversionRecord(
            category: resolved.category.rawValue,
            fromValue: formattedFrom,
            fromUnit: resolved.fromUnit.name,
            toValue: formattedTo,
            toUnit: resolved.toUnit.name,
            timestamp: Date(),
            fromUnitID: resolved.fromUnit.id,
            toUnitID: resolved.toUnit.id,
            storageModeRawValue: resolved.category == .digitalStorage ? resolved.storageMode.rawValue : nil
        )

        do {
            let result = try HistoryStorageService.shared.appendHistoryRecordThrowing(newRecord)
            showCopyFeedback(result.didInsert ? "Saved!" : "Already saved!")
        } catch {
            showCopyFeedback("Couldn't save", isError: true)
        }
    }

    private func formatNumericValue(_ rawValue: Double) -> String {
        UnitConversionService.shared.formatValue(rawValue, decimalPrecision: preferredDecimalPrecision)
    }

    private func formatEditableNumericValue(_ rawValue: Double) -> String {
        guard rawValue.isFinite else { return "" }

        let cleaned = UnitConversionService.shared.cleanFloatingPointNoise(rawValue)
        let value = (cleaned == 0.0) ? 0.0 : cleaned

        if abs(value) >= 1e12 || (abs(value) > 0 && abs(value) < 1e-6) {
            let raw = String(format: "%.8e", locale: Self.posixLocale, value).lowercased()
            guard let eIndex = raw.firstIndex(of: "e") else { return raw }
            var mantissa = String(raw[..<eIndex])
            let exponent = raw[raw.index(after: eIndex)...]
            if mantissa.contains(".") {
                while mantissa.hasSuffix("0") {
                    mantissa.removeLast()
                }
                if mantissa.hasSuffix(".") {
                    mantissa.removeLast()
                }
            }
            return "\(mantissa)e\(exponent)"
        }

        let formatted = Self.editableNumberFormatter.string(from: NSNumber(value: value)) ?? String(value)
        if formatted.hasSuffix(".0") {
            return String(formatted.dropLast(2))
        }
        return formatted
    }

    // MARK: - Mode 2: Quick QR

    private var quickQRView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                TextField("Enter URL or text...", text: $qrInputText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onChange(of: qrInputText) { _, newValue in
                        let clamped = Self.clampQuickQRInput(newValue)
                        if clamped != newValue {
                            qrInputText = clamped
                            return
                        }
                        guard selectedTab == .qr else { return }
                        regenerateQRCode(debounced: true)
                    }

                if !qrInputText.isEmpty {
                    Button {
                        qrInputText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Clear Input")
                    .accessibilityLabel("Clear Input")
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(AdaptiveCardBackground())
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AdaptiveBorderColor(), lineWidth: 1)
                    )

                if let image = qrImage {
                    Image(nsImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("Generated QR code")
                        .padding(10)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(12)
                } else if let error = qrErrorMessage {
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 20))
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(16)
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "qrcode")
                            .font(.system(size: 26))
                            .foregroundStyle(.tertiary)
                        Text("Enter text or paste from clipboard")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 8) {
                Button {
                    guard let string = NSPasteboard.general.string(forType: .string), !string.isEmpty else {
                        showCopyFeedback("Clipboard empty", isError: true)
                        return
                    }
                    qrInputText = Self.clampQuickQRInput(string)
                } label: {
                    Label("Paste from Clipboard", systemImage: "doc.on.clipboard")
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    guard let image = qrImage else { return }
                    if PasteboardHelper.copy(image: image) {
                        showCopyFeedback("Copied QR!")
                    } else {
                        showCopyFeedback("Couldn't copy", isError: true)
                    }
                } label: {
                    Label("Copy QR Image", systemImage: "doc.on.doc")
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(qrImage == nil)
            }
        }
    }

    // MARK: - Mode 3: Quick Dev

    private var quickDevView: some View {
        let isDevActionDisabled = devOperationTask != nil
            || (!Self.exceedsQuickDevLimit(devInputText)
                && devInputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Picker("Dev Tool", selection: $devMode) {
                    ForEach(QuickDevMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityLabel("Developer Tool Mode")
                .onChange(of: devMode) { _, _ in
                    cancelPendingDevOperation()
                    devErrorMessage = nil
                    devOutputText = ""
                }

                Button {
                    guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
                        showCopyFeedback("Clipboard empty", isError: true)
                        return
                    }
                    if Self.exceedsQuickDevLimit(text) {
                        cancelPendingDevOperation()
                        devOutputText = ""
                        devErrorMessage = "Clipboard exceeds Quick Access limit (100 KB). Open Full Window for large files."
                        showCopyFeedback("Too large for Quick Access", isError: true)
                        return
                    }
                    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        showCopyFeedback("Clipboard empty", isError: true)
                        return
                    }
                    cancelPendingDevOperation()
                    devInputText = text
                    devErrorMessage = nil
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11))
                }
                .buttonStyle(.bordered)
                .help("Paste from Clipboard")
                .accessibilityLabel("Paste from Clipboard")

                Button {
                    cancelPendingDevOperation()
                    devInputText = ""
                    devOutputText = ""
                    devErrorMessage = nil
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(.bordered)
                .help("Clear")
                .accessibilityLabel("Clear")
            }

            TextEditor(text: $devInputText)
                .font(.system(size: 11, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 82)
                .background(AdaptiveCardBackground(), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(AdaptiveBorderColor(), lineWidth: 1)
                )

            HStack(spacing: 8) {
                switch devMode {
                case .json:
                    Button {
                        runQuickJSON(minify: false)
                    } label: {
                        Label("Format", systemImage: "wand.and.rays")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDevActionDisabled)

                    Button {
                        runQuickJSON(minify: true)
                    } label: {
                        Label("Minify", systemImage: "scissors")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDevActionDisabled)

                case .base64:
                    Button {
                        runQuickBase64(decode: false)
                    } label: {
                        Label("Encode", systemImage: "lock.doc")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDevActionDisabled)

                    Button {
                        runQuickBase64(decode: true)
                    } label: {
                        Label("Decode", systemImage: "lock.open.doc")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDevActionDisabled)

                case .url:
                    Button {
                        runQuickURL(decode: false)
                    } label: {
                        Label("Encode", systemImage: "link")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDevActionDisabled)

                    Button {
                        runQuickURL(decode: true)
                    } label: {
                        Label("Decode", systemImage: "link.badge.plus")
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(isDevActionDisabled)
                }
            }

            ScrollView {
                if let error = devErrorMessage {
                    Text(error)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                } else if devOutputText.isEmpty {
                    Text("Output will appear here")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(devOutputText)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AdaptiveCardBackground(), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AdaptiveBorderColor(), lineWidth: 1)
            )

            Button {
                if PasteboardHelper.copy(text: devOutputText) {
                    showCopyFeedback("Copied!")
                } else {
                    showCopyFeedback("Couldn't copy", isError: true)
                }
            } label: {
                Label("Copy Output", systemImage: "doc.on.doc")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(devOutputText.isEmpty)
        }
    }

    // MARK: - Actions

    private func regenerateQRCodeIfNeeded() {
        guard selectedTab == .qr else { return }
        if lastRenderedQRInput == qrInputText {
            let trimmed = qrInputText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || qrImage != nil || qrErrorMessage != nil {
                return
            }
        }
        regenerateQRCode(debounced: false)
    }

    private func regenerateQRCode(debounced: Bool = false) {
        qrRenderTask?.cancel()
        qrRenderTask = nil

        qrGenerationCounter &+= 1
        let currentGeneration = qrGenerationCounter
        let inputSnapshot = qrInputText

        let trimmed = inputSnapshot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            qrImage = nil
            qrErrorMessage = nil
            lastRenderedQRInput = inputSnapshot
            return
        }

        let capacity = QRCodeService.byteCapacity(for: .medium, hasLogo: false)
        guard inputSnapshot.utf8.count <= capacity else {
            qrImage = nil
            qrErrorMessage = "Input exceeds QR capacity (\(capacity) bytes)"
            lastRenderedQRInput = inputSnapshot
            return
        }

        guard let job = QRCodeService.shared.prepareRenderJob(
            payload: inputSnapshot,
            correctionLevel: .medium,
            foregroundColor: .black,
            backgroundColor: .white,
            dimension: 512,
            margin: 2,
            logo: nil
        ) else {
            qrImage = nil
            qrErrorMessage = "Unable to generate QR code for current input"
            lastRenderedQRInput = inputSnapshot
            return
        }

        qrErrorMessage = nil

        qrRenderTask = Task { @MainActor in
            if debounced {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled,
                      selectedTab == .qr,
                      qrGenerationCounter == currentGeneration else { return }
            }

            let workerTask = Task.detached(priority: .userInitiated) { () -> CGImage? in
                guard !Task.isCancelled else { return nil }
                let matrix = QRCodeService.extractPDFQRMatrix(
                    payload: job.payload,
                    correctionLevel: job.correctionLevel,
                    hasCenterMark: job.centerMark != nil,
                    autoBoostErrorCorrection: job.autoBoostErrorCorrection
                )
                guard !Task.isCancelled, !matrix.isEmpty else { return nil }
                return QRCodeService.renderCGImageCore(
                    matrix: matrix,
                    foregroundRGBA: job.foregroundRGBA,
                    backgroundRGBA: job.backgroundRGBA,
                    gradientEndRGBA: job.gradientEndRGBA,
                    captionRGBA: job.captionRGBA,
                    pixelDimension: job.pixelDimension,
                    margin: job.margin,
                    centerMark: job.centerMark,
                    caption: job.caption,
                    style: job.style,
                    geometry: job.geometry
                )
            }

            let cgImage = await withTaskCancellationHandler {
                await workerTask.value
            } onCancel: {
                workerTask.cancel()
            }

            guard !Task.isCancelled,
                  selectedTab == .qr,
                  qrGenerationCounter == currentGeneration else { return }

            lastRenderedQRInput = inputSnapshot
            if let cgImage {
                qrImage = NSImage(
                    cgImage: cgImage,
                    size: NSSize(width: cgImage.width, height: cgImage.height)
                )
                qrErrorMessage = nil
            } else {
                qrImage = nil
                qrErrorMessage = "Unable to generate QR code for current input"
            }
            qrRenderTask = nil
        }
    }

    private func cancelPendingDevOperation() {
        devOperationTask?.cancel()
        devOperationTask = nil
        devGenerationCounter &+= 1
    }

    private func runQuickJSON(minify: Bool) {
        cancelPendingDevOperation()
        let generation = devGenerationCounter
        let expectedMode = devMode
        let input = devInputText

        if Self.exceedsQuickDevLimit(input) {
            devOutputText = ""
            devErrorMessage = "Input exceeds Quick Access limit (100 KB). Open Full Window for large files."
            return
        }

        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            devOutputText = ""
            devErrorMessage = "Enter JSON input first."
            return
        }

        let service = DeveloperToolService.shared
        devOperationTask = Task { @MainActor in
            let workerTask = Task.detached(priority: .userInitiated) { () -> Result<String, Error> in
                do {
                    try Task.checkCancellation()
                    let output = minify ? try service.minifyJSON(input) : try service.formatJSON(input)
                    try Task.checkCancellation()
                    return .success(output)
                } catch {
                    return .failure(error)
                }
            }

            let result = await withTaskCancellationHandler {
                await workerTask.value
            } onCancel: {
                workerTask.cancel()
            }

            guard !Task.isCancelled,
                  devGenerationCounter == generation,
                  devMode == expectedMode else {
                return
            }

            switch result {
            case .success(let output):
                devOutputText = output
                devErrorMessage = nil
            case .failure(let error):
                if error is CancellationError { return }
                devOutputText = ""
                devErrorMessage = error.localizedDescription
            }
            devOperationTask = nil
        }
    }

    private func runQuickBase64(decode: Bool) {
        cancelPendingDevOperation()
        let generation = devGenerationCounter
        let expectedMode = devMode
        let input = devInputText

        if Self.exceedsQuickDevLimit(input) {
            devOutputText = ""
            devErrorMessage = "Input exceeds Quick Access limit (100 KB). Open Full Window for large files."
            return
        }

        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            devOutputText = ""
            devErrorMessage = "Enter text input first."
            return
        }

        let service = DeveloperToolService.shared
        devOperationTask = Task { @MainActor in
            let workerTask = Task.detached(priority: .userInitiated) { () -> String? in
                guard !Task.isCancelled else { return nil }
                let output = decode ? service.decodeBase64(input) : service.encodeBase64(input)
                guard !Task.isCancelled else { return nil }
                return output
            }

            let output = await withTaskCancellationHandler {
                await workerTask.value
            } onCancel: {
                workerTask.cancel()
            }

            guard !Task.isCancelled,
                  devGenerationCounter == generation,
                  devMode == expectedMode else {
                return
            }

            if let output {
                devOutputText = output
                devErrorMessage = nil
            } else {
                devOutputText = ""
                devErrorMessage = decode
                    ? "Invalid Base64 string."
                    : "Unable to encode input as Base64."
            }
            devOperationTask = nil
        }
    }

    private func runQuickURL(decode: Bool) {
        cancelPendingDevOperation()
        let generation = devGenerationCounter
        let expectedMode = devMode
        let input = devInputText

        if Self.exceedsQuickDevLimit(input) {
            devOutputText = ""
            devErrorMessage = "Input exceeds Quick Access limit (100 KB). Open Full Window for large files."
            return
        }

        guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            devOutputText = ""
            devErrorMessage = "Enter URL or text input first."
            return
        }

        let service = DeveloperToolService.shared
        devOperationTask = Task { @MainActor in
            let workerTask = Task.detached(priority: .userInitiated) { () -> String? in
                guard !Task.isCancelled else { return nil }
                let output = decode ? service.urlDecode(input) : service.urlEncode(input, mode: .full)
                guard !Task.isCancelled else { return nil }
                return output
            }

            let output = await withTaskCancellationHandler {
                await workerTask.value
            } onCancel: {
                workerTask.cancel()
            }

            guard !Task.isCancelled,
                  devGenerationCounter == generation,
                  devMode == expectedMode else {
                return
            }

            if let output {
                devOutputText = output
                devErrorMessage = nil
            } else {
                devOutputText = ""
                devErrorMessage = decode
                    ? "Invalid percent-encoded URL string."
                    : "Unable to URL-encode input."
            }
            devOperationTask = nil
        }
    }

    private func showCopyFeedback(_ message: String, isError: Bool = false) {
        copyFeedbackTask?.cancel()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
            copyFeedbackText = message
            copyFeedbackIsError = isError
        }
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                copyFeedbackText = nil
                copyFeedbackIsError = false
            }
            copyFeedbackTask = nil
        }
    }

    private func openFullWindow() {
        let targetTool = selectedTab.toolSection
        NSApp.activate(ignoringOtherApps: true)

        if let existingMainWindow = MainWindowRegistry.frontmostMainWindow() {
            if existingMainWindow.isMiniaturized {
                existingMainWindow.deminiaturize(nil)
            }
            existingMainWindow.makeKeyAndOrderFront(nil)
            NotificationCenter.default.post(
                name: PocketKitNavigation.navigateToToolNotification,
                object: existingMainWindow,
                userInfo: [PocketKitNavigation.toolUserInfoKey: targetTool]
            )
        } else {
            PendingWindowNavigationStore.enqueue(tool: targetTool)
            openWindow(id: PocketKitNavigation.mainWindowID)
        }

        dismiss()
    }
}

#Preview {
    MenuBarQuickAccessView()
}
