import AppKit
import SwiftUI

/// The little window behind "Custom…". A normal window, because the island never takes the keyboard.
@MainActor
final class CustomTimerWindow: NSObject, NSWindowDelegate {
    private static let shared = CustomTimerWindow()
    private var window: NSWindow?
    private var previousApp: NSRunningApplication?

    static func show(for timer: CountdownTimer) { shared.show(timer) }

    private func show(_ timer: CountdownTimer) {
        if window == nil {
            previousApp = NSWorkspace.shared.frontmostApplication
            let form = CustomTimerForm(start: { [weak self] seconds in
                timer.start(seconds)
                self?.window?.close()
            }, cancel: { [weak self] in self?.window?.close() })
            let new = NSWindow(contentViewController: NSHostingController(rootView: form))
            new.title = "Custom Timer"
            new.styleMask = [.titled, .closable]
            new.isReleasedWhenClosed = false
            new.level = .floating
            new.delegate = self
            new.layoutIfNeeded()
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) {
                let area = screen.visibleFrame
                new.setFrameOrigin(NSPoint(x: area.midX - new.frame.width / 2, y: area.midY + area.height / 8))
            }
            window = new
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Hands the keyboard back to whatever the user was doing.
    func windowWillClose(_ notification: Notification) {
        window = nil
        if NSApp.isActive { previousApp?.activate() }
        previousApp = nil
    }
}

/// Hours, minutes and seconds as typed. "90" minutes is fine and means an hour and a half.
struct TimerInput: Equatable {
    var hours = "", minutes = "", seconds = ""

    init(_ total: Int) {
        if total >= 3600 { hours = String(total / 3600) }
        minutes = String(total / 60 % 60)
        if total % 60 > 0 { seconds = String(total % 60) }
    }

    /// Nil when there is nothing to count, or a day or more.
    var total: Int? {
        let sum = (Int(hours) ?? 0) * 3600 + (Int(minutes) ?? 0) * 60 + (Int(seconds) ?? 0)
        return (1..<86400).contains(sum) ? sum : nil
    }

    static func digits(_ text: String) -> String { String(text.filter { ("0"..."9").contains($0) }.prefix(4)) }
}

struct CustomTimerForm: View {
    var start: (TimeInterval) -> Void
    var cancel: () -> Void

    @AppStorage("customTimer") private var last = 20 * 60
    @State private var input = TimerInput(20 * 60)
    @FocusState private var minutesFocused: Bool

    var body: some View {
        VStack(spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                field("hours", $input.hours)
                field("minutes", $input.minutes).focused($minutesFocused)
                field("seconds", $input.seconds)
            }
            HStack {
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Start") {
                    guard let total = input.total else { return }
                    last = total
                    start(TimeInterval(total))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(input.total == nil)
            }
        }
        .padding(20)
        .frame(width: 280)
        .onAppear {
            input = TimerInput(last)
            minutesFocused = true
        }
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        VStack(spacing: 4) {
            TextField("0", text: Binding(get: { text.wrappedValue }, set: { text.wrappedValue = TimerInput.digits($0) }))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 20, weight: .medium).monospacedDigit())
                .multilineTextAlignment(.center)
                .accessibilityLabel(label)
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
}
