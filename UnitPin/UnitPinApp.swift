//
//  UnitPinApp.swift
//  UnitPin
//
//  Created by Md. Omar Faruk on 12/6/26.
//

import AppKit
import SwiftUI

@main
struct UnitPinApp: App {
    @AppStorage(TouchErgonomics.storageKey) private var touchComfortEnabled = false
    @StateObject private var touchscreenCapability = TouchscreenCapabilityMonitor()

    private var effectiveTouchComfortEnabled: Bool {
        TouchErgonomics.resolveEffectiveTouchComfort(
            userPreference: touchComfortEnabled,
            isTouchscreenSupported: touchscreenCapability.isTouchscreenSupported
        )
    }

    private var gatedTouchComfortBinding: Binding<Bool> {
        Binding(
            get: { effectiveTouchComfortEnabled },
            set: { newValue in
                guard touchscreenCapability.isTouchscreenSupported else { return }
                touchComfortEnabled = newValue
            }
        )
    }

    var body: some Scene {
        WindowGroup(id: UnitPinNavigation.mainWindowID) {
            ContentView()
                .environment(\.touchComfortEnabled, effectiveTouchComfortEnabled)
                .environment(\.isTouchscreenHardwareSupported, touchscreenCapability.isTouchscreenSupported)
                .frame(
                    minWidth: UnitPinNavigation.mainWindowMinSize.width,
                    minHeight: UnitPinNavigation.mainWindowMinSize.height
                )
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                AboutUnitPinCommandButton()
            }
            SidebarCommands()
            TouchErgonomicsCommands(
                touchComfortEnabled: gatedTouchComfortBinding,
                isTouchscreenSupported: touchscreenCapability.isTouchscreenSupported
            )
            UnitConverterCommands()
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1120, height: 760)

        // Single-instance About window (a `Window` scene never duplicates).
        Window("About UnitPin", id: AboutUnitPinView.windowID) {
            AboutUnitPinView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(UnitPoint(x: 0.5, y: 0.30))
        .windowBackgroundDragBehavior(.enabled)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        MenuBarExtra("UnitPin", systemImage: "arrow.left.arrow.right") {
            MenuBarQuickAccessView()
                .environment(\.touchComfortEnabled, effectiveTouchComfortEnabled)
                .environment(\.isTouchscreenHardwareSupported, touchscreenCapability.isTouchscreenSupported)
        }
        .menuBarExtraStyle(.window)

        Settings {
            UnitPinSettingsView(
                touchComfortEnabled: gatedTouchComfortBinding,
                isTouchscreenSupported: touchscreenCapability.isTouchscreenSupported
            )
            .environment(\.touchComfortEnabled, effectiveTouchComfortEnabled)
            .environment(\.isTouchscreenHardwareSupported, touchscreenCapability.isTouchscreenSupported)
        }
    }
}

private struct TouchErgonomicsCommands: Commands {
    @Binding var touchComfortEnabled: Bool
    let isTouchscreenSupported: Bool

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Divider()
            Toggle("Touch Comfort Spacing", isOn: $touchComfortEnabled)
                .disabled(!isTouchscreenSupported)
        }
    }
}

private struct UnitPinSettingsView: View {
    @Binding var touchComfortEnabled: Bool
    let isTouchscreenSupported: Bool

    var body: some View {
        Form {
            Section("Interaction") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Touch Comfort Spacing", isOn: $touchComfortEnabled)
                        .disabled(!isTouchscreenSupported)

                    Text(helperCopy)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 176)
    }

    private var helperCopy: String {
        if isTouchscreenSupported {
            return "Invisible fingertip hit targets and hover-free actions are always active. Turn on Touch Comfort Spacing for visibly roomier rows and spacing during direct touchscreen use."
        }
        return "Requires a Mac with a touchscreen display. Invisible fingertip hit zones and hover-free actions remain active automatically."
    }
}

private struct UnitConverterCommands: Commands {
    @FocusedValue(\.unitConverterCommandTarget) private var unitTarget

    var body: some Commands {
        CommandGroup(after: .saveItem) {
            if let unitTarget {
                Button("Save Conversion to History") {
                    unitTarget.saveToHistory()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!unitTarget.canSave)
            } else {
                // Omit keyboard shortcuts while the main converter window is inactive
                // (e.g. About or Settings window) so disabled commands never hijack ⌘S.
                Button("Save Conversion to History") {}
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
            } else {
                Button("Copy Converted Value") {}
                    .disabled(true)

                Button("Copy Conversion Equation") {}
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
            } else {
                Button("Show Conversion History") {}
                    .disabled(true)
            }
        }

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

                Button("UnitPin Guide") {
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
                // Omit keyboard shortcuts while the converter window is inactive so
                // disabled items never hijack shortcuts in sheets, Settings, or About.
                Button("Focus Smart Quick Bar") {}
                    .disabled(true)

                Button("Swap Units") {}
                    .disabled(true)

                Button("Pin / Unpin Current Pair") {}
                    .disabled(true)

                Divider()

                Button("Show Pinned Pairs") {}
                    .disabled(true)

                Button("UnitPin Guide") {}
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
