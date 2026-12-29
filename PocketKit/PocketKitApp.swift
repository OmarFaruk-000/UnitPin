//
//  PocketKitApp.swift
//  PocketKit
//
//  Created by Md. Omar Faruk on 12/6/26.
//

import AppKit
import SwiftUI

@main
struct PocketKitApp: App {
    init() {
        Task.detached(priority: .utility) {
            QRCodeService.cleanupTemporaryShareFiles()
        }
    }

    var body: some Scene {
        WindowGroup(id: PocketKitNavigation.mainWindowID) {
            ContentView()
                .frame(
                    minWidth: PocketKitNavigation.mainWindowMinSize.width,
                    minHeight: PocketKitNavigation.mainWindowMinSize.height
                )
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                AboutPocketKitCommandButton()
            }
            SidebarCommands()
            QRStudioCommands()
            UnitConverterCommands()
            DeveloperToolsCommands()
            ToolsMenuCommands()
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1120, height: 760)

        // Single-instance About window (a `Window` scene never duplicates).
        Window("About PocketKit", id: AboutPocketKitView.windowID) {
            AboutPocketKitView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(UnitPoint(x: 0.5, y: 0.30))
        .windowBackgroundDragBehavior(.enabled)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        MenuBarExtra("PocketKit", systemImage: "wrench.and.screwdriver") {
            MenuBarQuickAccessView()
        }
        .menuBarExtraStyle(.window)
    }
}

private struct ToolsMenuCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandMenu("Tools") {
            Button("QR Code Studio") {
                navigateToTool(.qrCode)
            }
            .keyboardShortcut("1", modifiers: .command)

            Button("Smart Unit Converter") {
                navigateToTool(.unitConverter)
            }
            .keyboardShortcut("2", modifiers: .command)

