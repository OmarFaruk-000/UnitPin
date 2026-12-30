//
//  UnitConverterView+CompareMatrix.swift
//  UnitPin
//

import AppKit
import SwiftUI

struct UnitCompareMatrixView: View {
    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    @Bindable var viewModel: UnitConverterViewModel
    let onCopyValue: (String, String) -> Void
    let onSetAsSource: (Int, String) -> Void
    let onSetAsTarget: (Int) -> Void

    private var gridColumns: [GridItem] {
        [
            GridItem(
                .adaptive(minimum: touchComfortEnabled ? 290 : 272, maximum: 380),
                spacing: touchComfortEnabled ? touchMetrics.sectionSpacing : 14
            )
        ]
    }

    private var trimmedSearchText: String {
        viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredItems: [CompareUnitItem] {
        let units = viewModel.currentUnits
        let unitsByID: [String: (index: Int, unit: NamedDimension)] = Dictionary(
            units.enumerated().map { ($0.element.id, ($0.offset, $0.element)) },
            uniquingKeysWith: { first, _ in first }
        )
        var unitsByName: [String: (index: Int, unit: NamedDimension)]?
        let query = trimmedSearchText

        return viewModel.allConversions.compactMap { converted in
            let match: (index: Int, unit: NamedDimension)?
            if let unitID = converted.unitID, let idMatch = unitsByID[unitID] {
                match = idMatch
            } else {
                if unitsByName == nil {
                    unitsByName = Dictionary(
                        units.enumerated().map { ($0.element.name, ($0.offset, $0.element)) },
                        uniquingKeysWith: { first, _ in first }
                    )
                }
                match = unitsByName?[converted.name]
            }

            guard let match else {
                return nil
            }
            if !query.isEmpty {
                guard Self.matchesFilter(match.unit, query: query) else { return nil }
            }
            return CompareUnitItem(
                id: match.unit.id,
                unitIndex: match.index,
                unit: match.unit,
                formattedValue: converted.value,
                isSource: match.index == viewModel.fromUnitIndex,
                isTarget: match.index == viewModel.toUnitIndex
            )
        }
    }

    nonisolated static func matchesFilter(_ unit: NamedDimension, query: String) -> Bool {
        let normalizedQuery = normalizedFilterToken(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !normalizedQuery.isEmpty else {
            return true
        }

        if normalizedFilterToken(unit.name).contains(normalizedQuery) {
            return true
        }
        if normalizedFilterToken(unit.symbol).contains(normalizedQuery) {
            return true
        }
        return unit.aliases.contains { alias in
            normalizedFilterToken(alias).contains(normalizedQuery)
        }
    }

    nonisolated private static func normalizedFilterToken(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "\u{03BC}", with: "\u{00B5}")
            .replacingOccurrences(of: "℃", with: "°c")
            .replacingOccurrences(of: "℉", with: "°f")
            .replacingOccurrences(of: "º", with: "°")
    }

    var body: some View {
        let items = filteredItems

        VStack(alignment: .leading, spacing: touchComfortEnabled ? touchMetrics.sectionSpacing : 12) {
            matrixHeader(count: items.count)

            if items.isEmpty {
                emptyStateCard
            } else {
                LazyVGrid(columns: gridColumns, spacing: touchComfortEnabled ? touchMetrics.sectionSpacing : 14) {
                    ForEach(items) { item in
                        UnitCompareCard(
                            item: item,
                            onCopyValue: onCopyValue,
                            onSetAsSource: onSetAsSource,
                            onSetAsTarget: onSetAsTarget
                        )
                    }
                }
            }
        }
    }

    // MARK: - Matrix Header

    private func matrixHeader(count: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            // Centered filter field with symmetric leading/trailing balance so title & search never overlap.
            HStack(alignment: .center, spacing: 16) {
                headerTitleGroup(count: count)
                    .fixedSize()
                    .frame(maxWidth: .infinity, alignment: .leading)

                filterSearchField
                    .frame(width: 280)

                headerTitleGroup(count: count)
                    .fixedSize()
                    .hidden()
                    .accessibilityHidden(true)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            // Narrow-window fallback: leading title and trailing search field.
            HStack(alignment: .center, spacing: 12) {
                headerTitleGroup(count: count)
                    .fixedSize()

                Spacer(minLength: 8)

                filterSearchField
                    .frame(width: 280)
            }

            // Ultra-narrow fallback: stacked rows.
            VStack(alignment: .leading, spacing: 8) {
                headerTitleGroup(count: count)

                filterSearchField
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func headerTitleGroup(count: Int) -> some View {
        HStack(spacing: 8) {
            Text("Compare All Units")
                .font(UnitPinTypography.sectionTitle)

            Text("\(count)")
                .font(UnitPinTypography.monoMeta)
                .monospacedDigit()
                .foregroundStyle(AdaptiveSecondaryText())
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Color.primary.opacity(0.06), in: Capsule())
        }
    }

    private var filterSearchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Filter units...", text: $viewModel.searchText)
                .textFieldStyle(.plain)
                .font(UnitPinTypography.control)

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: touchComfortEnabled ? 14 : 12.5))
                        .foregroundStyle(.secondary)
                        .touchHitTarget()
                }
                .buttonStyle(.plain)
                .help("Clear unit filter")
                .accessibilityLabel("Clear filter")
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, viewModel.searchText.isEmpty ? 11 : 4)
        .padding(.vertical, touchComfortEnabled ? 2 : 0)
        .frame(minHeight: touchComfortEnabled ? touchMetrics.minHitTarget : 36)
        .background(
            Color(nsColor: .textBackgroundColor),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AdaptiveBorderColor(), lineWidth: 1)
        )
    }

    // MARK: - Empty State

    private var emptyStateCard: some View {
        VStack(spacing: 8) {
            if !trimmedSearchText.isEmpty {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18))
                    .foregroundStyle(.secondary)

                Text("No units match \"\(trimmedSearchText)\"")
                    .font(UnitPinTypography.controlMedium)
                    .foregroundStyle(AdaptiveSecondaryText())

                Button("Clear Filter") {
                    viewModel.searchText = ""
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .regular : .small)
                .frame(minHeight: touchMetrics.minHitTarget)
                .contentShape(Rectangle())
            } else {
                Text("Enter a valid number or expression above to compare all units.")
                    .font(UnitPinTypography.helper)
                    .foregroundStyle(AdaptiveSecondaryText())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .background(
            AdaptiveCardBackground(),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(AdaptiveBorderColor(), lineWidth: 1)
        )
    }
}

