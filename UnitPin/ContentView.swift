//
//  ContentView.swift
//  UnitPin
//
//  Created by Md. Omar Faruk on 12/6/26.
//

import AppKit
import SwiftUI

/// Standalone UnitPin window identity and responsive minimum bounds.
nonisolated enum UnitPinNavigation {
    nonisolated static let mainWindowID = "main"
    nonisolated static let mainWindowMinSize = CGSize(width: 1040, height: 730)
}

/// Tracks live `ContentView` hosting `NSWindow` instances weakly so menu commands
/// and menu bar navigation reliably target a real main workspace window (never
/// About UnitPin or floating panels) and resolve attached sheets/popovers back
/// to their owning main window.
@MainActor
enum MainWindowRegistry {
    private final class WeakWindowBox {
        weak var window: NSWindow?

        init(_ window: NSWindow) {
            self.window = window
        }
    }

    private static var registeredWindows: [ObjectIdentifier: WeakWindowBox] = [:]

    static func register(_ window: NSWindow) {
        pruneDeallocatedWindows()
        registeredWindows[ObjectIdentifier(window)] = WeakWindowBox(window)
    }

    static func unregister(_ window: NSWindow) {
        registeredWindows.removeValue(forKey: ObjectIdentifier(window))
        pruneDeallocatedWindows()
    }

    static func contains(_ window: NSWindow) -> Bool {
        pruneDeallocatedWindows()
        return registeredWindows[ObjectIdentifier(window)]?.window === window
    }

    static func frontmostMainWindow() -> NSWindow? {
        pruneDeallocatedWindows()
        let isEligible: (NSWindow) -> Bool = { window in
            registeredWindows[ObjectIdentifier(window)]?.window === window
                && !(window is NSPanel)
                && window.canBecomeMain
                && (window.isVisible || window.isMiniaturized)
        }

        if let app = NSApp {
            if let match = app.orderedWindows.first(where: isEligible) {
                return match
            }
            if let match = app.windows.first(where: isEligible) {
                return match
            }
        }
        return nil
    }

    static func resolveOwningMainWindow(for window: NSWindow?) -> NSWindow? {
        var current = window
        var visited = Set<ObjectIdentifier>()

        while let candidate = current {
            let id = ObjectIdentifier(candidate)
            guard visited.insert(id).inserted else { break }

            if contains(candidate) {
                return candidate
            }
            current = candidate.sheetParent ?? candidate.parent
        }

        return frontmostMainWindow()
    }

    private static func pruneDeallocatedWindows() {
        registeredWindows = registeredWindows.filter { $0.value.window != nil }
    }
}

@MainActor
private final class WeakHostingWindowRef {
    weak var window: NSWindow?
}

private struct HostingWindowReader: NSViewRepresentable {
    let windowRef: WeakHostingWindowRef

    func makeNSView(context: Context) -> HostingWindowReaderNSView {
        let view = HostingWindowReaderNSView()
        view.windowRef = windowRef
        return view
    }

    func updateNSView(_ nsView: HostingWindowReaderNSView, context: Context) {
        nsView.windowRef = windowRef
        nsView.syncWindowRegistration()
    }

    static func dismantleNSView(_ nsView: HostingWindowReaderNSView, coordinator: ()) {
        nsView.unregisterWindow()
        nsView.windowRef?.window = nil
        nsView.windowRef = nil
    }
}

@MainActor
private final class HostingWindowReaderNSView: NSView {
    weak var windowRef: WeakHostingWindowRef?
    private weak var registeredWindow: NSWindow?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncWindowRegistration()
    }

    func syncWindowRegistration() {
        if let previous = registeredWindow, previous !== window {
            MainWindowRegistry.unregister(previous)
            registeredWindow = nil
        }
        windowRef?.window = window
        if let window {
            MainWindowRegistry.register(window)
            registeredWindow = window
        }
    }

    func unregisterWindow() {
        if let previous = registeredWindow {
            MainWindowRegistry.unregister(previous)
            registeredWindow = nil
        }
    }
}

struct ContentView: View {
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled

    @State private var hostingWindowRef = WeakHostingWindowRef()
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    // Shared Unit Converter view model so sidebar category selection stays in
    // bi-directional sync with the Smart Quick Bar, History, and Pinned Pairs.
    @State private var unitViewModel = UnitConverterViewModel(storage: .shared, persistsChanges: true)

    // All 3 category groups start expanded so all 15 unit categories are immediately accessible.
    @State private var expandedUnitGroups: Set<ConversionCategoryGroup> = Set(ConversionCategoryGroup.allCases)

