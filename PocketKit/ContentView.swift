//
//  ContentView.swift
//  PocketKit
//
//  Created by Md. Omar Faruk on 12/6/26.
//

import SwiftUI
import AppKit

/// Deterministic one-shot handoff for navigating a newly opened main window
/// (e.g. when launching from `MenuBarQuickAccessView` while no main window
/// exists), eliminating fragile post-open timer delays.
@MainActor
enum PendingWindowNavigationStore {
    private static var pendingTool: ToolSection?
    private static var pendingDeveloperTool: DeveloperTool?

    static func enqueue(tool: ToolSection, developerTool: DeveloperTool? = nil) {
        pendingTool = tool
        pendingDeveloperTool = developerTool
    }

    static func consume() -> (tool: ToolSection, developerTool: DeveloperTool?)? {
        guard let tool = pendingTool else { return nil }
        let devTool = pendingDeveloperTool
        pendingTool = nil
        pendingDeveloperTool = nil
        return (tool, devTool)
    }

    static func clear() {
        pendingTool = nil
        pendingDeveloperTool = nil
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
        if let window = nsView.window {
            windowRef.window = window
        }
    }
}

@MainActor
private final class HostingWindowReaderNSView: NSView {
    weak var windowRef: WeakHostingWindowRef?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowRef?.window = window
    }
}

struct ContentView: View {
    @State private var selectedDestination: SidebarDestination = .tool(.qrCode)
    @State private var commandTarget: ToolSection?
    @State private var hostingWindowRef = WeakHostingWindowRef()

    // Always start with sidebar collapsed (.detailOnly)
    @State private var columnVisibility: NavigationSplitViewVisibility = .detailOnly

    // Shared QR Code Studio view model so sidebar template selection and
    // programmatic mode changes (Import decode, History restore, Saved Folders)
    // stay in bi-directional sync without recreating or resetting Studio state.
    @State private var qrViewModel = QRCodeViewModel()

    // Shared Unit Converter view model so sidebar category selection stays in
    // bi-directional sync with the Smart Quick Bar, History, and Pinned Pairs.
    @State private var unitViewModel = UnitConverterViewModel(storage: .shared, persistsChanges: true)

    // Shared Developer Tools workspace view model so sidebar group/tool selection
    // stays in bi-directional sync with the ⌘K Quick Jump bar, Smart Paste,
    // History, Snippets, and Pinned Tools.
    @State private var devToolsViewModel = DeveloperToolsWorkspaceViewModel(storage: .shared, persistsChanges: true, restoreLastSelectedTool: false)

    // Disclosure state is session-only (@State): QR Code Studio, Unit Converter,
    // and Developer Tools all start collapsed. Manual toggles during the session
    // are preserved; ⌘Q + reopen starts clean.
    @State private var isQRStudioExpanded: Bool = false
    @State private var isUnitConverterExpanded: Bool = false
    @State private var expandedUnitGroups: Set<ConversionCategoryGroup> = []
    @State private var isDevToolsExpanded: Bool = false
    @State private var expandedDevToolGroups: Set<DeveloperToolGroup> = []
    @State private var isJSONModesExpanded: Bool = false
    @State private var isFoldersExpanded: Bool = true

    // Saved Folders modal/alert state
    @State private var folderPendingRename: QRFolder?
    @State private var folderRenameConflict: SidebarFolderRenameConflict?
    @State private var folderPendingDeletion: QRFolder?