private struct CompareUnitItem: Identifiable {
    let id: String
    let unitIndex: Int
    let unit: NamedDimension
    let formattedValue: String
    let isSource: Bool
    let isTarget: Bool
}

private struct UnitCompareCard: View {
    let item: CompareUnitItem
    let onCopyValue: (String, String) -> Void
    let onSetAsSource: (Int, String) -> Void
    let onSetAsTarget: (Int) -> Void

    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled
    @State private var isHovered: Bool = false

    private var isActive: Bool {
        item.isSource || item.isTarget
    }

    private var storageStandardTag: String? {
        if item.unit.id.hasSuffix("_si") {
            return "SI"
        }
        if item.unit.id.hasSuffix("_iec") {
            return "IEC"
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: touchComfortEnabled ? 14 : 12) {
            HStack(alignment: .center, spacing: 6) {
                Text(ConversionRecord.displayUnitName(for: item.unit.name))
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if item.isSource {
                    activeRoleBadge("From")
                }
                if item.isTarget {
                    activeRoleBadge("To")
                }

                if let standardTag = storageStandardTag {
                    Text(standardTag)
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(AdaptiveMutedText())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            Color.primary.opacity(0.045),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                }

                Text(item.unit.symbol)
                    .font(UnitPinTypography.monoMeta)
                    .foregroundStyle(AdaptiveSecondaryText())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Color.primary.opacity(0.06),
                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                    )
            }

            Text(item.formattedValue)
                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

            HStack(spacing: touchComfortEnabled ? touchMetrics.controlSpacing : 8) {
                Button {
                    onCopyValue(item.formattedValue, item.unit.name)
                } label: {
                    Text("Copy")
                        .font(.system(size: touchComfortEnabled ? 13 : 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .touchHitTarget()
                .disabled(item.formattedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Copy \(item.unit.name) value")

                Button {
                    onSetAsSource(item.unitIndex, item.formattedValue)
                } label: {
                    Text("From")
                        .font(.system(size: touchComfortEnabled ? 13 : 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .touchHitTarget()
                .disabled(item.isSource)
                .help("Set \(item.unit.name) as source")

                Button {
                    onSetAsTarget(item.unitIndex)
                } label: {
                    Text("To")
                        .font(.system(size: touchComfortEnabled ? 13 : 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .touchHitTarget()
                .disabled(item.isTarget)
                .help("Set \(item.unit.name) as target")

                Spacer(minLength: 0)
            }
            .touchHoverRevealed(isHovered: isHovered, isSelected: isActive)
        }
        .padding(touchComfortEnabled ? touchMetrics.cardPadding : 16)
        .background(
            AdaptiveCardBackground(),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(
                    isActive ? AnyShapeStyle(Color.accentColor.opacity(0.55)) : AnyShapeStyle(AdaptiveBorderColor()),
                    lineWidth: isActive ? 1.25 : 1
                )
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button("Copy Value", systemImage: "doc.on.doc") {
                onCopyValue(item.formattedValue, item.unit.name)
            }
            .disabled(item.formattedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Divider()

            Button("Set as From Unit", systemImage: "arrow.left.circle") {
                onSetAsSource(item.unitIndex, item.formattedValue)
            }
            .disabled(item.isSource)

            Button("Set as To Unit", systemImage: "arrow.right.circle") {
                onSetAsTarget(item.unitIndex)
            }
            .disabled(item.isTarget)
        }
    }

    private func activeRoleBadge(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.accentColor.opacity(0.12), in: Capsule())
    }
}
