//
//  UnitConverterView+SmartBar.swift
//  UnitPin
//

import AppKit
import SwiftUI

@MainActor
private enum UnitSmartBarFormatters {
    static let smartSourceFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 8
        return formatter
    }()
}

struct UnitConverterSmartBarSection<FavoritesPopover: View, HistoryPopover: View, GuidePopover: View>: View {
    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    @Bindable var viewModel: UnitConverterViewModel
    var smartBarFocus: FocusState<Bool>.Binding
    @Binding var isFavoritesPresented: Bool
    @Binding var isHistoryPresented: Bool
    @Binding var isGuidePresented: Bool
    let onApplySmartQuery: () -> Void
    let onCopySmartResult: (String) -> Void
    let onSelectSearchResult: (UnitSearchResult) -> Void
    let onUndo: (() -> Void)?
    let onRedo: (() -> Void)?
    @ViewBuilder let favoritesPopover: () -> FavoritesPopover
    @ViewBuilder let historyPopover: () -> HistoryPopover
    @ViewBuilder let guidePopover: () -> GuidePopover

    @MainActor
    init(
        viewModel: UnitConverterViewModel,
        smartBarFocus: FocusState<Bool>.Binding,
        isFavoritesPresented: Binding<Bool>,
        isHistoryPresented: Binding<Bool>,
        isGuidePresented: Binding<Bool>,
        onApplySmartQuery: @escaping () -> Void,
        onCopySmartResult: @escaping (String) -> Void,
        onSelectSearchResult: @escaping (UnitSearchResult) -> Void,
        onUndo: (() -> Void)? = nil,
        onRedo: (() -> Void)? = nil,
        @ViewBuilder favoritesPopover: @escaping () -> FavoritesPopover,
        @ViewBuilder historyPopover: @escaping () -> HistoryPopover,
        @ViewBuilder guidePopover: @escaping () -> GuidePopover
    ) {
        self._viewModel = Bindable(wrappedValue: viewModel)
        self.smartBarFocus = smartBarFocus
        self._isFavoritesPresented = isFavoritesPresented
        self._isHistoryPresented = isHistoryPresented
        self._isGuidePresented = isGuidePresented
        self.onApplySmartQuery = onApplySmartQuery
        self.onCopySmartResult = onCopySmartResult
        self.onSelectSearchResult = onSelectSearchResult
        self.onUndo = onUndo
        self.onRedo = onRedo
        self.favoritesPopover = favoritesPopover
        self.historyPopover = historyPopover
        self.guidePopover = guidePopover
    }

    nonisolated static func sanitizeSmartQueryInput(
        _ raw: String,
        maxLength: Int = UnitQueryParser.maxQueryLength
    ) -> String {
        guard maxLength > 0, !raw.isEmpty else { return "" }

        var result = ""
        result.reserveCapacity(min(raw.utf8.count, maxLength))
        var emittedCount = 0

        for character in raw {
            if emittedCount >= maxLength {
                break
            }

            if character == "\r\n"
                || character == "\n"
                || character == "\r"
                || character == "\u{2028}"
                || character == "\u{2029}" {
                result.append(" ")
                emittedCount += 1
                continue
            }

            let scalars = character.unicodeScalars
            if scalars.count == 1, let scalar = scalars.first {
                if scalar.value <= 0x1F || scalar.value == 0x7F {
                    continue
                }
                result.append(character)
                emittedCount += 1
            } else {
                var filtered = String.UnicodeScalarView()
                for scalar in scalars where !(scalar.value <= 0x1F || scalar.value == 0x7F) {
                    filtered.append(scalar)
                }
                if !filtered.isEmpty {
                    result.append(contentsOf: String(filtered))
                    emittedCount += 1
                }
            }
        }

        return result
    }

