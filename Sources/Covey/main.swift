import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let otherApps = SystemPlayer()
    // Add new players here.
    private lazy var hub = Hub(playback: PlaybackModel(sources: CommandLine.arguments.contains("--demo")
        ? [DemoPlayer()]
        : [ScriptedPlayer.spotify(), ScriptedPlayer.appleMusic(), otherApps]))
    private var islands: IslandManager?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)   // writing to a helper that just died must not take Covey with it
        islands = IslandManager(hub: hub)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuBarIcon()
        item.menu = makeMenu()
        statusItem = item

        hub.start()
        applySettings()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let timers = NSMenu()
        for minutes in CountdownTimer.presets {
            let item = timers.addItem(withTitle: "\(minutes) min", action: #selector(startTimer), keyEquivalent: "")
            item.target = self
            item.tag = minutes
        }
        menu.addItem(withTitle: "Start Timer", action: nil, keyEquivalent: "").submenu = timers
        menu.addItem(.separator())
        for setting in Setting.allCases {
            let item = menu.addItem(withTitle: setting.title, action: #selector(toggleSetting), keyEquivalent: "")
            item.target = self
            item.representedObject = setting.rawValue
            item.state = setting.isOn ? .on : .off
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Automation Permission…", action: #selector(showPermission), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit Covey", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    private func applySettings() {
        otherApps.isEnabled = Setting.browserAudio.isOn && !CommandLine.arguments.contains("--demo")
        islands?.update()
        hub.changed.send()
    }

    @objc private func startTimer(_ item: NSMenuItem) { hub.timer.start(TimeInterval(item.tag * 60)) }

    @objc private func toggleSetting(_ item: NSMenuItem) {
        guard let setting = (item.representedObject as? String).flatMap(Setting.init) else { return }
        setting.isOn.toggle()
        item.state = setting.isOn ? .on : .off
        applySettings()
    }

    /// The app icon's bird-shaped sound wave, simplified to four bars and a beak.
    private static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            for (x, bottom, top) in [(0.5, 7.0, 10.0), (4.0, 4.0, 10.5), (7.5, 2.5, 12.0), (11.0, 4.5, 15.5)] {
                NSBezierPath(roundedRect: NSRect(x: x, y: bottom, width: 2.4, height: top - bottom),
                             xRadius: 1.2, yRadius: 1.2).fill()
            }
            let beak = NSBezierPath()
            beak.move(to: NSPoint(x: 14.3, y: 14.8))
            beak.line(to: NSPoint(x: 17.3, y: 13.1))
            beak.line(to: NSPoint(x: 14.3, y: 12.2))
            beak.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Covey"
        return image
    }

    @objc private func showPermission() { openAutomationSettings() }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
