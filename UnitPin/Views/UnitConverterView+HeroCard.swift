//
//  UnitConverterView+HeroCard.swift
//  UnitPin
//

import AppKit
import SwiftUI

struct UnitConverterHeroCard: View {
    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    @Bindable var viewModel: UnitConverterViewModel
    let onCopyValue: (String, String) -> Void
    let onSaveToHistory: () -> Void
    let onTogglePin: () -> Void
    let onInvalidInput: () -> Void
    var onSwapUnits: (() -> Void)? = nil

    @State private var fromText: String = ""
    @State private var lastValidFromText: String = ""
    @State private var toText: String = ""
    @State private var lastValidToText: String = ""
    @State private var isSwapHovered: Bool = false

    private static let standardTypographyBases: [Double] = [12, 14, 16, 18, 20, 24]
    nonisolated private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private var fromAllowsFeetInches: Bool {
        viewModel.selectedCategory == .length && viewModel.fromUnit.symbol == "ft"
    }

    private var toAllowsFeetInches: Bool {
        viewModel.selectedCategory == .length && viewModel.toUnit.symbol == "ft"
    }

    private var precisionBinding: Binding<DecimalPrecisionOption> {
        Binding(
            get: { DecimalPrecisionOption.closest(to: viewModel.decimalPrecision) },
            set: { viewModel.decimalPrecision = $0.rawValue }
        )
    }

    private var typographyBaseOptions: [Double] {
        let current = viewModel.typographyBasePx
        guard current.isFinite, current > 0 else {
            return Self.standardTypographyBases
        }
        if Self.standardTypographyBases.contains(current) {
            return Self.standardTypographyBases
        }
        return (Self.standardTypographyBases + [current]).sorted()
    }