    var body: some View {
        let trimmedQuery = viewModel.smartQueryText.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 8) {
            topActionBar

            if !trimmedQuery.isEmpty {
                liveSuggestionsCard(trimmedQuery: trimmedQuery)
                    .frame(maxWidth: 560, alignment: .leading)
            }
        }
        .onChange(of: viewModel.smartQueryText) { _, newValue in
            let sanitized = Self.sanitizeSmartQueryInput(newValue)
            if sanitized != newValue {
                viewModel.smartQueryText = sanitized
            }
        }
    }

    // MARK: - Single-Row Top Bar

    private var topActionBar: some View {
        HStack(alignment: .center, spacing: 12) {
            smartQueryInputBar
                .frame(minWidth: 220, maxWidth: 560, alignment: .leading)

            Spacer(minLength: 16)

            toolbarActions
                .fixedSize()
        }
    }

    private var toolbarActions: some View {
        HStack(spacing: touchComfortEnabled ? touchMetrics.controlSpacing : 6) {
            Button {
                if let onUndo {
                    onUndo()
                } else {
                    viewModel.undo()
                }
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .touchToolbarButton()
            .disabled(!viewModel.canUndo)
            .help("Undo (⌘Z)")
            .accessibilityLabel("Undo")

            Button {
                if let onRedo {
                    onRedo()
                } else {
                    viewModel.redo()
                }
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .touchToolbarButton()
            .disabled(!viewModel.canRedo)
            .help("Redo (⇧⌘Z)")
            .accessibilityLabel("Redo")

            Divider()
                .frame(height: touchComfortEnabled ? 22 : 18)
                .padding(.horizontal, 2)

            Button {
                isFavoritesPresented.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: viewModel.pinnedPairs.isEmpty ? "star" : "star.fill")
                        .foregroundStyle(viewModel.pinnedPairs.isEmpty ? Color.secondary : Color.orange)
                    if !viewModel.pinnedPairs.isEmpty {
                        Text("\(viewModel.pinnedPairs.count)")
                            .font(UnitPinTypography.monoMeta)
                            .monospacedDigit()
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .touchToolbarButton()
            .help("Pinned Pairs")
            .accessibilityLabel("Pinned Pairs")
            .accessibilityValue(viewModel.pinnedPairs.isEmpty ? "" : "\(viewModel.pinnedPairs.count)")
            .popover(isPresented: $isFavoritesPresented, arrowEdge: .bottom) {
                favoritesPopover()
            }

            Button {
                isHistoryPresented.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock.arrow.circlepath")
                    if !viewModel.history.isEmpty {
                        Text("\(viewModel.history.count)")
                            .font(UnitPinTypography.monoMeta)
                            .monospacedDigit()
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .touchToolbarButton()
            .help("Conversion History")
            .accessibilityLabel("Conversion History")
            .accessibilityValue(viewModel.history.isEmpty ? "" : "\(viewModel.history.count)")
            .popover(isPresented: $isHistoryPresented, arrowEdge: .bottom) {
                historyPopover()
            }

            Button {
                isGuidePresented = true
            } label: {
                Image(systemName: "questionmark.circle")
            }
            .buttonStyle(.bordered)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .touchToolbarButton()
            .help("Unit Converter Guide")
            .accessibilityLabel("Unit Converter Guide")
            .sheet(isPresented: $isGuidePresented) {
                guidePopover()
            }
        }
    }

    // MARK: - Smart Quick Bar

    private var smartQueryInputBar: some View {
        let isFocused = smartBarFocus.wrappedValue

        return HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isFocused ? Color.accentColor : Color.secondary)

            TextField(
                "Quick convert (e.g. 180 cm to ft) or search units...",
                text: $viewModel.smartQueryText
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5, weight: .regular))
            .focused(smartBarFocus)
            .onSubmit {
                if viewModel.smartQueryMatch != nil {
                    onApplySmartQuery()
                } else if let firstResult = viewModel.crossCategorySearchResults.first {
                    onSelectSearchResult(firstResult)
                } else {
                    onApplySmartQuery()
                }
            }

            if viewModel.smartQueryText.isEmpty {
                Text("⌘K")
                    .font(UnitPinTypography.monoMeta)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(
                        Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(Color.primary.opacity(0.10), lineWidth: 0.75)
                    )
            } else {
                Button {
                    viewModel.clearSmartQuery()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: touchComfortEnabled ? 15.5 : 14))
                        .foregroundStyle(.secondary)
                        .touchHitTarget()
                }
                .buttonStyle(.plain)
                .help("Clear quick search")
                .accessibilityLabel("Clear quick search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, viewModel.smartQueryText.isEmpty ? 14 : 4)
        .padding(.vertical, touchComfortEnabled ? 2 : 1)
        .frame(minHeight: touchComfortEnabled ? touchMetrics.minHitTarget : 38)
        .background(
            Color(nsColor: .textBackgroundColor),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(
                    isFocused ? AnyShapeStyle(Color.accentColor.opacity(0.85)) : AnyShapeStyle(AdaptiveBorderColor()),
                    lineWidth: isFocused ? 1.5 : 1
                )
        )
    }

    // MARK: - Live Inline Suggestions Card

    private func liveSuggestionsCard(trimmedQuery: String) -> some View {
        let match = viewModel.smartQueryMatch
        let searchResults = Array(viewModel.crossCategorySearchResults.prefix(6))

        return VStack(alignment: .leading, spacing: touchComfortEnabled ? touchMetrics.controlSpacing : 8) {
            if let match {
                smartMatchStrip(for: match)
            }

            if match != nil && !searchResults.isEmpty {
                Divider()
            }

            if !searchResults.isEmpty {
                VStack(alignment: .leading, spacing: touchComfortEnabled ? 6 : 4) {
                    ForEach(searchResults) { result in
                        UnitSmartSearchRow(result: result) {
                            onSelectSearchResult(result)
                        }
                    }
                }
            }

            if match == nil && searchResults.isEmpty {
                let displayQuery = trimmedQuery.count > 80
                    ? String(trimmedQuery.prefix(80)) + "…"
                    : trimmedQuery

                HStack(spacing: 6) {
                    Image(systemName: "text.magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text("No matching units or conversion query for \"\(displayQuery)\"")
                        .font(UnitPinTypography.helper)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(trimmedQuery)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }
        }
        .padding(touchComfortEnabled ? touchMetrics.cardPadding : 10)
        .background(
            AdaptiveCardBackground(),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AdaptiveBorderColor(), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func smartMatchStrip(for match: UnitQueryMatch) -> some View {
        let formattedSource = formatSmartSourceValue(for: match)
        let isBelowZero = UnitConversionService.shared.isBelowAbsoluteZero(value: match.value, unit: match.fromUnit)
        let formattedTarget: String? = match.convertedValue.map { viewModel.formatValue($0) }

        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                smartMatchHeadline(
                    match: match,
                    formattedSource: formattedSource,
                    formattedTarget: formattedTarget,
                    isBelowZero: isBelowZero,
                    untruncated: true
                )

                Spacer(minLength: 6)

                smartMatchButtons(formattedTarget: formattedTarget, hasTarget: match.toUnit != nil)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    smartMatchHeadline(
                        match: match,
                        formattedSource: formattedSource,
                        formattedTarget: formattedTarget,
                        isBelowZero: isBelowZero,
                        untruncated: false
                    )
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    smartMatchButtons(formattedTarget: formattedTarget, hasTarget: match.toUnit != nil)
                }
            }
        }
        .padding(.horizontal, touchComfortEnabled ? 12 : 10)
        .padding(.vertical, touchComfortEnabled ? 8 : 5)
        .background(
            Color.accentColor.opacity(0.09),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.accentColor.opacity(0.28), lineWidth: 0.75)
        )
    }

    @ViewBuilder
    private func smartMatchHeadline(
        match: UnitQueryMatch,
        formattedSource: String,
        formattedTarget: String?,
        isBelowZero: Bool,
        untruncated: Bool
    ) -> some View {
        Image(systemName: match.category.icon)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color.accentColor)

        if let formattedTarget, let target = match.toUnit {
            Text("\(formattedSource) \(match.fromUnit.symbol)  =  \(formattedTarget) \(target.symbol)")
                .font(UnitPinTypography.controlMedium.weight(.semibold).monospacedDigit())
                .lineLimit(untruncated ? 1 : 2)
                .minimumScaleFactor(0.9)
                .truncationMode(.tail)
                .fixedSize(horizontal: untruncated, vertical: false)

            categoryBadge(match.category.rawValue)
                .fixedSize()
        } else {
            Text("Jump to \(formattedSource) \(match.fromUnit.name) (\(match.category.rawValue))")
                .font(UnitPinTypography.controlMedium.weight(.semibold).monospacedDigit())
                .lineLimit(untruncated ? 1 : 2)
                .minimumScaleFactor(0.9)
                .truncationMode(.tail)
                .fixedSize(horizontal: untruncated, vertical: false)
        }

        if isBelowZero {
            belowAbsoluteZeroBadge
        }
    }

    @ViewBuilder
    private func smartMatchButtons(formattedTarget: String?, hasTarget: Bool) -> some View {
        HStack(spacing: touchMetrics.controlSpacing) {
            if let formattedTarget, hasTarget {
                Button("Copy") {
                    onCopySmartResult(formattedTarget)
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .regular : .small)
                .frame(minHeight: touchMetrics.minHitTarget)
                .contentShape(Rectangle())
                .fixedSize()
            }

            Button("Apply ↵") {
                onApplySmartQuery()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(touchComfortEnabled ? .regular : .small)
            .frame(minHeight: touchMetrics.minHitTarget)
            .contentShape(Rectangle())
            .fixedSize()
        }
    }

    private var belowAbsoluteZeroBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
            Text("Below absolute zero")
                .font(UnitPinTypography.meta.weight(.medium))
        }
        .foregroundStyle(AdaptiveSemanticInk(tone: .orange))
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Color.orange.opacity(0.14), in: Capsule())
        .fixedSize()
    }

    private func formatSmartSourceValue(for match: UnitQueryMatch) -> String {
        let trimmedRaw = match.rawValueExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRaw.isEmpty, !UnitExpressionParser.isExpression(trimmedRaw) {
            return trimmedRaw
        }

        let normalized = match.value == 0.0 ? 0.0 : match.value
        if normalized.isFinite,
           normalized.truncatingRemainder(dividingBy: 1.0) == 0.0,
           abs(normalized) <= 9_007_199_254_740_992.0 {
            return String(Int64(normalized))
        }

        return UnitSmartBarFormatters.smartSourceFormatter.string(from: NSNumber(value: normalized))
            ?? String(normalized)
    }

    private func categoryBadge(_ title: String) -> some View {
        Text(title)
            .font(UnitPinTypography.meta)
            .foregroundStyle(AdaptiveSecondaryText())
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.06), in: Capsule())
    }
}