    private var selectedTool: ToolSection? {
        selectedDestination.toolSection
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarContent()
        } detail: {
            DetailContainer()
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        }
        .frame(minWidth: 1040, minHeight: 730)
        .background(HostingWindowReader(windowRef: hostingWindowRef))
        .dismissTextFocusOnOutsideClick()
        .onAppear {
            // One-time cleanup of legacy persisted disclosure defaults from
            // earlier @AppStorage versions (no-op if keys are absent).
            for key in ["sidebar.devToolsExpanded", "sidebar.jsonExpanded", "sidebar.base64Expanded", "sidebar.urlExpanded"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
            if let pending = PendingWindowNavigationStore.consume() {
                selectedDestination = .tool(pending.tool)
                if let devTool = pending.developerTool {
                    devToolsViewModel.selectTool(devTool)
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("NavigateToTool"))) { notification in
            let frontmostMain = NSApp.orderedWindows.first { window in
                !(window is NSPanel) && window.canBecomeMain && window.isVisible
            }
            guard Self.shouldHandleToolNavigation(
                notificationObject: notification.object,
                hostingWindow: hostingWindowRef.window,
                frontmostMainWindow: frontmostMain
            ) else {
                return
            }
            if let tool = notification.userInfo?["tool"] as? ToolSection {
                commandTarget = tool
            }
            if let raw = notification.userInfo?["developerTool"] as? String,
               let devTool = DeveloperTool(rawValue: raw) {
                devToolsViewModel.selectTool(devTool)
            }
        }
        .onChange(of: commandTarget) { _, newValue in
            if let newValue {
                selectedDestination = .tool(newValue)
                commandTarget = nil
            }
        }
        .onChange(of: folderPendingRename) { _, pending in
            if pending == nil {
                folderRenameConflict = nil
            }
        }
        .sheet(item: $folderPendingRename) { folder in
            QRNamePromptSheet(
                title: "Rename Folder",
                subtitle: "Update the name for this offline QR folder.",
                fieldLabel: "Folder Name",
                placeholder: "Business Cards",
                initialValue: folder.name,
                confirmLabel: "Save",
                dismissesOnConfirm: false
            ) { newName in
                let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                if let conflict = qrViewModel.existingFolder(named: trimmed, excluding: folder.id) {
                    folderRenameConflict = SidebarFolderRenameConflict(
                        sourceFolder: folder,
                        conflictFolder: conflict,
                        proposedName: trimmed
                    )
                } else {
                    qrViewModel.renameFolder(id: folder.id, newName: trimmed)
                    folderPendingRename = nil
                }
            }
            .alert(
                folderRenameConflict.map { "A folder named \"\($0.conflictFolder.name)\" already exists." } ?? "",
                isPresented: Binding(
                    get: { folderRenameConflict != nil },
                    set: { isPresented in
                        if !isPresented {
                            folderRenameConflict = nil
                        }
                    }
                ),
                presenting: folderRenameConflict
            ) { conflict in
                Button("Cancel", role: .cancel) {
                    folderRenameConflict = nil
                }
                Button("Replace", role: .destructive) {
                    for item in conflict.conflictFolder.items {
                        QRFolderGalleryView.removeCachedThumbnail(for: item)
                    }
                    if selectedDestination == .folder(conflict.conflictFolder.id) {
                        selectedDestination = .folder(conflict.sourceFolder.id)
                    }
                    qrViewModel.renameFolderReplacingDuplicate(
                        id: conflict.sourceFolder.id,
                        newName: conflict.proposedName,
                        replacingFolderID: conflict.conflictFolder.id
                    )
                    folderRenameConflict = nil
                    folderPendingRename = nil
                }
            } message: { conflict in
                let count = conflict.conflictFolder.items.count
                let itemText = count == 1 ? "1 saved item" : "\(count) saved items"
                Text("Folder names must be unique. Replace the existing \"\(conflict.conflictFolder.name)\" folder (permanently deleting its \(itemText)), or cancel to choose a different name?")
            }
        }
        .alert(
            "Delete Folder?",
            isPresented: Binding(
                get: { folderPendingDeletion != nil },
                set: { isPresented in
                    if !isPresented {
                        folderPendingDeletion = nil
                    }
                }
            ),
            presenting: folderPendingDeletion
        ) { folder in
            Button("Cancel", role: .cancel) {
                folderPendingDeletion = nil
            }
            Button("Delete Folder", role: .destructive) {
                deleteFolderAndUpdateSelection(folder)
                folderPendingDeletion = nil
            }
        } message: { folder in
            let itemLabel = folder.items.count == 1 ? "1 saved QR code" : "\(folder.items.count) saved QR codes"
            Text("\"\(folder.name)\" contains \(itemLabel). Deleting it will permanently remove all saved items inside this folder.")
        }
    }

    @ViewBuilder
    private func SidebarContent() -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 4) {
                Text("UTILITIES")
                    .font(PocketTypography.meta.weight(.semibold))
                    .tracking(0.5)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 5)

                qrStudioSection

                unitConverterSection

                developerToolsSection

