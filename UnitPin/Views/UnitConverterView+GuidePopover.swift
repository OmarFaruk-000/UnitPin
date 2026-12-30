//
//  UnitConverterView+GuidePopover.swift
//  UnitPin
//

import AppKit
import SwiftUI

struct UnitGuidePopoverView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.touchMetrics) private var touchMetrics
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    private let onDismiss: (() -> Void)?

    @State private var sheetSize: CGSize
    @State private var windowTracker: GuideSheetWindowTracker

    @MainActor
    init(
        initialParentWindow: NSWindow? = nil,
        initialParentSize: CGSize? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.onDismiss = onDismiss
        let resolvedParent = initialParentWindow.map { $0.sheetParent ?? $0 }
        let resolvedSize: CGSize
        if let initialParentSize {
            resolvedSize = Self.computeSheetSize(forParentSize: initialParentSize)
        } else {
            resolvedSize = Self.computeSheetSize(parentWindow: resolvedParent)
        }
        _sheetSize = State(initialValue: resolvedSize)

        let tracker = GuideSheetWindowTracker()
        tracker.parentWindow = resolvedParent
        _windowTracker = State(initialValue: tracker)
    }

    private static let smartBarExamples: [GuideExampleRow] = [
        GuideExampleRow(query: "180 cm to ft", description: "Length (cm → ft)"),
        GuideExampleRow(query: "250 mbps -> mb/s", description: "Data rate (Mbps → MB/s)"),
        GuideExampleRow(query: "5' 11\" to cm", description: "Feet & inches → cm"),
        GuideExampleRow(query: "25℃ to ℉", description: "Temp (Unicode symbols)"),
        GuideExampleRow(query: "1 gib to gb", description: "Binary IEC → SI storage")
    ]

    private static let mathOperators: [String] = [
        "+", "-", "*", "/", "^", "( )", "1.5e-3"
    ]

    private static let mathExamples: [GuideExampleRow] = [
        GuideExampleRow(query: "(100 + 25) * 2", description: "Evaluates inline → 250"),
        GuideExampleRow(query: "2^10", description: "Power inline → 1,024")
    ]

    private static let categoryGroups: [GuideCategoryGroupRow] = [
        GuideCategoryGroupRow(
            title: "Everyday",
            count: 7,
            detail: "Length, Weight, Temperature (incl. Rankine °R & absolute-zero guard), Area, Volume (incl. Imperial Pint & Gallon), Time, Speed (incl. Mach & knots kn)."
        ),
        GuideCategoryGroupRow(
            title: "Science & Engineering",
            count: 5,
            detail: "Pressure, Energy, Power, Angle, Frequency."
        ),
        GuideCategoryGroupRow(
            title: "Computing & Design",
            count: 3,
            detail: "Digital Storage (SI 1000 vs IEC 1024), Data Rate, CSS & Print (configurable rem base)."
        )
    ]

    private static let metricPrefixes: [MetricPrefixRow] = [
        MetricPrefixRow(symbol: "P", factor: "10¹⁵"),
        MetricPrefixRow(symbol: "T", factor: "10¹²"),
        MetricPrefixRow(symbol: "G", factor: "10⁹"),
        MetricPrefixRow(symbol: "M", factor: "10⁶"),
        MetricPrefixRow(symbol: "k", factor: "10³"),
        MetricPrefixRow(symbol: "m", factor: "10⁻³"),
        MetricPrefixRow(symbol: "µ", factor: "10⁻⁶"),
        MetricPrefixRow(symbol: "n", factor: "10⁻⁹")
    ]

    private static let compareAndReadoutFeatures: [GuideFeatureRow] = [
        GuideFeatureRow(
            icon: "function",
            title: "Live Conversion Formulas",
            detail: "Shows the active unit equation and exact scale factor in real time."
        ),
        GuideFeatureRow(
            icon: "square.split.2x1",
            title: "Automatic Compound Readouts",
            detail: "Readable multi-part splits like ft + in, lb + oz, and d h m s."
        ),
        GuideFeatureRow(
            icon: "line.3.horizontal.decrease.circle",
            title: "Compare Matrix Filtering",
            detail: "Filter all units by aliases (mcg, kph, sqm, torr) or Unicode symbols (μ, ℃, ℉)."
        ),
        GuideFeatureRow(
            icon: "slider.horizontal.3",
            title: "Scientific Notation & Precision",
            detail: "Auto-switches for values ≥ 1e12 or tiny decimals with cross-standard GiB ⇄ GB."
        )
    ]

    private static let workflowFeatures: [GuideFeatureRow] = [
        GuideFeatureRow(
            icon: "star.fill",
            title: "Pinned Favorite Pairs (⌘D / ⌥⌘P)",
            detail: "Save, reorder, and jump straight to go-to unit pairs in one click."
        ),
        GuideFeatureRow(
            icon: "clock.arrow.circlepath",
            title: "Searchable History (⌘Y)",
            detail: "Filter past conversions, restore verbatim, or multi-select delete in Edit mode."
        ),
        GuideFeatureRow(
            icon: "arrow.uturn.backward.circle",
            title: "50-Step Undo & Redo (⌘Z / ⇧⌘Z)",
            detail: "Step cleanly through category, unit, precision, and value changes."
        ),
        GuideFeatureRow(
            icon: "menubar.rectangle",
            title: "Menu Bar Quick Convert",
            detail: "Convert from anywhere with live-synced pinned pairs and preferences."
        )
    ]

    private static let leadingShortcuts: [GuideShortcutRow] = [
        GuideShortcutRow(action: "Focus Smart Bar", keys: ["⌘K"]),
        GuideShortcutRow(action: "Swap Units", keys: ["⇧⌘S"]),
        GuideShortcutRow(action: "Save to History", keys: ["⌘S"]),
        GuideShortcutRow(action: "Copy Value", keys: ["⇧⌘C"]),
        GuideShortcutRow(action: "Copy Equation", keys: ["⌥⌘C"])
    ]

    private static let trailingShortcuts: [GuideShortcutRow] = [
        GuideShortcutRow(action: "Pin / Unpin Pair", keys: ["⌘D"]),
        GuideShortcutRow(action: "Pinned Pairs", keys: ["⌥⌘P"]),
        GuideShortcutRow(action: "Conversion History", keys: ["⌘Y"]),
        GuideShortcutRow(action: "Unit Converter Guide", keys: ["⌥⌘G"]),
        GuideShortcutRow(action: "Undo / Redo", keys: ["⌘Z", "⇧⌘Z"])
    ]

    private var isCompact: Bool {
        sheetSize.height < 610
    }

    private var metricPrefixColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: isCompact ? 5 : 6), count: 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
                .padding(.horizontal, 18)
                .padding(.top, isCompact ? 12 : 14)
                .padding(.bottom, isCompact ? 10 : 12)

            Divider()
                .opacity(colorScheme == .dark ? 0.5 : 0.7)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: touchComfortEnabled ? touchMetrics.sectionSpacing : (isCompact ? 11 : 13)) {
                    // Row 1: Smart Quick Bar & Inline Math | 15 Offline Categories
                    HStack(alignment: .top, spacing: touchComfortEnabled ? touchMetrics.sectionSpacing : (isCompact ? 12 : 14)) {
                        smartBarAndMathCard
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                        offlineCategoriesCard
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    // Row 2: Compare-All Matrix & Smart Readouts | Pinned Pairs, History & Menu Bar
                    HStack(alignment: .top, spacing: touchComfortEnabled ? touchMetrics.sectionSpacing : (isCompact ? 12 : 14)) {
                        compareAndReadoutsCard
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                        workflowAndMenuBarCard
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    // Row 3: Full-Width Aligned 2-Column Keyboard Shortcuts Card
                    keyboardShortcutsCard
                }
                .padding(.horizontal, touchComfortEnabled ? touchMetrics.cardPadding : 16)
                .padding(.vertical, touchComfortEnabled ? touchMetrics.cardPadding : (isCompact ? 12 : 15))
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: sheetSize.width, height: sheetSize.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(
            GuideSheetParentWindowAccessor { sheetWindow, parentWindow in
                handleResolvedWindows(sheetWindow: sheetWindow, parentWindow: parentWindow)
            }
        )
        .onAppear {
            syncSheetSizeWithoutAnimationIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) { notification in
            handleWindowDidResize(notification)
        }
    }

    // MARK: - Responsive Window Sizing

    nonisolated static func computeSheetSize(forParentSize parentSize: CGSize?) -> CGSize {
        guard let parent = parentSize,
              parent.width.isFinite, parent.height.isFinite,
              parent.width > 0, parent.height > 0 else {
            return CGSize(width: 740, height: 670)
        }

        let maxAllowedHeight = max(540, parent.height - 84)
        let maxAllowedWidth = max(620, parent.width - 110)
        let idealHeight = min(max(parent.height * 0.78, 580), 730)
        let height = min(idealHeight, maxAllowedHeight)
        let width = min(max(height * 1.10, 640), min(820, maxAllowedWidth))
        return CGSize(width: width.rounded(), height: height.rounded())
    }

    @MainActor
    private static func computeSheetSize(parentWindow: NSWindow? = nil) -> CGSize {
        let parentSize: CGSize?
        if let parentWindow {
            let hostWindow = parentWindow.sheetParent ?? parentWindow
            parentSize = hostWindow.contentLayoutRect.size
        } else {
            let app: NSApplication? = NSApp
            let fallbackWindow = app?.keyWindow?.sheetParent
                ?? app?.keyWindow
                ?? app?.mainWindow.map { $0.sheetParent ?? $0 }
            parentSize = fallbackWindow?.contentLayoutRect.size
        }
        return computeSheetSize(forParentSize: parentSize)
    }

    private func handleResolvedWindows(sheetWindow: NSWindow, parentWindow: NSWindow?) {
        windowTracker.sheetWindow = sheetWindow

        // Ignore unresolved nil parent or the sheet window itself so opening never
        // shrinks against the sheet's own dimensions before AppKit finishes attaching it.
        guard let parentWindow, parentWindow !== sheetWindow else {
            return
        }

        let previousParent = windowTracker.parentWindow
        windowTracker.parentWindow = parentWindow
        if parentWindow !== previousParent {
            Task { @MainActor in
                syncSheetSizeWithoutAnimationIfNeeded()
            }
        }
    }

    private func handleWindowDidResize(_ notification: Notification) {
        if let sheetWindow = windowTracker.sheetWindow,
           let attachedParent = sheetWindow.sheetParent,
           attachedParent !== sheetWindow,
           windowTracker.parentWindow !== attachedParent {
            windowTracker.parentWindow = attachedParent
        }

        guard let resizedWindow = notification.object as? NSWindow,
              let parentWindow = windowTracker.parentWindow,
              resizedWindow === parentWindow,
              resizedWindow !== windowTracker.sheetWindow else {
            return
        }
        refreshSheetSize(animated: true)
    }

    private func syncSheetSizeWithoutAnimationIfNeeded() {
        refreshSheetSize(animated: false)
    }

    private func refreshSheetSize(animated: Bool) {
        let effectiveParent: NSWindow?
        if let sheetWindow = windowTracker.sheetWindow,
           let attachedParent = sheetWindow.sheetParent,
           attachedParent !== sheetWindow {
            effectiveParent = attachedParent
        } else if let parentWindow = windowTracker.parentWindow,
                  parentWindow !== windowTracker.sheetWindow {
            effectiveParent = parentWindow
        } else {
            return
        }

        let nextSize = Self.computeSheetSize(parentWindow: effectiveParent)
        guard abs(nextSize.width - sheetSize.width) > 1.0
            || abs(nextSize.height - sheetSize.height) > 1.0 else {
            return
        }

        if animated {
            sheetSize = nextSize
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                sheetSize = nextSize
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.18 : 0.12))
                    .frame(width: 32, height: 32)

                Image(systemName: "book.closed.fill")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 1.5) {
                Text("Unit Converter Guide")
                    .font(UnitPinTypography.cardTitle)
                    .foregroundStyle(.primary)

                Text("15 Offline Categories • Smart Queries & Math • Local-Only Privacy")
                    .font(UnitPinTypography.helper)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button {
                if let onDismiss {
                    onDismiss()
                } else {
                    dismiss()
                }
            } label: {
                Text("Done")
                    .padding(.horizontal, touchComfortEnabled ? 6 : 2)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(touchComfortEnabled ? .large : .regular)
            .touchHitTarget()
            .keyboardShortcut(.cancelAction)
        }
    }

    // MARK: - Card 1: Smart Quick Bar & Inline Math

    private var smartBarAndMathCard: some View {
        guideCard(icon: "magnifyingglass", title: "Smart Quick Bar & Math", badge: "⌘K") {
            VStack(alignment: .leading, spacing: isCompact ? 7 : 9) {
                Text("Type natural conversion queries or search any unit & alias across all 15 categories.")
                    .font(UnitPinTypography.helper)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: isCompact ? 4 : 5.5) {
                    ForEach(Self.smartBarExamples) { example in
                        HStack(alignment: .center, spacing: 8) {
                            codePill(example.query)
                                .frame(width: isCompact ? 116 : 130, alignment: .leading)

                            Text(example.description)
                                .font(UnitPinTypography.helper)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.86)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Divider()
                    .opacity(colorScheme == .dark ? 0.4 : 0.6)

                VStack(alignment: .leading, spacing: isCompact ? 5 : 6.5) {
                    HStack(spacing: 5) {
                        Image(systemName: "function")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                        Text("Inline Math & Scientific Notation")
                            .font(UnitPinTypography.fieldLabel)
                            .foregroundStyle(.primary)
                    }

                    HStack(spacing: isCompact ? 3.5 : 4.5) {
                        ForEach(Self.mathOperators, id: \.self) { token in
                            Text(token)
                                .font(UnitPinTypography.monoMeta)
                                .foregroundStyle(.primary)
                                .padding(.horizontal, isCompact ? 5 : 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(tokenFillColor)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .stroke(subtleBorderColor, lineWidth: 0.7)
                                )
                        }
                    }

                    VStack(alignment: .leading, spacing: isCompact ? 3.5 : 4.5) {
                        ForEach(Self.mathExamples) { example in
                            HStack(alignment: .center, spacing: 8) {
                                codePill(example.query)
                                    .frame(width: isCompact ? 116 : 130, alignment: .leading)

                                Text(example.description)
                                    .font(UnitPinTypography.helper)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.86)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Card 2: 15 Offline Categories & Metric Prefixes

    private var offlineCategoriesCard: some View {
        guideCard(icon: "square.grid.2x2", title: "15 Offline Categories", pillBadge: "3 Groups") {
            VStack(alignment: .leading, spacing: isCompact ? 7 : 9) {
                ForEach(Array(Self.categoryGroups.enumerated()), id: \.element.id) { index, group in
                    if index > 0 {
                        Divider()
                            .opacity(colorScheme == .dark ? 0.4 : 0.6)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(group.title)
                                .font(UnitPinTypography.fieldLabel)
                                .foregroundStyle(.primary)

                            Text("\(group.count)")
                                .font(UnitPinTypography.monoMeta)
                                .monospacedDigit()
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule()
                                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10))
                                )
                        }

                        Text(group.detail)
                            .font(UnitPinTypography.helper)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()
                    .opacity(colorScheme == .dark ? 0.4 : 0.6)

                VStack(alignment: .leading, spacing: 5) {
                    Text("Metric Prefixes")
                        .font(UnitPinTypography.fieldLabel)
                        .foregroundStyle(.primary)

                    LazyVGrid(columns: metricPrefixColumns, spacing: isCompact ? 4.5 : 5.5) {
                        ForEach(Self.metricPrefixes) { prefix in
                            metricPrefixChip(prefix)
                        }
                    }
                }
            }
        }
    }

    private func metricPrefixChip(_ prefix: MetricPrefixRow) -> some View {
        HStack(spacing: 4) {
            Text(prefix.symbol)
                .font(UnitPinTypography.monoMeta.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 14, alignment: .center)

            Text(prefix.factor)
                .font(UnitPinTypography.monoMeta)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(tokenFillColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(subtleBorderColor, lineWidth: 0.7)
        )
    }

    // MARK: - Card 3: Compare-All Matrix & Smart Readouts

    private var compareAndReadoutsCard: some View {
        guideCard(icon: "tablecells", title: "Compare Matrix & Smart Readouts") {
            VStack(alignment: .leading, spacing: isCompact ? 6.5 : 8.5) {
                ForEach(Self.compareAndReadoutFeatures) { feature in
                    featureRow(feature)
                }
            }
        }
    }

    // MARK: - Card 4: Pinned Pairs, History & Menu Bar

    private var workflowAndMenuBarCard: some View {
        guideCard(icon: "star.square.on.square", title: "Pinned Pairs, History & Menu Bar") {
            VStack(alignment: .leading, spacing: isCompact ? 6.5 : 8.5) {
                ForEach(Self.workflowFeatures) { feature in
                    featureRow(feature)
                }
            }
        }
    }

    private func featureRow(_ feature: GuideFeatureRow) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: feature.icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 20, height: 20)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.accentColor.opacity(colorScheme == .dark ? 0.16 : 0.10))
                )
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(feature.title)
                    .font(UnitPinTypography.fieldLabel)
                    .foregroundStyle(.primary)

                Text(feature.detail)
                    .font(UnitPinTypography.helper)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Card 5: Keyboard Shortcuts (Aligned 2-Column Table)

    private var keyboardShortcutsCard: some View {
        guideCard(icon: "keyboard", title: "Keyboard Shortcuts") {
            HStack(alignment: .top, spacing: isCompact ? 14 : 18) {
                shortcutColumn(Self.leadingShortcuts)

                Divider()
                    .opacity(colorScheme == .dark ? 0.4 : 0.6)

                shortcutColumn(Self.trailingShortcuts)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func shortcutColumn(_ rows: [GuideShortcutRow]) -> some View {
        VStack(spacing: isCompact ? 5 : 6.5) {
            ForEach(rows) { shortcut in
                HStack(spacing: 8) {
                    Text(shortcut.action)
                        .font(UnitPinTypography.control)
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    HStack(spacing: 4) {
                        ForEach(Array(shortcut.keys.enumerated()), id: \.offset) { index, key in
                            if index > 0 {
                                Text("/")
                                    .font(UnitPinTypography.helper)
                                    .foregroundStyle(AdaptiveMutedText())
                            }
                            keycapBadge(key)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: - Reusable Card & Pill Helpers

    private func guideCard<Content: View>(
        icon: String,
        title: String,
        badge: String? = nil,
        pillBadge: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: isCompact ? 7 : 9) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor)

                Text(title)
                    .font(UnitPinTypography.sectionTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let badge {
                    keycapBadge(badge)
                }

                Spacer(minLength: 4)

                if let pillBadge {
                    Text(pillBadge)
                        .font(UnitPinTypography.meta)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(tokenFillColor))
                        .overlay(
                            Capsule()
                                .stroke(subtleBorderColor, lineWidth: 0.7)
                        )
                }
            }

            content()
                .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, touchComfortEnabled ? touchMetrics.cardPadding : (isCompact ? 12 : 14))
        .padding(.vertical, touchComfortEnabled ? max(touchMetrics.cardPadding - 2, 14) : (isCompact ? 10 : 12))
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            AdaptiveCardBackground(),
            in: RoundedRectangle(cornerRadius: 11, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(AdaptiveBorderColor(), lineWidth: 1)
        )
    }

    private func codePill(_ text: String) -> some View {
        Text(text)
            .font(UnitPinTypography.monoMeta)
            .foregroundStyle(.primary)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, isCompact ? 2.5 : 3)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(tokenFillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(subtleBorderColor, lineWidth: 0.7)
            )
    }

    private func keycapBadge(_ label: String) -> some View {
        Text(label)
            .font(UnitPinTypography.monoMeta)
            .foregroundStyle(.primary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(colorScheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(colorScheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12), lineWidth: 0.75)
            )
    }

    // MARK: - Adaptive Colors

    private var tokenFillColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.065) : Color.black.opacity(0.038)
    }

    private var subtleBorderColor: Color {
        colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }
}

// MARK: - Guide Data Models

private struct GuideExampleRow: Identifiable, Sendable {
    var id: String { query }
    let query: String
    let description: String
}

private struct GuideCategoryGroupRow: Identifiable, Sendable {
    var id: String { title }
    let title: String
    let count: Int
    let detail: String
}

private struct GuideFeatureRow: Identifiable, Sendable {
    var id: String { title }
    let icon: String
    let title: String
    let detail: String
}

private struct MetricPrefixRow: Identifiable, Sendable {
    var id: String { symbol }
    let symbol: String
    let factor: String
}

private struct GuideShortcutRow: Identifiable, Sendable {
    var id: String { action }
    let action: String
    let keys: [String]
}

// MARK: - Parent Window Accessor

@MainActor
private final class GuideSheetWindowTracker {
    weak var sheetWindow: NSWindow?
    weak var parentWindow: NSWindow?
}

private struct GuideSheetParentWindowAccessor: NSViewRepresentable {
    let onResolveWindows: @MainActor (NSWindow, NSWindow?) -> Void

    func makeNSView(context: Context) -> GuideSheetParentWindowNSView {
        let view = GuideSheetParentWindowNSView()
        view.onResolveWindows = onResolveWindows
        return view
    }

    func updateNSView(_ nsView: GuideSheetParentWindowNSView, context: Context) {
        nsView.onResolveWindows = onResolveWindows
        nsView.resolveIfPossible()
    }
}

private final class GuideSheetParentWindowNSView: NSView {
    var onResolveWindows: (@MainActor (NSWindow, NSWindow?) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        resolveIfPossible()
        DispatchQueue.main.async { [weak self] in
            self?.resolveIfPossible()
        }
    }

    func resolveIfPossible() {
        guard let sheetWindow = window else { return }
        onResolveWindows?(sheetWindow, sheetWindow.sheetParent)
    }
}
