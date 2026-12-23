import AppKit
import SwiftUI

/// A normal window, for what needs the keyboard: the island never takes it. One at a time of each.
@MainActor
final class AppWindow: NSObject, NSWindowDelegate {
    private let title: String
    private let floats: Bool
    private var window: NSWindow?
    private var previousApp: NSRunningApplication?

    init(title: String, floats: Bool = false) {
        self.title = title
        self.floats = floats
    }

    func show(_ content: () -> some View) {
        if window == nil {
            previousApp = NSWorkspace.shared.frontmostApplication.flatMap { $0 == .current ? nil : $0 }
            let new = ClosableWindow(contentViewController: NSHostingController(rootView: content()))
            new.title = title
            new.styleMask = [.titled, .closable]
            new.isReleasedWhenClosed = false
            if floats { new.level = .floating }
            new.delegate = self
            new.layoutIfNeeded()
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
                let area = screen.visibleFrame
                new.setFrameOrigin(NSPoint(x: area.midX - new.frame.width / 2,
                                           y: area.midY + area.height / 8 - (floats ? 0 : new.frame.height / 2)))
            }
            window = new
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func close() { window?.close() }

    /// Hands the keyboard back to whatever the user was doing.
    func windowWillClose(_ notification: Notification) {
        window = nil
        if NSApp.isActive { previousApp?.activate() }
        previousApp = nil
    }
}

/// Covey has no menus at the top of the screen, which normally handle these keys.
private final class ClosableWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "w" {
            close()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { close() }
}