// MARK: - Search Result Row

private struct UnitSmartSearchRow: View {
    let result: UnitSearchResult
    let onSelect: () -> Void

    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled
    @State private var isHovered: Bool = false

    private var storageStandardTag: String? {
        guard result.category == .digitalStorage else { return nil }
        if result.unit.id.hasSuffix("_si") {
            return "SI"
        }
        if result.unit.id.hasSuffix("_iec") {
            return "IEC"
        }
        return nil
    }

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: result.category.icon)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)

                Text(result.unit.name)
                    .font(UnitPinTypography.control)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(result.unit.symbol)
                    .font(UnitPinTypography.monoMeta)
                    .foregroundStyle(AdaptiveSecondaryText())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )

                Spacer(minLength: 6)

                if let storageStandardTag {
                    Text(storageStandardTag)
                        .font(UnitPinTypography.monoMeta)
                        .foregroundStyle(AdaptiveSecondaryText())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }

                Text(result.category.rawValue)
                    .font(UnitPinTypography.meta)
                    .foregroundStyle(AdaptiveSecondaryText())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .padding(.horizontal, touchComfortEnabled ? 10 : 8)
            .padding(.vertical, touchComfortEnabled ? 8 : 5)
            .frame(maxWidth: .infinity, minHeight: touchMetrics.listRowMinHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
