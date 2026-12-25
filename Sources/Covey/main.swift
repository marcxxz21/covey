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
    private let updates = Updates()
    private var bird: Bird?

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)   // writing to a helper that just died must not take Covey with it
        ScreenChoice.migrate()
        islands = IslandManager(hub: hub)
        SettingsWindow.setUp(shelf: hub.shelf) { [weak self] in self?.applySettings() }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = makeMenu()
        statusItem = item

        bird = Bird(updates: updates, isBusy: { [weak self] in self?.hub.alert != nil }, spot: { [weak self] in self?.islands?.birdSpot })
        updates.onChange = { [weak self] in
            self?.statusItem?.menu = self?.makeMenu()
            self?.bird?.newsArrived()
        }
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateLooks() }
            }
        }
        hub.start()
        applySettings()
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        if let version = updates.available {
            let item = menu.addItem(withTitle: "Update Available", action: #selector(openUpdate), keyEquivalent: "")
            item.target = self
            item.badge = NSMenuItemBadge(string: version)
            menu.addItem(.separator())
        }
        let timers = NSMenu()
        for minutes in CountdownTimer.presets {
            let item = timers.addItem(withTitle: "\(minutes) min", action: #selector(startTimer), keyEquivalent: "")
            item.target = self
            item.tag = minutes
        }
        timers.addItem(.separator())
        timers.addItem(withTitle: "Custom…", action: #selector(customTimer), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Start Timer", action: nil, keyEquivalent: "").submenu = timers
        menu.addItem(withTitle: "Whistle for Covey", action: #selector(whistle), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit Covey", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    private func applySettings() {
        otherApps.isEnabled = Setting.browserAudio.isOn && !CommandLine.arguments.contains("--demo")
        islands?.update()
        hub.changed.send()
        updates.apply()
        updateLooks()
    }

    private func updateLooks() {
        statusItem?.button?.image = MenuBarIcon.image(for: Holiday.today)
        bird?.newsArrived()
    }

    @objc private func whistle() { bird?.call() }

    @objc private func startTimer(_ item: NSMenuItem) { hub.timer.start(TimeInterval(item.tag * 60)) }

    @objc private func openUpdate() { updates.openPage() }

    @objc private func customTimer() { CustomTimerWindow.show(for: hub.timer) }

    @objc private func showSettings() { SettingsWindow.show() }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
