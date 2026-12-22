import IOKit.ps
import SwiftUI

/// Alerts for the charger, a low battery and Low Power Mode. macOS announces all three, so nothing polls.
/// Adapted from Cove (MIT), see THIRD_PARTY_LICENSES.txt.
@MainActor
final class PowerMonitor {
    struct Battery: Equatable { var pluggedIn: Bool; var percent: Int }

    var onAlert: ((IslandAlert, TimeInterval) -> Void)?
    private var last: Battery?
    private static let lowLevels = [20, 10]

    func start() {
        last = Self.read()
        let context = Unmanaged.passUnretained(self).toOpaque()   // lives as long as the app
        let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().batteryChanged(to: PowerMonitor.read())
            }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }

        NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.lowPowerModeChanged(to: ProcessInfo.processInfo.isLowPowerModeEnabled) }
        }
    }

    /// A Mac without a battery reads as nil and never alerts.
    func batteryChanged(to new: Battery?) {
        defer { last = new }
        guard let new, let last else { return }
        let low = new.percent <= Self.lowLevels[0]
        if new.pluggedIn != last.pluggedIn {
            onAlert?(new.pluggedIn
                ? IslandAlert(icon: "bolt.fill", text: "\(new.percent)%", color: .green, label: "Charger connected")
                : IslandAlert(icon: Self.icon(new.percent), text: "\(new.percent)%", color: low ? .red : .white,
                              label: "Charger disconnected"), 3)
        } else if !new.pluggedIn, Self.lowLevels.contains(where: { last.percent > $0 && new.percent <= $0 }) {
            onAlert?(IslandAlert(icon: Self.icon(new.percent), text: "\(new.percent)%", color: .red, label: "Low battery"), 6)
        }
    }

    func lowPowerModeChanged(to on: Bool) {
        onAlert?(IslandAlert(icon: Self.icon(last?.percent ?? 50), text: on ? "On" : "Off",
                             color: on ? .yellow : .white, label: "Low Power Mode"), 3)
    }

    private static func icon(_ percent: Int) -> String {
        switch percent {
        case ..<5: "battery.0"
        case ..<38: "battery.25"
        case ..<63: "battery.50"
        case ..<88: "battery.75"
        default: "battery.100"
        }
    }

    static func read() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let percent = details[kIOPSCurrentCapacityKey] as? Int else { continue }
            return Battery(pluggedIn: details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue, percent: percent)
        }
        return nil
    }
}