    private static let categoriesByGroup: [ConversionCategoryGroup: [ConversionCategory]] = Dictionary(
        grouping: ConversionCategory.allCases,
        by: \.group
    )

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarContent
        } detail: {
            UnitConverterView(viewModel: unitViewModel)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .frame(
            minWidth: UnitPinNavigation.mainWindowMinSize.width,
            minHeight: UnitPinNavigation.mainWindowMinSize.height
        )
        .background(HostingWindowReader(windowRef: hostingWindowRef))
        .dismissTextFocusOnOutsideClick()
    }

    @ViewBuilder
    private var sidebarContent: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: touchComfortEnabled ? 6 : 4) {
                Text("CATEGORIES")
                    .font(UnitPinTypography.meta.weight(.semibold))
                    .tracking(0.5)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.top, touchComfortEnabled ? 10 : 6)
                    .padding(.bottom, touchComfortEnabled ? 6 : 5)

                VStack(alignment: .leading, spacing: touchComfortEnabled ? 6 : 4) {
                    ForEach(ConversionCategoryGroup.allCases) { group in
                        let isGroupExpanded = expandedUnitGroups.contains(group)
                        let categories = Self.categoriesByGroup[group] ?? []

                        VStack(alignment: .leading, spacing: touchComfortEnabled ? 4 : 2) {
                            UnitCategoryGroupRowView(
                                group: group,
                                icon: unitGroupIcon(for: group),
                                isExpanded: isGroupExpanded,
                                isSelected: !isGroupExpanded && unitViewModel.selectedCategory.group == group,
                                onChevron: {
                                    toggleUnitGroupExpansion(group)
                                },
                                onSelect: {
                                    if unitViewModel.selectedCategory.group != group,
                                       let firstCategory = categories.first {
                                        unitViewModel.selectedCategory = firstCategory
                                        if !isGroupExpanded {
                                            withAnimation(.easeInOut(duration: 0.2)) {
                                                _ = expandedUnitGroups.insert(group)
                                            }
                                        }
                                    } else {
                                        toggleUnitGroupExpansion(group)
                                    }
                                }
                            )

                            if isGroupExpanded {
                                VStack(alignment: .leading, spacing: touchComfortEnabled ? 4 : 2) {
                                    ForEach(categories) { category in
                                        UnitCategoryRowView(
                                            category: category,
                                            isSelected: unitViewModel.selectedCategory == category
                                        ) {
                                            unitViewModel.selectedCategory = category
                                        }
                                    }
                                }
                                .padding(.leading, 14)
                            }
                        }
                    }
                }
                .padding(.horizontal, 6)
            }
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func toggleUnitGroupExpansion(_ group: ConversionCategoryGroup) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if expandedUnitGroups.contains(group) {
                expandedUnitGroups.remove(group)
            } else {
                expandedUnitGroups.insert(group)
            }
        }
    }

    private func unitGroupIcon(for group: ConversionCategoryGroup) -> String {
        switch group {
        case .everyday:
            return "ruler"
        case .science:
            return "atom"
        case .computing:
            return "cpu"
        }
    }
}

// MARK: - Sidebar Row Views

private struct UnitCategoryGroupRowView: View {
    let group: ConversionCategoryGroup
    let icon: String
    let isExpanded: Bool
    let isSelected: Bool
    let onChevron: () -> Void
    let onSelect: () -> Void
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled
    @Environment(\.touchMetrics) private var touchMetrics
    @State private var isHovered = false
    @State private var isChevronHovered = false

    private var chevronWidth: CGFloat {
        touchComfortEnabled ? 36 : 28
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: chevronWidth, height: touchMetrics.sidebarRowMinHeight)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                            .padding(.vertical, 3)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse \(group.rawValue)" : "Expand \(group.rawValue)")

            Button(action: onSelect) {
                HStack(spacing: touchMetrics.controlSpacing) {
                    Image(systemName: icon)
                        .font(.system(size: 13))
                        .foregroundColor(isSelected ? .white : .secondary)
                        .frame(width: 18, alignment: .center)
                    Text(group.rawValue)
                        .font(isSelected ? UnitPinTypography.controlMedium.weight(.semibold) : UnitPinTypography.controlMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Spacer()
                }
                .padding(.trailing, 8)
                .touchSidebarRow()
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear))
        )
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(group.rawValue) unit category group")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct UnitCategoryRowView: View {
    let category: ConversionCategory
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(\.touchComfortEnabled) private var touchComfortEnabled
    @Environment(\.touchMetrics) private var touchMetrics
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: touchMetrics.controlSpacing) {
                Image(systemName: category.icon)
                    .font(.system(size: 12.5))
                    .foregroundColor(isSelected ? .white : .secondary)
                    .frame(width: 18, alignment: .center)
                Text(category.rawValue)
                    .font(isSelected ? UnitPinTypography.controlMedium.weight(.semibold) : UnitPinTypography.control)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, touchComfortEnabled ? 6 : 4)
            .touchSidebarRow()
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor
                            : (isHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            )
        }
        .buttonStyle(.plain)
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(category.rawValue) unit converter category")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    ContentView()
}
