import CoreAudio
import SwiftUI

/// The places the sound can go. AppKit's menu, because SwiftUI's cuts long names short.
@MainActor
final class OutputMenu: NSObject {
    private let output: AudioOutput

    private init(output: AudioOutput) { self.output = output }

    /// Returns once the menu is closed again.
    static func show(for output: AudioOutput, under view: NSView) {
        let target = OutputMenu(output: output)
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "Output"))
        for device in output.all {
            let item = menu.addItem(withTitle: device.name, action: #selector(pick), keyEquivalent: "")
            item.target = target
            item.tag = Int(device.id)
            item.image = NSImage(systemSymbolName: device.icon, accessibilityDescription: nil)
            item.state = device.id == output.device?.id ? .on : .off
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Sound Settings…", action: #selector(openSettings), keyEquivalent: "").target = target
        menu.appearance = view.effectiveAppearance
        // Items do not keep their target, so it has to be kept until one is picked.
        withExtendedLifetime(target) {
            _ = menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY + 4 : -4), in: view)
        }
    }

    @objc private func pick(_ item: NSMenuItem) { output.use(AudioDeviceID(item.tag)) }

    @objc private func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!)
    }
}

/// Puts an AppKit view behind a SwiftUI one, for a menu to open under.
struct MenuAnchor: NSViewRepresentable {
    var view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ view: NSView, context: Context) {}
}
