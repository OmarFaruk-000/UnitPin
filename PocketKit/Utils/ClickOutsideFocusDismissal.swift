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

    private final class WeakWindowLease {
        weak var window: NSWindow?
        var count: Int

        init(_ window: NSWindow, count: Int = 1) {
            self.window = window
            self.count = count
        }
    }

    private var activeRetainCount: Int = 0
    nonisolated(unsafe) private var eventMonitor: Any?
    private var exclusionViews: [ObjectIdentifier: WeakNSView] = [:]
    private var registeredWindows: [ObjectIdentifier: WeakWindowLease] = [:]

    private init() {}

    /// Current number of active monitor leases (exposed for testing/diagnostics).
    var retainCount: Int {
        activeRetainCount
    }

    /// Whether the underlying `NSEvent` local monitor is currently installed.
    var isMonitoring: Bool {
        eventMonitor != nil
    }

    /// Returns `true` for system panels and transient window chrome (save/open/color/font
    /// panels, popovers, menus, and status-bar popovers) that must never have their text
    /// responder blurred by the workspace focus-dismissal monitor.
    static func shouldIgnoreWindow(_ window: NSWindow) -> Bool {
        if window is NSSavePanel || window is NSColorPanel || window is NSFontPanel {
            return true
        }
        let windowClassName = NSStringFromClass(type(of: window))
        return windowClassName.contains("Popover")
            || windowClassName.contains("Menu")
            || windowClassName.contains("StatusBar")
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

    func registerWindow(_ window: NSWindow) {
        pruneDeallocatedWindows()
        let key = ObjectIdentifier(window)
        if let existing = registeredWindows[key], existing.window === window {
            existing.count += 1
        } else {
            registeredWindows[key] = WeakWindowLease(window)
        }
    }

    func unregisterWindow(_ window: NSWindow) {
        let key = ObjectIdentifier(window)
        if let existing = registeredWindows[key] {
            existing.count -= 1
            if existing.count <= 0 {
                registeredWindows.removeValue(forKey: key)
            }
        }
        pruneDeallocatedWindows()
    }

    func isWindowRegistered(_ window: NSWindow) -> Bool {
        pruneDeallocatedWindows()
        return registeredWindows[ObjectIdentifier(window)]?.window === window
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
            if view.visibleRect.contains(localPoint) {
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

    private func pruneDeallocatedWindows() {
        registeredWindows = registeredWindows.filter { $0.value.window != nil && $0.value.count > 0 }
    }

    private func handleLeftMouseDown(_ event: NSEvent) {
        guard let window = event.window else { return }

        // Never interfere with system panels (Open/Save/Color/Font) or transient
        // popover/menu/status-bar windows.
        if Self.shouldIgnoreWindow(window) {
            return
        }

        // If one or more windows opted in via `.dismissTextFocusOnOutsideClick()`,
        // scope focus dismissal strictly to those windows while keeping bare
        // `retainMonitor()` usage working when no window registrations exist.
        pruneDeallocatedWindows()
        if !registeredWindows.isEmpty,
           registeredWindows[ObjectIdentifier(window)]?.window !== window {
            return
        }

        guard Self.isTextInputResponder(window.firstResponder) else { return }

        // Do not resign focus on mouse-down when clicking inside an excluded
        // interactive overlay (e.g., ⌘K Quick Jump dropdown) so its buttons
        // remain mounted through mouse-up and fire their actions reliably.
        if isPointInsideExcludedRegion(event.locationInWindow, in: window) {
            return
        }

        // Test the window's root frame view (`contentView?.superview`) first so
        // titlebar/toolbar search fields and text fields are detected accurately,
        // falling back to `contentView` if needed.
        let hitView: NSView?
        if let themeFrame = window.contentView?.superview,
           let themeHit = themeFrame.hitTest(event.locationInWindow) {
            hitView = themeHit
        } else if let contentView = window.contentView {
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
            if Thread.isMainThread {
                MainActor.assumeIsolated {
                    ClickOutsideFocusDismissalManager.shared.releaseMonitor()
                }
            } else {
                Task { @MainActor in
                    ClickOutsideFocusDismissalManager.shared.releaseMonitor()
                }
            }
        }
    }
}

private struct FocusDismissalWindowRegistrationAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> FocusDismissalWindowRegistrationNSView {
        FocusDismissalWindowRegistrationNSView()
    }

    func updateNSView(_ nsView: FocusDismissalWindowRegistrationNSView, context: Context) {
        nsView.registerCurrentWindowIfNeeded()
    }

    static func dismantleNSView(_ nsView: FocusDismissalWindowRegistrationNSView, coordinator: ()) {
        nsView.unregisterCurrentWindow()
    }
}

@MainActor
private final class FocusDismissalWindowRegistrationNSView: NSView {
    private weak var registeredWindow: NSWindow?

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let previous = registeredWindow, previous !== window {
            ClickOutsideFocusDismissalManager.shared.unregisterWindow(previous)
            registeredWindow = nil
        }
        registerCurrentWindowIfNeeded()
    }

    func registerCurrentWindowIfNeeded() {
        guard let window, registeredWindow !== window else { return }
        if let previous = registeredWindow {
            ClickOutsideFocusDismissalManager.shared.unregisterWindow(previous)
        }
        ClickOutsideFocusDismissalManager.shared.registerWindow(window)
        registeredWindow = window
    }

    func unregisterCurrentWindow() {
        guard let previous = registeredWindow else { return }
        ClickOutsideFocusDismissalManager.shared.unregisterWindow(previous)
        registeredWindow = nil
    }
}

private struct ClickOutsideFocusDismissalModifier: ViewModifier {
    @State private var controller = ClickOutsideFocusDismissalController()

    func body(content: Content) -> some View {
        content
            .background(FocusDismissalWindowRegistrationAnchor())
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

    static func dismantleNSView(_ nsView: FocusDismissalExclusionNSView, coordinator: ()) {
        ClickOutsideFocusDismissalManager.shared.unregisterExclusionView(nsView)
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