    private var canSaveToHistory: Bool {
        !viewModel.fromValueString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !viewModel.toValueString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: touchComfortEnabled ? max(touchMetrics.sectionSpacing, 20) : 18) {
            headerRow
            bidirectionalSplit

            if viewModel.isBelowAbsoluteZero {
                absoluteZeroWarningBanner
            }

            footerStrip
                .padding(.top, 2)
        }
        .padding(touchComfortEnabled ? max(touchMetrics.cardPadding, 22) : 20)
        .background(
            AdaptiveCardBackground(),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AdaptiveBorderColor(), lineWidth: 1)
        )
        .onAppear {
            syncBuffersFromModel()
        }
        .onChange(of: viewModel.fromValueString) { _, newValue in
            if fromText != newValue {
                lastValidFromText = newValue
                fromText = newValue
            }
        }
        .onChange(of: viewModel.toValueString) { _, newValue in
            if toText != newValue {
                lastValidToText = newValue
                toText = newValue
            }
        }
        .onChange(of: fromText) { _, newValue in
            handleFromTextChange(newValue)
        }
        .onChange(of: toText) { _, newValue in
            handleToTextChange(newValue)
        }
    }

    // MARK: - Card Header Row

    private var headerRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: viewModel.selectedCategory.icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                Text(viewModel.selectedCategory.rawValue)
                    .font(UnitPinTypography.sectionTitle)

                if viewModel.isExpressionInput {
                    Text("Expression")
                        .font(UnitPinTypography.monoMeta)
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: touchComfortEnabled ? touchMetrics.controlSpacing : 8) {
                if viewModel.selectedCategory == .digitalStorage {
                    LiquidGlassSegmentedControl(
                        selection: $viewModel.digitalStorageMode,
                        items: DigitalStorageMode.allCases,
                        controlSize: touchComfortEnabled ? .large : .regular,
                        label: { $0.rawValue }
                    )
                    .frame(minHeight: touchMetrics.minHitTarget)
                    .fixedSize()
                }

                if viewModel.selectedCategory == .typography {
                    HStack(spacing: 6) {
                        Text("1 rem =")
                            .font(UnitPinTypography.fieldLabel)
                            .foregroundStyle(.secondary)

                        Picker("Base Font Size", selection: $viewModel.typographyBasePx) {
                            ForEach(typographyBaseOptions, id: \.self) { basePx in
                                Text(Self.formattedTypographyBaseLabel(basePx)).tag(basePx)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .controlSize(touchComfortEnabled ? .large : .regular)
                        .frame(width: touchComfortEnabled ? 96 : 86)
                        .frame(minHeight: touchMetrics.minHitTarget)
                        .contentShape(Rectangle())
                    }
                }

                Button(action: onTogglePin) {
                    Image(systemName: viewModel.isCurrentPairPinned ? "star.fill" : "star")
                        .font(.system(size: touchComfortEnabled ? 14.5 : 13, weight: .medium))
                        .foregroundStyle(viewModel.isCurrentPairPinned ? Color.orange : Color.secondary)
                        .frame(minWidth: 16)
                }
                .buttonStyle(.bordered)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .touchToolbarButton()
                .help(viewModel.isCurrentPairPinned ? "Unpin current pair" : "Pin current pair")
                .accessibilityLabel(viewModel.isCurrentPairPinned ? "Unpin Pair" : "Pin Pair")

                Button(action: onSaveToHistory) {
                    Label("Save", systemImage: "bookmark")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(touchComfortEnabled ? .large : .regular)
                .frame(minHeight: touchMetrics.minHitTarget)
                .contentShape(Rectangle())
                .disabled(!canSaveToHistory)
                .help("Save conversion to history")
            }
        }
    }

    // MARK: - Bidirectional From ⇄ To Split

    private var bidirectionalSplit: some View {
        HStack(alignment: .center, spacing: touchComfortEnabled ? 16 : 14) {
            sourcePanel
            swapButton
            targetPanel
        }
    }

    private var sourcePanel: some View {
        VStack(alignment: .leading, spacing: touchComfortEnabled ? 8 : 4) {
            HStack(spacing: 8) {
                Text("FROM")
                    .font(UnitPinTypography.meta)
                    .foregroundStyle(AdaptiveSecondaryText())

                Spacer(minLength: 4)

                Picker("From Unit", selection: $viewModel.fromUnitIndex) {
                    unitPickerOptions
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(touchComfortEnabled ? .large : .regular)
                .frame(maxWidth: 240, minHeight: touchMetrics.minHitTarget, alignment: .trailing)
                .contentShape(Rectangle())
            }

            HStack(spacing: touchComfortEnabled ? 6 : 2) {
                TextField("Enter value or math (e.g. 1920 / 2)", text: $fromText)
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                    .textFieldStyle(.plain)

                if (!viewModel.fromValueString.isEmpty && viewModel.fromValueString != "0") || viewModel.activeInputSide == .target {
                    Button {
                        viewModel.clearSourceToZero()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: touchComfortEnabled ? 17 : 15))
                            .foregroundStyle(.secondary)
                            .touchHitTarget()
                    }
                    .buttonStyle(.plain)
                    .help("Reset value to 0")
                    .accessibilityLabel("Clear source value")
                }

                Button {
                    onCopyValue(viewModel.fromValueString, viewModel.fromUnit.name)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: touchComfortEnabled ? 17 : 15, weight: .medium))
                        .foregroundStyle(.secondary)
                        .touchHitTarget()
                }
                .buttonStyle(.plain)
                .disabled(viewModel.fromValueString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Copy source value")
                .accessibilityLabel("Copy source value")
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, touchComfortEnabled ? 16 : 14)
            .background(
                Color(nsColor: .textBackgroundColor),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(AdaptiveBorderColor(), lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity)
    }

    private var swapButton: some View {
        let isDisabled = viewModel.fromUnitIndex == viewModel.toUnitIndex
        let swapSize: CGFloat = touchComfortEnabled ? 48 : 42

        return Button {
            if let onSwapUnits {
                onSwapUnits()
            } else {
                viewModel.swapUnits()
            }
        } label: {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: touchComfortEnabled ? 17 : 15, weight: .semibold))
                .foregroundStyle(isSwapHovered && !isDisabled ? Color.accentColor : Color.primary)
                .frame(width: swapSize, height: swapSize)
                .background(
                    isSwapHovered && !isDisabled ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.06),
                    in: Circle()
                )
                .overlay {
                    if isSwapHovered && !isDisabled {
                        Circle()
                            .stroke(Color.accentColor.opacity(0.45), lineWidth: 1)
                    } else {
                        Circle()
                            .stroke(AdaptiveBorderColor(), lineWidth: 1)
                    }
                }
                .touchHitTarget(minWidth: swapSize, minHeight: swapSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.45 : 1.0)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.14)) {
                isSwapHovered = hovering
            }
        }
        .help("Swap units (⌘⇧S)")
        .accessibilityLabel("Swap units")
        .padding(.top, touchComfortEnabled ? 52 : 40)
    }

    private var targetPanel: some View {
        VStack(alignment: .leading, spacing: touchComfortEnabled ? 8 : 4) {
            HStack(spacing: 8) {
                Text("TO")
                    .font(UnitPinTypography.meta)
                    .foregroundStyle(AdaptiveSecondaryText())

                Spacer(minLength: 4)

                Picker("To Unit", selection: $viewModel.toUnitIndex) {
                    unitPickerOptions
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(touchComfortEnabled ? .large : .regular)
                .frame(maxWidth: 240, minHeight: touchMetrics.minHitTarget, alignment: .trailing)
                .contentShape(Rectangle())
            }

            HStack(spacing: touchComfortEnabled ? 6 : 2) {
                TextField("Result", text: $toText)
                    .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                    .textFieldStyle(.plain)

                Button {
                    onCopyValue(viewModel.toValueString, viewModel.toUnit.name)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: touchComfortEnabled ? 17 : 15, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .touchHitTarget()
                }
                .buttonStyle(.plain)
                .disabled(viewModel.toValueString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Copy converted value")
                .accessibilityLabel("Copy converted value")
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .padding(.vertical, touchComfortEnabled ? 16 : 14)
            .background {
                ZStack {
                    Color(nsColor: .textBackgroundColor)
                    Color.accentColor.opacity(0.05)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.accentColor.opacity(0.45), lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Below Absolute Zero Warning

    private var absoluteZeroWarningBanner: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12.5))
                .foregroundStyle(AdaptiveSemanticInk(tone: .orange))

            Text("Below absolute zero (-273.15 °C / 0 K) — physically impossible temperature")
                .font(UnitPinTypography.helper)
                .foregroundStyle(AdaptiveSemanticInk(tone: .orange))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            Color.orange.opacity(0.10),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Footer Strip

    private var footerStrip: some View {
        let formula = viewModel.activeFormula
        let compound = viewModel.activeCompoundReadout

        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                formulaAndCompoundGroup(formula: formula, compound: compound, fixedWidth: true)
                Spacer(minLength: 8)
                precisionControl
            }

            VStack(alignment: .leading, spacing: 8) {
                formulaAndCompoundGroup(formula: formula, compound: compound, fixedWidth: false)
                HStack {
                    Spacer(minLength: 0)
                    precisionControl
                }
            }
        }
    }

    private func formulaAndCompoundGroup(
        formula: UnitFormulaInfo,
        compound: CompoundMeasurement?,
        fixedWidth: Bool
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: touchMetrics.controlSpacing) {
                formulaCopyPill(formula: formula, fixedWidth: fixedWidth)

                if let compound {
                    compoundCopyChip(compound: compound, fixedWidth: fixedWidth)
                }
            }

            VStack(alignment: .leading, spacing: touchMetrics.controlSpacing) {
                formulaCopyPill(formula: formula, fixedWidth: false)

                if let compound {
                    compoundCopyChip(compound: compound, fixedWidth: false)
                }
            }
        }
    }

    private func formulaCopyPill(formula: UnitFormulaInfo, fixedWidth: Bool) -> some View {
        let formulaText = "\(formula.equivalence) • \(formula.formula)"
        return Button {
            onCopyValue(formulaText, "formula")
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "function")
                    .font(.system(size: touchComfortEnabled ? 12 : 11, weight: .semibold))
                    .foregroundStyle(AdaptiveSecondaryText())

                Text(formulaText)
                    .font(UnitPinTypography.monoMeta)
                    .foregroundStyle(AdaptiveSecondaryText())
                    .lineLimit(1)
            }
            .padding(.horizontal, touchComfortEnabled ? 12 : 9)
            .padding(.vertical, touchComfortEnabled ? 8 : 5)
            .frame(minHeight: touchComfortEnabled ? touchMetrics.minHitTarget : nil)
            .background(
                Color.primary.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .frame(minHeight: touchMetrics.minHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Copy conversion formula")
        .accessibilityLabel("Copy conversion formula")
        .fixedSize(horizontal: fixedWidth, vertical: false)
    }

    private func compoundCopyChip(compound: CompoundMeasurement, fixedWidth: Bool) -> some View {
        Button {
            onCopyValue(compound.formatted, compound.label)
        } label: {
            HStack(spacing: 5) {
                Text("\(compound.label): \(compound.formatted)")
                    .font(UnitPinTypography.monoMeta)
                    .lineLimit(1)
                Image(systemName: "doc.on.doc")
                    .font(.system(size: touchComfortEnabled ? 11.5 : 10, weight: .medium))
            }
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, touchComfortEnabled ? 12 : 9)
            .padding(.vertical, touchComfortEnabled ? 8 : 5)
            .frame(minHeight: touchComfortEnabled ? touchMetrics.minHitTarget : nil)
            .background(
                Color.accentColor.opacity(0.10),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.accentColor.opacity(0.28), lineWidth: 0.75)
            )
            .frame(minHeight: touchMetrics.minHitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Copy \(compound.label)")
        .fixedSize(horizontal: fixedWidth, vertical: false)
    }

    private var precisionControl: some View {
        HStack(spacing: touchComfortEnabled ? touchMetrics.controlSpacing : 6) {
            Text("Precision")
                .font(UnitPinTypography.fieldLabel)
                .foregroundStyle(.secondary)

            LiquidGlassSegmentedControl(
                selection: precisionBinding,
                items: DecimalPrecisionOption.allCases,
                controlSize: touchComfortEnabled ? .large : .regular,
                label: { $0.label }
            )
            .frame(minHeight: touchMetrics.minHitTarget)
            .fixedSize()
        }
    }

    @ViewBuilder
    private var unitPickerOptions: some View {
        let units = viewModel.currentUnits
        let primaryCount = viewModel.selectedCategory.units(mode: viewModel.digitalStorageMode).count
        if viewModel.selectedCategory == .digitalStorage, primaryCount > 0, units.count > primaryCount {
            let primaryTitle = viewModel.digitalStorageMode.rawValue
            let alternateTitle = (viewModel.digitalStorageMode == .siDecimal
                ? DigitalStorageMode.binaryIEC
                : DigitalStorageMode.siDecimal).rawValue

            Section(primaryTitle) {
                ForEach(0..<primaryCount, id: \.self) { index in
                    Text(units[index].name).tag(index)
                }
            }

            Section(alternateTitle) {
                ForEach(primaryCount..<units.count, id: \.self) { index in
                    Text(units[index].name).tag(index)
                }
            }
        } else {
            ForEach(Array(units.enumerated()), id: \.offset) { index, unit in
                Text(unit.name).tag(index)
            }
        }
    }

    nonisolated static func formattedTypographyBaseLabel(_ value: Double) -> String {
        guard value.isFinite, value > 0, abs(value) < Double(Int.max / 2) else {
            return "16 px"
        }
        if value.truncatingRemainder(dividingBy: 1.0) == 0 {
            return "\(Int(value)) px"
        }
        return String(format: "%.1f px", locale: posixLocale, value)
    }

    // MARK: - Live Input Buffering & Validation

    private func syncBuffersFromModel() {
        lastValidFromText = viewModel.fromValueString
        fromText = viewModel.fromValueString
        lastValidToText = viewModel.toValueString
        toText = viewModel.toValueString
    }

    private func handleFromTextChange(_ newValue: String) {
        if newValue == lastValidFromText && newValue == viewModel.fromValueString {
            return
        }

        if Self.isAllowedInput(newValue, allowsFeetInches: fromAllowsFeetInches) {
            lastValidFromText = newValue
            if viewModel.fromValueString != newValue {
                viewModel.fromValueString = newValue
            }
        } else {
            fromText = lastValidFromText
            NSSound.beep()
            onInvalidInput()
        }
    }

    private func handleToTextChange(_ newValue: String) {
        if newValue == lastValidToText && newValue == viewModel.toValueString {
            return
        }

        if Self.isAllowedInput(newValue, allowsFeetInches: toAllowsFeetInches) {
            lastValidToText = newValue
            if viewModel.toValueString != newValue {
                viewModel.toValueString = newValue
            }
        } else {
            toText = lastValidToText
            NSSound.beep()
            onInvalidInput()
        }
    }

    nonisolated static func isAllowedInput(_ text: String, allowsFeetInches: Bool) -> Bool {
        if text.isEmpty {
            return true
        }

        guard text.index(
            text.startIndex,
            offsetBy: UnitExpressionParser.maxInputLength + 1,
            limitedBy: text.endIndex
        ) == nil else {
            return false
        }

        if text.contains(where: { $0.isNewline || ($0.isWhitespace && $0 != " " && $0 != "\t" && $0 != "\u{00A0}") }) {
            return false
        }

        if allowsFeetInches, UnitExpressionParser.parseFeetAndInches(text) != nil {
            return true
        }

        var previousNonWhitespace: Character?
        var lastNonWhitespace: Character?

        for character in text {
            if character == " " || character == "\t" || character == "\u{00A0}" {
                continue
            }

            if isASCIIDigit(character) {
                previousNonWhitespace = lastNonWhitespace
                lastNonWhitespace = character
                continue
            }

            switch character {
            case ".", ",", "+", "-", "−", "*", "×", "/", "÷", "^", "(", ")":
                previousNonWhitespace = lastNonWhitespace
                lastNonWhitespace = character
            case "e", "E":
                guard let previous = lastNonWhitespace else {
                    return false
                }
                let isAfterDigit = isASCIIDigit(previous)
                let isAfterDigitThenDecimal = (previous == ".")
                    && (previousNonWhitespace.map(isASCIIDigit) ?? false)
                guard isAfterDigit || isAfterDigitThenDecimal else {
                    return false
                }
                previousNonWhitespace = lastNonWhitespace
                lastNonWhitespace = character
            case "'", "\"", "\u{2018}", "\u{2019}", "\u{201C}", "\u{201D}", "\u{2032}", "\u{2033}":
                guard allowsFeetInches else {
                    return false
                }
                previousNonWhitespace = lastNonWhitespace
                lastNonWhitespace = character
            default:
                return false
            }
        }

        return true
    }

    nonisolated private static func isASCIIDigit(_ character: Character) -> Bool {
        guard character.unicodeScalars.count == 1,
              let scalar = character.unicodeScalars.first else {
            return false
        }
        return scalar.value >= 48 && scalar.value <= 57
    }
}

private enum DecimalPrecisionOption: Int, CaseIterable, Identifiable {
    case two = 2
    case four = 4
    case six = 6
    case eight = 8

    var id: Int { rawValue }

    var label: String { "\(rawValue)" }

    static func closest(to precision: Int) -> DecimalPrecisionOption {
        DecimalPrecisionOption(rawValue: precision)
            ?? allCases.min(by: { abs($0.rawValue - precision) < abs($1.rawValue - precision) })
            ?? .two
    }
}
