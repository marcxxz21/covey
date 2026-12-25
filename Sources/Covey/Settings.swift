import AppKit

/// The on/off switches. All start on.
enum Setting: String {
    case browserAudio = "showOtherApps"
    case batteryAlerts
    case headphoneAlerts
    case updateCheck
    case holidayLooks

    var isOn: Bool {
        UserDefaults.standard.object(forKey: rawValue) as? Bool ?? true
    }
}

/// Which screens get an island: all of them, or one the user picked.
@MainActor
enum ScreenChoice {
    private static let idKey = "showOnScreen", nameKey = "showOnScreenName", oldKey = "otherScreens"

    /// The picked screen, or nil for all screens.
    static var id: String? { UserDefaults.standard.string(forKey: idKey) }
    /// Its name, kept so the settings can still show it while it is unplugged.
    static var name: String { UserDefaults.standard.string(forKey: nameKey) ?? "Screen" }
    static var isConnected: Bool { NSScreen.screens.contains { $0.uuid == id } }

    /// Everything there is to pick; "" is all screens.
    static var options: [(id: String, name: String)] {
        var all = [(id: "", name: "All screens")] + NSScreen.screens.compactMap { screen in screen.uuid.map { ($0, screen.localizedName) } }
        if let id, !isConnected { all.append((id, "\(name) (not connected)")) }
        return all
    }

    static func pick(_ id: String) {
        guard id != self.id else { return }
        pick(NSScreen.screens.first { $0.uuid == id })
    }

    static func pick(_ screen: NSScreen?) {
        UserDefaults.standard.set(screen?.uuid, forKey: idKey)
        UserDefaults.standard.set(screen?.localizedName, forKey: nameKey)
    }

    /// While the picked screen is unplugged, every screen counts, so Covey never just disappears.
    static func includes(_ screen: NSScreen) -> Bool {
        id == nil || !isConnected || screen.uuid == id
    }

    /// Up to 0.1.5 there was a switch for screens without a notch. Off now means: only the notch.
    static func migrate() {
        guard UserDefaults.standard.object(forKey: oldKey) as? Bool == false else { return }
        guard let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) else { return }
        pick(notched)
        UserDefaults.standard.removeObject(forKey: oldKey)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    /// Stays the same when a display is unplugged and plugged back in, unlike `displayID`.
    var uuid: String? {
        guard let displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
