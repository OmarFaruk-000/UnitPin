//
//  View+Extensions.swift
//  UnitPin
//

import SwiftUI

// MARK: - Centralized App-Wide Typography Scale

/// Standardized macOS typography tokens shared across UnitPin.
/// Pure `SwiftUI.Font` definitions with zero view-layer dependencies so both the
/// app target and `UnitPin` SwiftPM tests compile cleanly.
enum UnitPinTypography {
    /// Card & popover headers.
    static let cardTitle: Font = .system(size: 15, weight: .semibold)
    /// Sub-section headers and group titles.
    static let sectionTitle: Font = .system(size: 13.5, weight: .semibold)
    /// Form and control labels.
    static let fieldLabel: Font = .system(size: 12.5, weight: .medium)
    /// Text fields, pickers, standard body copy, sidebar items.
    static let control: Font = .system(size: 13, weight: .regular)
    /// Action buttons and primary control labels.
    static let controlMedium: Font = .system(size: 13, weight: .medium)
    /// Secondary hints, helper strips, and privacy notices.
    static let helper: Font = .system(size: 11.5, weight: .regular)
    /// Status badge, secondary metadata, tabular counters.
    static let meta: Font = .system(size: 11.5, weight: .medium)
    /// Monospaced metadata pills, formula badges, and tabular counters.
    static let monoMeta: Font = .system(size: 11.5, weight: .medium, design: .monospaced)
    /// Monospaced numeric and expression inputs.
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
                    .font(UnitPinTypography.controlMedium)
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
