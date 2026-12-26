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
        QRCodeService.cleanupTemporaryShareFiles()
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView()
                .frame(minWidth: 1040, minHeight: 730)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                AboutPocketKitCommandButton()
            }
            SidebarCommands()
            QRStudioCommands()
            UnitConverterCommands()
            DeveloperToolsCommands()
            CommandMenu("Tools") {
                Button("QR Code Studio") {
                    postToolNavigation(.qrCode)
                }.keyboardShortcut("1", modifiers: .command)
                Button("Smart Unit Converter") {
                    postToolNavigation(.unitConverter)
                }.keyboardShortcut("2", modifiers: .command)
                Button("Developer Tools") {
                    postToolNavigation(.textTools)
                }.keyboardShortcut("3", modifiers: .command)
            }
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

    private func postToolNavigation(_ tool: ToolSection) {
        let activeWindow = NSApp.keyWindow ?? NSApp.mainWindow
        NotificationCenter.default.post(
            name: Notification.Name("NavigateToTool"),
            object: activeWindow,
            userInfo: ["tool": tool]
        )
    }
}

private struct QRStudioCommands: Commands {
    @FocusedValue(\.qrStudioCommandTarget) private var target
    @FocusedValue(\.unitConverterCommandTarget) private var unitTarget
    @FocusedValue(\.developerToolsCommandTarget) private var devToolsTarget

    private var canExportOrPrint: Bool {
        target?.canExportOrPrint ?? false
    }

    private var canResetVisualStyle: Bool {
        target?.canResetVisualStyle ?? false
    }

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            if let unitTarget {
                Button("Save Conversion to History") {
                    unitTarget.saveToHistory()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!unitTarget.canSave)
            } else {
                Button("Save QR as PNG...") {
                    target?.savePNG()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!canExportOrPrint)

                Button("Save QR Style Preset...") {
                    target?.viewModel?.presentSavePresetSheet()
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(target == nil)

                Divider()

                Button("Batch Export QR Codes...") {
                    target?.viewModel?.presentBatchExportSheet()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])
                .disabled(target?.viewModel == nil)
            }
        }

        CommandGroup(replacing: .printItem) {
            Button("Print QR Code...") {
                target?.printQRCode()
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(!canExportOrPrint)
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
            } else {
                Button("Copy QR Image") {
                    target?.copyQRImage()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!canExportOrPrint)

                Button("Paste & Decode QR Image") {
                    target?.pasteAndDecodeQRImage()
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])
                .disabled(target == nil)

                Divider()

                Button("Reset QR Style") {
                    target?.resetVisualStyle()
                }
                .disabled(!canResetVisualStyle)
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
            } else {
                Button("Show QR History") {
                    target?.viewModel?.toggleHistoryPopover()
                }
                .keyboardShortcut("y", modifiers: .command)
                .disabled(target == nil)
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
