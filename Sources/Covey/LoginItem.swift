import ServiceManagement

/// Whether macOS opens Covey at login. macOS keeps the answer, since it can also be changed in System Settings.
@MainActor
enum LoginItem {
    enum State { case off, on, blocked }

    static var state: State {
        switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .blocked   // turned off in System Settings, which only the user can undo
        default: .off
        }
    }

    /// Opened straight from the disk image, Covey would be gone at the next login.
    static var canChange: Bool {
        let path = Bundle.main.bundlePath
        return !path.hasPrefix("/Volumes/") && !path.contains("/AppTranslocation/")
    }

    static func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Covey: couldn't change Open at login: %@", error.localizedDescription)
        }
        if on, state == .blocked { SMAppService.openSystemSettingsLoginItems() }
    }
}