                if !qrViewModel.folders.isEmpty {
                    foldersSidebarSection
                        .padding(.top, 12)
                }
            }
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var foldersSidebarSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isFoldersExpanded.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Text("FOLDERS")
                        .font(PocketTypography.meta.weight(.semibold))
                        .tracking(0.5)
                        .foregroundColor(.secondary)

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary.opacity(0.75))
                        .rotationEffect(.degrees(isFoldersExpanded ? 90 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFoldersExpanded ? "Collapse Folders" : "Expand Folders")

            if isFoldersExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(qrViewModel.folders) { folder in
                        FolderSidebarRowView(
                            folder: folder,
                            isSelected: selectedDestination == .folder(folder.id),
                            onSelect: {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    selectedDestination = .folder(folder.id)
                                }
                            },
                            onRename: {
                                folderPendingRename = folder
                            },
                            onDelete: {
                                if folder.items.isEmpty {
                                    deleteFolderAndUpdateSelection(folder)
                                } else {
                                    folderPendingDeletion = folder
                                }
                            }
                        )
                    }
                }
                .padding(.horizontal, 6)
            }
        }
    }

    private func deleteFolderAndUpdateSelection(_ folder: QRFolder) {
        for item in folder.items {
            QRFolderGalleryView.removeCachedThumbnail(for: item)
        }
        if selectedDestination == .folder(folder.id) {
            selectedDestination = .tool(.qrCode)
        }
        qrViewModel.deleteFolder(id: folder.id)
    }

    @ViewBuilder
    private var qrStudioSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            QRStudioTopLevelRow(
                isExpanded: isQRStudioExpanded,
                isSelected: selectedTool == .qrCode && !isQRStudioExpanded,
                onChevron: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isQRStudioExpanded.toggle()
                    }
                },
                onActivate: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if selectedTool == .qrCode {
                            isQRStudioExpanded.toggle()
                        } else {
                            selectedDestination = .tool(.qrCode)
                        }
                    }
                }
            )

            if isQRStudioExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(QRType.sidebarTemplates) { template in
                        QRTemplateRowView(
                            template: template,
                            isSelected: selectedTool == .qrCode && qrViewModel.selectedType == template
                        ) {
                            qrViewModel.selectedType = template
                            if selectedTool != .qrCode {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedDestination = .tool(.qrCode)
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 6)
    }

    @ViewBuilder
    private var unitConverterSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            UnitConverterTopLevelRow(
                isExpanded: isUnitConverterExpanded,
                isSelected: selectedTool == .unitConverter && !isUnitConverterExpanded,
                onChevron: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isUnitConverterExpanded.toggle()
                    }
                },
                onActivate: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if selectedTool == .unitConverter {
                            isUnitConverterExpanded.toggle()
                        } else {
                            selectedDestination = .tool(.unitConverter)
                        }
                    }
                }
            )

            if isUnitConverterExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(ConversionCategoryGroup.allCases) { group in
                        let isGroupExpanded = expandedUnitGroups.contains(group)
                        let categories = ConversionCategory.allCases.filter { $0.group == group }

                        VStack(alignment: .leading, spacing: 2) {
                            UnitCategoryGroupRowView(
                                group: group,
                                icon: unitGroupIcon(for: group),
                                isExpanded: isGroupExpanded,
                                isSelected: selectedTool == .unitConverter
                                    && unitViewModel.selectedCategory.group == group,
                                onChevron: {
                                    toggleUnitGroupExpansion(group)
                                },
                                onSelect: {
                                    if unitViewModel.selectedCategory.group != group,
                                       let firstCategory = ConversionCategory.allCases.first(where: { $0.group == group }) {
                                        unitViewModel.selectedCategory = firstCategory
                                    }
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        selectedDestination = .tool(.unitConverter)
                                    }
                                }
                            )

                            if isGroupExpanded {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(categories) { category in
                                        UnitCategoryRowView(
                                            category: category,
                                            isSelected: selectedTool == .unitConverter
                                                && unitViewModel.selectedCategory == category
                                        ) {
                                            unitViewModel.selectedCategory = category
                                            if selectedTool != .unitConverter {
                                                withAnimation(.easeInOut(duration: 0.2)) {
                                                    selectedDestination = .tool(.unitConverter)
                                                }
                                            }
                                        }
                                    }
                                }
                                .padding(.leading, 22)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 6)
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

    @ViewBuilder
    private var developerToolsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            DevToolsTopLevelRow(
                isExpanded: isDevToolsExpanded,
                isSelected: selectedTool == .textTools && !isDevToolsExpanded,
                onChevron: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isDevToolsExpanded.toggle()
                    }
                },
                onActivate: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if selectedTool == .textTools {
                            isDevToolsExpanded.toggle()
                        } else {
                            selectedDestination = .tool(.textTools)
                        }
                    }
                }
            )

            if isDevToolsExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    if !devToolsViewModel.pinnedTools.isEmpty {
                        pinnedDevToolsSidebarSubgroup
                    }

                    ForEach(DeveloperToolGroup.allCases) { group in
                        devToolGroupSection(for: group)
                    }
                }
            }
        }
        .padding(.horizontal, 6)
    }

    @ViewBuilder
    private var pinnedDevToolsSidebarSubgroup: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: "star.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(.orange)
                Text("PINNED")
                    .font(PocketTypography.helper.weight(.semibold))
                    .tracking(0.5)
                    .foregroundColor(.secondary)
                Spacer(minLength: 4)
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .padding(.top, 4)
            .padding(.bottom, 2)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(devToolsViewModel.pinnedTools) { tool in
                    DevToolItemRowView(
                        tool: tool,
                        isPinned: true,
                        isSelected: selectedTool == .textTools
                            && devToolsViewModel.selectedTool == tool
                    ) {
                        selectDeveloperTool(tool)
                    }
                }
            }
            .padding(.leading, 14)

            Divider()
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func devToolGroupSection(for group: DeveloperToolGroup) -> some View {
        let isGroupExpanded = expandedDevToolGroups.contains(group)
        let tools = DeveloperTool.tools(in: group)

        VStack(alignment: .leading, spacing: 2) {
            DevToolGroupRowView(
                group: group,
                isExpanded: isGroupExpanded,
                isSelected: selectedTool == .textTools
                    && devToolsViewModel.selectedTool.group == group,
                onChevron: {
                    toggleDevToolGroupExpansion(group)
                },
                onSelect: {
                    if devToolsViewModel.selectedTool.group != group,
                       let firstTool = tools.first {
                        devToolsViewModel.selectTool(firstTool)
                    }
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selectedDestination = .tool(.textTools)
                    }
                }
            )

            if isGroupExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(tools) { tool in
                        if tool == .json {
                            VStack(alignment: .leading, spacing: 2) {
                                DevJSONExpandableToolRowView(
                                    isExpanded: isJSONModesExpanded,
                                    isPinned: devToolsViewModel.isToolPinned(.json),
                                    isSelected: selectedTool == .textTools
                                        && devToolsViewModel.selectedTool == .json
                                        && !isJSONModesExpanded,
                                    isActiveParent: selectedTool == .textTools
                                        && devToolsViewModel.selectedTool == .json,
                                    onChevron: {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            isJSONModesExpanded.toggle()
                                        }
                                    },
                                    onSelect: {
                                        selectDeveloperTool(.json)
                                    }
                                )

                                if isJSONModesExpanded {
                                    VStack(alignment: .leading, spacing: 2) {
                                        ForEach(JSONStudioMode.allCases) { jsonMode in
                                            DevJSONModeRowView(
                                                mode: jsonMode,
                                                isSelected: selectedTool == .textTools
                                                    && devToolsViewModel.selectedTool == .json
                                                    && devToolsViewModel.selectedJSONMode == jsonMode
                                            ) {
                                                devToolsViewModel.selectedJSONMode = jsonMode
                                                selectDeveloperTool(.json)
                                            }
                                        }
                                    }
                                    .padding(.leading, 20)
                                }
                            }
                        } else {
                            DevToolItemRowView(
                                tool: tool,
                                isPinned: devToolsViewModel.isToolPinned(tool),
                                isSelected: selectedTool == .textTools
                                    && devToolsViewModel.selectedTool == tool
                            ) {
                                selectDeveloperTool(tool)
                            }
                        }
                    }
                }
                .padding(.leading, 22)
            }
        }
    }

    private func toggleDevToolGroupExpansion(_ group: DeveloperToolGroup) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if expandedDevToolGroups.contains(group) {
                expandedDevToolGroups.remove(group)
            } else {
                expandedDevToolGroups.insert(group)
            }
        }
    }

    private func selectDeveloperTool(_ tool: DeveloperTool) {
        devToolsViewModel.selectTool(tool)
        if selectedTool != .textTools {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedDestination = .tool(.textTools)
            }
        }
    }

    @ViewBuilder
    private func DetailContainer() -> some View {
        switch selectedDestination {
        case .tool(let tool):
            selectedToolView(tool)
        case .folder(let folderID):
            if let folder = qrViewModel.folders.first(where: { $0.id == folderID }) {
                QRFolderGalleryView(
                    viewModel: qrViewModel,
                    folder: folder,
                    onOpenInStudio: { item in
                        qrViewModel.openSavedQR(item)
                        selectedDestination = .tool(.qrCode)
                    },
                    onCreateNewQR: {
                        selectedDestination = .tool(.qrCode)
                    }
                )
            } else {
                QRCodeStudioView(viewModel: qrViewModel)
            }
        }
    }

    @ViewBuilder
    private func selectedToolView(_ tool: ToolSection) -> some View {
        switch tool {
        case .qrCode: QRCodeStudioView(viewModel: qrViewModel)
        case .unitConverter: UnitConverterView(viewModel: unitViewModel)
        case .textTools: DeveloperToolsStudioView(workspace: devToolsViewModel)
        }
    }

    /// Determines whether this `ContentView` instance should act on an incoming
    /// `NavigateToTool` notification so multi-window sessions only mutate the
    /// intended/active window.
    static func shouldHandleToolNavigation(
        notificationObject: Any?,
        hostingWindow: NSWindow?,
        frontmostMainWindow: NSWindow?
    ) -> Bool {
        if let targetWindow = notificationObject as? NSWindow {
            return hostingWindow === targetWindow
        }
        guard let hostingWindow else { return false }
        if hostingWindow.isKeyWindow || hostingWindow.isMainWindow {
            return true
        }
        return frontmostMainWindow === hostingWindow
    }
}