            Button("Developer Tools") {
                navigateToTool(.textTools)
            }
            .keyboardShortcut("3", modifiers: .command)
        }
    }

    @MainActor
    private func navigateToTool(_ tool: ToolSection) {
        let activeWindow = NSApp.keyWindow ?? NSApp.mainWindow
        if let resolvedMainWindow = MainWindowRegistry.resolveOwningMainWindow(for: activeWindow) {
            if resolvedMainWindow.isMiniaturized {
                resolvedMainWindow.deminiaturize(nil)
            }
            if let activeWindow {
                if !isWindow(activeWindow, ownedBy: resolvedMainWindow) {
                    resolvedMainWindow.makeKeyAndOrderFront(nil)
                }
            } else {
                resolvedMainWindow.makeKeyAndOrderFront(nil)
            }
            NotificationCenter.default.post(
                name: PocketKitNavigation.navigateToToolNotification,
                object: resolvedMainWindow,
                userInfo: [PocketKitNavigation.toolUserInfoKey: tool]
            )
        } else {
            PendingWindowNavigationStore.enqueue(tool: tool)
            openWindow(id: PocketKitNavigation.mainWindowID)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @MainActor
    private func isWindow(_ window: NSWindow, ownedBy mainWindow: NSWindow) -> Bool {
        var current: NSWindow? = window
        var visited = Set<ObjectIdentifier>()
        while let candidate = current {
            let id = ObjectIdentifier(candidate)
            guard visited.insert(id).inserted else { break }
            if candidate === mainWindow {
                return true
            }
            current = candidate.sheetParent ?? candidate.parent
        }
        return false
    }
}

private struct QRStudioCommands: Commands {
    @FocusedValue(\.qrStudioCommandTarget) private var target
    @FocusedValue(\.unitConverterCommandTarget) private var unitTarget
    @FocusedValue(\.developerToolsCommandTarget) private var devToolsTarget

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            if let unitTarget {
                Button("Save Conversion to History") {
                    unitTarget.saveToHistory()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!unitTarget.canSave)
            } else if let target {
                Button("Save QR as PNG...") {
                    target.savePNG()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!target.canExportOrPrint)

                Button("Save QR Style Preset...") {
                    target.viewModel?.presentSavePresetSheet()
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(target.viewModel == nil)

                Divider()

                Button("Batch Export QR Codes...") {
                    target.viewModel?.presentBatchExportSheet()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(target.viewModel == nil)
            } else {
                // Omit keyboard shortcuts while QR Code Studio is inactive so
                // disabled QR commands never hijack ⌘S, ⌥⌘S, or ⇧⌘B in other
                // workspaces, sheets, or the About window.
                Button("Save QR as PNG...") {}
                    .disabled(true)

                Button("Save QR Style Preset...") {}
                    .disabled(true)

                Divider()

                Button("Batch Export QR Codes...") {}
                    .disabled(true)
            }
        }

        CommandGroup(replacing: .printItem) {
            if let target {
                Button("Print QR Code...") {
                    target.printQRCode()
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(!target.canExportOrPrint)
            } else {
                Button("Print QR Code...") {}
                    .disabled(true)
            }
        }

        CommandGroup(after: .pasteboard) {
            Divider()

            if let unitTarget {
                Button("Copy Converted Value") {
                    unitTarget.copyResult()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!unitTarget.canCopyResult)

                Button("Copy Conversion Equation") {
                    unitTarget.copyEquation()
                }
                .keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(!unitTarget.canCopyResult)
            } else if let devToolsTarget {
                Button("Smart Paste from Clipboard") {
                    devToolsTarget.smartPasteFromClipboard()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])
            } else if let target {
                Button("Copy QR Image") {
                    target.copyQRImage()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!target.canExportOrPrint)

                Button("Paste & Decode QR Image") {
                    target.pasteAndDecodeQRImage()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Divider()

                Button("Reset QR Style") {
                    target.resetVisualStyle()
                }
                .disabled(!target.canResetVisualStyle)
            } else {
                Button("Copy QR Image") {}
                    .disabled(true)

                Button("Paste & Decode QR Image") {}
                    .disabled(true)

                Divider()

                Button("Reset QR Style") {}
                    .disabled(true)
            }
        }

        CommandGroup(after: .sidebar) {
            Divider()

            if let unitTarget {
                Button("Show Conversion History") {
                    unitTarget.toggleHistory()
                }
                .keyboardShortcut("y", modifiers: .command)
            } else if let devToolsTarget {
                Button("Show Developer History") {
                    devToolsTarget.toggleHistory()
                }
                .keyboardShortcut("y", modifiers: .command)
            } else if let target {
                Button("Show QR History") {
                    target.viewModel?.toggleHistoryPopover()
                }
                .keyboardShortcut("y", modifiers: .command)
                .disabled(target.viewModel == nil)
            } else {
                Button("Show QR History") {}
                    .disabled(true)
            }
        }
    }
}

private struct UnitConverterCommands: Commands {
    @FocusedValue(\.unitConverterCommandTarget) private var unitTarget

    var body: some Commands {
        CommandMenu("Converter") {
            if let unitTarget {
                Button("Focus Smart Quick Bar") {
                    unitTarget.focusSmartBar()
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Swap Units") {
                    unitTarget.swapUnits()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!unitTarget.canSwap)

                Button("Pin / Unpin Current Pair") {
                    unitTarget.togglePin()
                }
                .keyboardShortcut("d", modifiers: .command)

                Divider()

                Button("Show Pinned Pairs") {
                    unitTarget.toggleFavorites()
                }
                .keyboardShortcut("p", modifiers: [.command, .option])

                Button("Unit Converter Guide") {
                    unitTarget.toggleGuide()
                }
                .keyboardShortcut("g", modifiers: [.command, .option])

                Divider()

                Button("Undo Conversion") {
                    unitTarget.undo()
                }
                .disabled(!unitTarget.canUndo)

                Button("Redo Conversion") {
                    unitTarget.redo()
                }
                .disabled(!unitTarget.canRedo)
            } else {
                // Omit keyboard shortcuts while Unit Converter is inactive so
                // disabled items (especially ⌘K, ⌘D, ⌥⌘G) never hijack active
                // shortcuts in Developer Tools or QR Code Studio.
                Button("Focus Smart Quick Bar") {}
                    .disabled(true)

                Button("Swap Units") {}
                    .disabled(true)

                Button("Pin / Unpin Current Pair") {}
                    .disabled(true)

                Divider()

                Button("Show Pinned Pairs") {}
                    .disabled(true)

                Button("Unit Converter Guide") {}
                    .disabled(true)

                Divider()

                Button("Undo Conversion") {}
                    .disabled(true)

                Button("Redo Conversion") {}
                    .disabled(true)
            }
        }
    }
}

private struct DeveloperToolsCommands: Commands {
    @FocusedValue(\.developerToolsCommandTarget) private var devToolsTarget

    var body: some Commands {
        CommandMenu("Developer") {
            if let devToolsTarget {
                Button("Focus Quick Jump") {
                    devToolsTarget.focusQuickJump()
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Smart Paste from Clipboard") {
                    devToolsTarget.smartPasteFromClipboard()
                }

                Button("Pin / Unpin Current Tool") {
                    devToolsTarget.togglePin()
                }
                .keyboardShortcut("d", modifiers: .command)

                Divider()

                Button("Show Developer History") {
                    devToolsTarget.toggleHistory()
                }

                Button("Show Snippets") {
                    devToolsTarget.toggleSnippets()
                }

                Button("Developer Tools Guide") {
                    devToolsTarget.toggleGuide()
                }
                .keyboardShortcut("g", modifiers: [.command, .option])
            } else {
                Button("Focus Quick Jump") {}
                    .disabled(true)

                Button("Smart Paste from Clipboard") {}
                    .disabled(true)

                Button("Pin / Unpin Current Tool") {}
                    .disabled(true)

                Divider()

                Button("Show Developer History") {}
                    .disabled(true)

                Button("Show Snippets") {}
                    .disabled(true)

                Button("Developer Tools Guide") {}
                    .disabled(true)
            }
        }
    }
}
