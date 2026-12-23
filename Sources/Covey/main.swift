import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let otherApps = SystemPlayer()
    // Add new players here.
    private lazy var hub = Hub(playback: PlaybackModel(sources: CommandLine.arguments.contains("--demo")
        ? [DemoPlayer()]
        : [ScriptedPlayer.spotify(), ScriptedPlayer.appleMusic(), otherApps]))
    private var islands: IslandManager?
    private var statusItem: NSStatusItem?
    private let screenMenu = NSMenu()
    private let holdMenu = NSMenu()

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)   // writing to a helper that just died must not take Covey with it
        ScreenChoice.migrate()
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
        timers.addItem(.separator())
        timers.addItem(withTitle: "Custom…", action: #selector(customTimer), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Start Timer", action: nil, keyEquivalent: "").submenu = timers
        screenMenu.delegate = self
        menu.addItem(withTitle: "Show On", action: nil, keyEquivalent: "").submenu = screenMenu
        holdMenu.delegate = self
        menu.addItem(withTitle: "Hold Files For", action: nil, keyEquivalent: "").submenu = holdMenu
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

    /// Built each time they open, because screens and files come and go.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if menu === holdMenu { return fillHoldMenu() }
        func add(_ title: String, _ screen: NSScreen?, isOn: Bool) {
            let item = menu.addItem(withTitle: title, action: #selector(pickScreen), keyEquivalent: "")
            item.target = self
            item.representedObject = screen
            item.state = isOn ? .on : .off
        }
        add("All Screens", nil, isOn: ScreenChoice.id == nil)
        menu.addItem(.separator())
        for screen in NSScreen.screens {
            add(screen.localizedName, screen, isOn: screen.uuid == ScreenChoice.id)
        }
        if ScreenChoice.id != nil, !ScreenChoice.isConnected {
            // No action, so it is greyed out.
            menu.addItem(withTitle: "\(ScreenChoice.name) (not connected)", action: nil, keyEquivalent: "").state = .on
        }
    }

    private func fillHoldMenu() {
        for time in HoldTime.allCases {
            let item = holdMenu.addItem(withTitle: time.title, action: #selector(pickHoldTime), keyEquivalent: "")
            item.target = self
            item.representedObject = time.rawValue
            item.state = time == .current ? .on : .off
        }
        holdMenu.addItem(.separator())
        let remove = holdMenu.addItem(withTitle: "Remove All Files", action: nil, keyEquivalent: "")
        if !hub.shelf.files.isEmpty {   // greyed out without an action
            remove.action = #selector(removeFiles)
            remove.target = self
        }
    }

    @objc private func pickHoldTime(_ item: NSMenuItem) {
        guard let time = (item.representedObject as? String).flatMap(HoldTime.init) else { return }
        HoldTime.current = time
        hub.shelf.refresh()
    }

    @objc private func removeFiles() { hub.shelf.removeAll() }

    @objc private func pickScreen(_ item: NSMenuItem) {
        ScreenChoice.pick(item.representedObject as? NSScreen)
        applySettings()
    }

    private func applySettings() {
        otherApps.isEnabled = Setting.browserAudio.isOn && !CommandLine.arguments.contains("--demo")
        islands?.update()
        hub.changed.send()
    }

    @objc private func startTimer(_ item: NSMenuItem) { hub.timer.start(TimeInterval(item.tag * 60)) }

    @objc private func customTimer() { CustomTimerWindow.show(for: hub.timer) }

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