// MARK: - Saved Folder Sidebar Row

private struct SidebarFolderRenameConflict: Identifiable {
    let id = UUID()
    let sourceFolder: QRFolder
    let conflictFolder: QRFolder
    let proposedName: String
}

private struct FolderSidebarRowView: View {
    let folder: QRFolder
    let isSelected: Bool
    let onSelect: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: "folder")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(isSelected ? .white : .secondary)
                    .frame(width: 18, alignment: .center)

                Text(folder.name)
                    .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                Text("\(folder.items.count)")
                    .font(PocketTypography.monoMeta)
                    .foregroundColor(isSelected ? .white.opacity(0.88) : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule()
                            .fill(isSelected ? Color.white.opacity(0.20) : Color.primary.opacity(0.07))
                    )
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear))
            )
        }
        .buttonStyle(.plain)
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button {
                onRename()
            } label: {
                Label("Rename Folder...", systemImage: "pencil")
            }

            Divider()

            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Delete Folder", systemImage: "trash")
            }
        }
        .accessibilityLabel("\(folder.name) folder, \(folder.items.count) items")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// Sidebar Row Views

struct QRStudioTopLevelRow: View {
    let isExpanded: Bool
    let isSelected: Bool
    let onChevron: () -> Void
    let onActivate: () -> Void
    @State private var isHovered = false
    @State private var isChevronHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse QR Code Studio" : "Expand QR Code Studio")

