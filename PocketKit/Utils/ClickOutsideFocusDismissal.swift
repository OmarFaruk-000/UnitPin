//
//  ClickOutsideFocusDismissal.swift
//  PocketKit
//
//  Memory-safe macOS local mouse-down monitor that dismisses active text-field
//  focus rings when clicking non-text areas of the window while returning
//  every NSEvent unmodified so interactive controls respond on the first click.
//

import SwiftUI
import AppKit

/// Shared, reference-counted manager for the single local `.leftMouseDown`
/// monitor that resigns first responder when clicking outside text-editing
/// controls or opted-in interactive overlays (such as the ⌘K Quick Jump dropdown).
@MainActor
final class ClickOutsideFocusDismissalManager {
    static let shared = ClickOutsideFocusDismissalManager()

    private final class WeakNSView {
        weak var view: NSView?
        init(_ view: NSView) {
            self.view = view
        }
    }

    private var activeRetainCount: Int = 0
    nonisolated(unsafe) private var eventMonitor: Any?
    private var exclusionViews: [ObjectIdentifier: WeakNSView] = [:]

    private init() {}

    /// Current number of active monitor leases (exposed for testing/diagnostics).
    var retainCount: Int {
        activeRetainCount
    }

    /// Whether the underlying `NSEvent` local monitor is currently installed.
    var isMonitoring: Bool {
        eventMonitor != nil
    }

    func retainMonitor() {
        activeRetainCount += 1
        guard eventMonitor == nil else { return }

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            guard Thread.isMainThread else { return event }
            MainActor.assumeIsolated {
                ClickOutsideFocusDismissalManager.shared.handleLeftMouseDown(event)
            }
            return event
        }
    }

    func releaseMonitor() {
        guard activeRetainCount > 0 else { return }
        activeRetainCount -= 1
        if activeRetainCount == 0, let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }

    func registerExclusionView(_ view: NSView) {
        pruneDeallocatedExclusions()
        exclusionViews[ObjectIdentifier(view)] = WeakNSView(view)
    }

    func unregisterExclusionView(_ view: NSView) {
        exclusionViews.removeValue(forKey: ObjectIdentifier(view))
        pruneDeallocatedExclusions()
    }

    func isPointInsideExcludedRegion(_ locationInWindow: NSPoint, in window: NSWindow) -> Bool {
        var hasDeadEntries = false
        var matched = false

        for entry in exclusionViews.values {
            guard let view = entry.view else {
                hasDeadEntries = true
                continue
            }
            guard view.window === window,
                  !view.isHiddenOrHasHiddenAncestor,
                  view.alphaValue > 0.001 else {
                continue
            }
            let localPoint = view.convert(locationInWindow, from: nil)
            if view.bounds.contains(localPoint) {
                matched = true
                break
            }
        }

        if hasDeadEntries {
            pruneDeallocatedExclusions()
        }
        return matched
    }

    private func pruneDeallocatedExclusions() {
        exclusionViews = exclusionViews.filter { $0.value.view != nil }
    }

    private func handleLeftMouseDown(_ event: NSEvent) {
        guard let window = event.window else { return }

        // Keep popover/menu-internal clicks (e.g., Country/Region search bar padding
        // or menu overlays) from prematurely blurring active search fields.
        let windowClassName = NSStringFromClass(type(of: window))
        if windowClassName.contains("Popover") || windowClassName.contains("Menu") {
            return
        }

        guard Self.isTextInputResponder(window.firstResponder) else { return }

        // Do not resign focus on mouse-down when clicking inside an excluded
        // interactive overlay (e.g., ⌘K Quick Jump dropdown) so its buttons
        // remain mounted through mouse-up and fire their actions reliably.
        if isPointInsideExcludedRegion(event.locationInWindow, in: window) {
            return
        }

        let hitView: NSView?
        if let contentView = window.contentView {
            let pointInSuperview: NSPoint
            if let superview = contentView.superview {
                pointInSuperview = superview.convert(event.locationInWindow, from: nil)
            } else {
                pointInSuperview = event.locationInWindow
            }
            hitView = contentView.hitTest(pointInSuperview)
        } else {
            hitView = nil
        }

        guard !Self.isInsideTextEditingControl(hitView) else { return }

        window.makeFirstResponder(nil)
    }

    private static func isTextInputResponder(_ responder: NSResponder?) -> Bool {
        responder is NSTextView || responder is NSTextField || responder is NSText
    }

    private static func isInsideTextEditingControl(_ view: NSView?) -> Bool {
        var current = view
        while let candidate = current {
            if candidate is NSTextView || candidate is NSText {
                return true
            }
            if candidate is NSSearchField || candidate is NSSecureTextField {
                return true
            }
            if let textField = candidate as? NSTextField,
               textField.isEditable || textField.isSelectable {
                return true
            }
            if let control = candidate as? NSControl,
               control.currentEditor() != nil {
                return true
            }
            if let scrollView = candidate as? NSScrollView,
               scrollView.documentView is NSTextView {
                return true
            }
            current = candidate.superview
        }
        return false
    }
}

/// Per-view lifecycle lease that acquires and releases a reference on the
/// shared `ClickOutsideFocusDismissalManager` without stacking monitors.
@MainActor
final class ClickOutsideFocusDismissalController {
    nonisolated(unsafe) private var isActive: Bool = false

    func start() {
        guard !isActive else { return }
        isActive = true
        ClickOutsideFocusDismissalManager.shared.retainMonitor()
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        ClickOutsideFocusDismissalManager.shared.releaseMonitor()
    }

    deinit {
        if isActive {
            Task { @MainActor in
                ClickOutsideFocusDismissalManager.shared.releaseMonitor()
            }
        }
    }
}

private struct ClickOutsideFocusDismissalModifier: ViewModifier {
    @State private var controller = ClickOutsideFocusDismissalController()

    func body(content: Content) -> some View {
        content
            .onAppear {
                controller.start()
            }
            .onDisappear {
                controller.stop()
            }
    }
}

/// Non-interactive anchor view placed behind focus-sensitive overlays (such as
/// floating autocomplete/Quick Jump dropdowns) so mouse-down clicks inside the
/// overlay do not prematurely resign first responder before SwiftUI buttons fire.
private struct FocusDismissalExclusionAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> FocusDismissalExclusionNSView {
        FocusDismissalExclusionNSView()
    }

    func updateNSView(_ nsView: FocusDismissalExclusionNSView, context: Context) {
        if nsView.window != nil {
            ClickOutsideFocusDismissalManager.shared.registerExclusionView(nsView)
        }
    }
}

@MainActor
private final class FocusDismissalExclusionNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            ClickOutsideFocusDismissalManager.shared.registerExclusionView(self)
        } else {
            ClickOutsideFocusDismissalManager.shared.unregisterExclusionView(self)
        }
    }
}

extension View {
    /// Acquires a reference-counted lease on the shared macOS local mouse-down
    /// monitor that clears text input focus rings when clicking outside
    /// text-editing controls and excluded overlays.
    func dismissTextFocusOnOutsideClick() -> some View {
        modifier(ClickOutsideFocusDismissalModifier())
    }

    /// Marks this view's bounds as an interactive region where `.leftMouseDown`
    /// should not prematurely resign text-field focus (for example, floating
    /// dropdowns whose visibility is driven by `@FocusState`).
    func preserveTextFocusOnClick() -> some View {
        background(FocusDismissalExclusionAnchor())
    }
}
