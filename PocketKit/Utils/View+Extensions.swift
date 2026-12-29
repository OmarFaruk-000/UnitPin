//
//  View+Extensions.swift
//  PocketKit
//

import SwiftUI

// MARK: - Centralized App-Wide Typography Scale

/// Standardized macOS typography tokens shared across all PocketKit workspaces.
/// Pure `SwiftUI.Font` definitions with zero view-layer dependencies so both the
/// app target and `PocketKitCore` SwiftPM tests compile cleanly.
enum PocketTypography {
    /// Card & sheet headers (`Social`, `Inspector`, `Export Resolution`, `Batch QR Export`, template & tool titles).
    static let cardTitle: Font = .system(size: 15, weight: .semibold)
    /// Sub-section headers (`My Presets`, `Quick Brand Kit`, form group headers).
    static let sectionTitle: Font = .system(size: 13.5, weight: .semibold)
    /// Form & Inspector labels (`Foreground`, `Background`, `Modules`, `Eyes`, `Quiet Zone`, `Error Correction`, input field labels).
    static let fieldLabel: Font = .system(size: 12.5, weight: .medium)
    /// Text fields, pickers, standard body copy, sidebar items.
    static let control: Font = .system(size: 13, weight: .regular)
    /// Action buttons, preset tiles, resolution buttons, Quick Brand Kit buttons.
    static let controlMedium: Font = .system(size: 13, weight: .medium)
    /// Secondary hints, compatibility strips, History privacy notice.
    static let helper: Font = .system(size: 11.5, weight: .regular)
    /// Status badge, secondary metadata, tabular counters.
    static let meta: Font = .system(size: 11.5, weight: .medium)
    /// Monospaced metadata pills (`EC: M`, `1024 px`, `32 bytes`), generated link preview, tabular counters.
    static let monoMeta: Font = .system(size: 11.5, weight: .medium, design: .monospaced)
    /// Monospaced batch editor & raw payload inspector body.
    static let monoControl: Font = .system(size: 12.5, weight: .regular, design: .monospaced)
}

extension View {
    func macOSCardStyle() -> some View {
        self
            .padding()
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }

    func elevatedCardStyle() -> some View {
        self
            .padding()
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
    }
}

struct CopyButton: View {
    let textToCopy: String?
    let imageToCopy: NSImage?
    var label: String = "Copy"

    @State private var copied: Bool = false
    @State private var resetTask: Task<Void, Never>?

    private var hasCopyableContent: Bool {
        if imageToCopy != nil {
            return true
        }
        if let text = textToCopy, !text.isEmpty {
            return true
        }
        return false
    }

    var body: some View {
        Button(action: triggerCopy) {
            HStack(spacing: 6) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .foregroundStyle(copied ? .green : .primary)
                Text(copied ? "Copied!" : label)
                    .font(PocketTypography.controlMedium)
                    .foregroundStyle(copied ? .green : .primary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(!hasCopyableContent)
        .onChange(of: textToCopy) { _, _ in
            resetTask?.cancel()
            resetTask = nil
            copied = false
        }
        .onDisappear {
            resetTask?.cancel()
            resetTask = nil
            copied = false
        }
    }

    private func triggerCopy() {
        let didCopy: Bool
        if let image = imageToCopy {
            didCopy = PasteboardHelper.copy(image: image)
        } else if let text = textToCopy, !text.isEmpty {
            didCopy = PasteboardHelper.copy(text: text)
        } else {
            return
        }

        guard didCopy else { return }

        resetTask?.cancel()
        withAnimation(.spring()) {
            copied = true
        }

        resetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(.spring()) {
                copied = false
            }
            resetTask = nil
        }
    }
}
