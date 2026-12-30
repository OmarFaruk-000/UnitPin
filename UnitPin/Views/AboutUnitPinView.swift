//
//  AboutUnitPinView.swift
//  UnitPin
//
//  Native "About UnitPin" window content and menu command.
//

import AppKit
import SwiftUI

/// Reads the marketing version and build number from the bundle's Info.plist.
nonisolated struct AppVersionInfo: Equatable, Sendable {
    let version: String
    let build: String

    nonisolated init(version: String?, build: String?) {
        let trimmedVersion = version?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedBuild = build?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.version = trimmedVersion.isEmpty ? "1.0.1" : trimmedVersion
        self.build = trimmedBuild.isEmpty ? "1" : trimmedBuild
    }

    nonisolated init(bundle: Bundle = .main) {
        let info = bundle.infoDictionary
        self.init(
            version: info?["CFBundleShortVersionString"] as? String,
            build: info?["CFBundleVersion"] as? String
        )
    }

    nonisolated var displayString: String { "Version \(version) (\(build))" }
}

/// Ultra-minimalist single-instance About window (280×200 pt).
struct AboutUnitPinView: View {
    nonisolated static let windowID = "about-unitpin"
    nonisolated static let windowSize = CGSize(width: 280, height: 200)
    nonisolated static let appName = "UnitPin"
    nonisolated static let subtitle = "Fast Offline Unit Converter"
    nonisolated static let copyright = "© 2026 Lornwell Software"

    @Environment(\.dismiss) private var dismiss

    private let versionInfo = AppVersionInfo()

    private var appIconImage: NSImage {
        NSApp?.applicationIconImage ?? NSImage()
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: appIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)

            Text(Self.appName)
                .font(.title3.bold())
                .padding(.top, 8)

            Text(Self.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            Text(versionInfo.displayString)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.top, 6)

            Text(Self.copyright)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 16)
        .frame(width: Self.windowSize.width, height: Self.windowSize.height)
        .background(AboutWindowConfigurator())
        .background {
            Button("Close About") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .frame(width: 0, height: 0)
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Configures the host `NSWindow` of the About panel on `@MainActor`:
/// assigns a stable window identifier, disables minimize/zoom buttons,
/// and places the window once at AppKit's native optical center.
private struct AboutWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> AboutWindowConfiguratorView {
        AboutWindowConfiguratorView()
    }

    func updateNSView(_ nsView: AboutWindowConfiguratorView, context: Context) {}
}

@MainActor
private final class AboutWindowConfiguratorView: NSView {
    private var centeredWindowID: ObjectIdentifier?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        configure(window)

        let targetWindowID = ObjectIdentifier(window)
        let shouldCenter = (centeredWindowID != targetWindowID)

        Task { @MainActor [weak self] in
            guard let self, let window = self.window else { return }
            self.configure(window)
            if shouldCenter,
               ObjectIdentifier(window) == targetWindowID,
               self.centeredWindowID != targetWindowID {
                self.centeredWindowID = targetWindowID
                window.center()
            }
        }
    }

    private func configure(_ window: NSWindow) {
        if window.identifier == nil {
            window.identifier = NSUserInterfaceItemIdentifier(AboutUnitPinView.windowID)
        }
        window.standardWindowButton(.miniaturizeButton)?.isEnabled = false
        window.standardWindowButton(.zoomButton)?.isEnabled = false
    }
}

/// Replacement for the standard "About UnitPin" menu item. `openWindow(id:)` on a
/// `Window` scene focuses the existing window instead of spawning a duplicate.
struct AboutUnitPinCommandButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("About UnitPin") {
            openWindow(id: AboutUnitPinView.windowID)
        }
    }
}

#Preview {
    AboutUnitPinView()
}
