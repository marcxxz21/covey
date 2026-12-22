import Foundation

/// The on/off switches in the menu. All start on.
enum Setting: String, CaseIterable {
    case browserAudio = "showOtherApps"
    case batteryAlerts, privacyDot, otherScreens

    var title: String {
        switch self {
        case .browserAudio: "Browser Audio"
        case .batteryAlerts: "Battery Alerts"
        case .privacyDot: "Camera and Mic Dot"
        case .otherScreens: "Show on Screens Without a Notch"
        }
    }

    var isOn: Bool {
        get { UserDefaults.standard.object(forKey: rawValue) as? Bool ?? true }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: rawValue) }
    }
}