            Button(action: onActivate) {
                HStack(spacing: 10) {
                    Image(systemName: ToolSection.qrCode.icon)
                        .font(.system(size: 14))
                    Text(ToolSection.qrCode.rawValue)
                        .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.controlMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                    Spacer()
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear)))
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
    }
}

struct QRTemplateRowView: View {
    let template: QRType
    let isSelected: Bool
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: template.sidebarIcon)
                    .font(.system(size: 13))
                    .frame(width: 18, alignment: .center)
                Text(template.displayTitle)
                    .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
                Spacer()
            }
            .contentShape(Rectangle())
            .padding(.leading, 28)
            .padding(.trailing, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear))
            )
        }
        .buttonStyle(.plain)
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(template.displayTitle) QR template")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct UnitConverterTopLevelRow: View {
    let isExpanded: Bool
    let isSelected: Bool
    let onChevron: () -> Void
    let onActivate: () -> Void
    @State private var isHovered = false
    @State private var isChevronHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse Unit Converter" : "Expand Unit Converter")

            Button(action: onActivate) {
                HStack(spacing: 10) {
                    Image(systemName: ToolSection.unitConverter.icon)
                        .font(.system(size: 14))
                    Text(ToolSection.unitConverter.rawValue)
                        .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.controlMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear))
        )
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
    }
}

private struct UnitCategoryGroupRowView: View {
    let group: ConversionCategoryGroup
    let icon: String
    let isExpanded: Bool
    let isSelected: Bool
    let onChevron: () -> Void
    let onSelect: () -> Void
    @State private var isHovered = false
    @State private var isChevronHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse \(group.rawValue)" : "Expand \(group.rawValue)")

            Button(action: onSelect) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 12.5))
                        .foregroundColor(isSelected ? .white : .secondary)
                        .frame(width: 18, alignment: .center)
                    Text(group.rawValue)
                        .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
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
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: category.icon)
                    .font(.system(size: 12.5))
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .frame(width: 18, alignment: .center)
                Text(category.rawValue)
                    .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
                Spacer()
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.primary.opacity(0.12)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
        }
        .buttonStyle(.plain)
        .foregroundColor(.primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(category.rawValue) unit converter category")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct DevToolsTopLevelRow: View {
    let isExpanded: Bool
    let isSelected: Bool
    let onChevron: () -> Void
    let onActivate: () -> Void
    @State private var isHovered = false
    @State private var isChevronHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse Developer Tools" : "Expand Developer Tools")

            Button(action: onActivate) {
                HStack(spacing: 10) {
                    Image(systemName: ToolSection.textTools.icon)
                        .font(.system(size: 14))
                    Text(ToolSection.textTools.rawValue)
                        .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.controlMedium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                    Spacer()
                }
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear)))
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
    }
}

private struct DevToolGroupRowView: View {
    let group: DeveloperToolGroup
    let isExpanded: Bool
    let isSelected: Bool
    let onChevron: () -> Void
    let onSelect: () -> Void
    @State private var isHovered = false
    @State private var isChevronHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? .white.opacity(0.85) : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse \(group.rawValue)" : "Expand \(group.rawValue)")

            Button(action: onSelect) {
                HStack(spacing: 8) {
                    Image(systemName: group.icon)
                        .font(.system(size: 12.5))
                        .foregroundColor(isSelected ? .white : .secondary)
                        .frame(width: 18, alignment: .center)
                    Text(group.rawValue)
                        .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor : (isHovered ? Color.primary.opacity(0.08) : Color.clear))
        )
        .foregroundColor(isSelected ? .white : .primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(group.rawValue) developer tool group")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct DevJSONExpandableToolRowView: View {
    let isExpanded: Bool
    let isPinned: Bool
    let isSelected: Bool
    let isActiveParent: Bool
    let onChevron: () -> Void
    let onSelect: () -> Void
    @State private var isHovered = false
    @State private var isChevronHovered = false

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onChevron) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 20, height: 22)
                    .contentShape(Rectangle())
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(isChevronHovered ? Color.primary.opacity(0.08) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
            .accessibilityLabel(isExpanded ? "Collapse JSON modes" : "Expand JSON modes")

            Button(action: onSelect) {
                HStack(spacing: 8) {
                    Image(systemName: DeveloperTool.json.icon)
                        .font(.system(size: 12.5))
                        .foregroundColor(isSelected || isActiveParent ? .primary : .secondary)
                        .frame(width: 18, alignment: .center)
                    Text(DeveloperTool.json.shortName)
                        .font(
                            isSelected || isActiveParent
                                ? PocketTypography.controlMedium.weight(.semibold)
                                : PocketTypography.control
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.88)
                    Spacer(minLength: 4)
                    if isPinned {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.orange.opacity(0.85))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 4)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    isSelected
                        ? Color.primary.opacity(0.12)
                        : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                )
        )
        .foregroundColor(.primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(DeveloperTool.json.rawValue) developer tool")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct DevJSONModeRowView: View {
    let mode: JSONStudioMode
    let isSelected: Bool
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 7) {
                Image(systemName: mode.icon)
                    .font(.system(size: 11.5))
                    .foregroundColor(isSelected ? .accentColor : .secondary)
                    .frame(width: 16, alignment: .center)
                Text(mode.rawValue)
                    .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
                Spacer(minLength: 4)
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.primary.opacity(0.12)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
        }
        .buttonStyle(.plain)
        .foregroundColor(.primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(mode.rawValue) JSON mode")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct DevToolItemRowView: View {
    let tool: DeveloperTool
    let isPinned: Bool
    let isSelected: Bool
    let onSelect: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: tool.icon)
                    .font(.system(size: 12.5))
                    .foregroundColor(isSelected ? .primary : .secondary)
                    .frame(width: 18, alignment: .center)
                Text(tool.shortName)
                    .font(isSelected ? PocketTypography.controlMedium.weight(.semibold) : PocketTypography.control)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)
                Spacer(minLength: 4)
                if isPinned {
                    Image(systemName: "star.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.orange.opacity(0.85))
                }
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.primary.opacity(0.12)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
        }
        .buttonStyle(.plain)
        .foregroundColor(.primary)
        .onHover { isHovered = $0 }
        .animation(.easeInOut(duration: 0.16), value: isSelected)
        .accessibilityLabel("\(tool.rawValue) developer tool")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    ContentView()
}
