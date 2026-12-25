import CoreAudio
import Foundation

/// Where the Mac's sound comes out, and where else it could. macOS announces changes, so nothing polls.
@MainActor
final class AudioOutput: ObservableObject {
    struct Device: Identifiable, Equatable { var id: AudioDeviceID; var name: String; var icon: String }

    @Published private(set) var device: Device?
    /// Everything to choose from, the same as in macOS's own sound menu.
    @Published private(set) var all: [Device] = []

    func start() {
        for property in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
            var address = Self.address(property)
            AudioObjectAddPropertyListenerBlock(Self.system, &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        refresh()
    }

    /// Moves the sound of the whole Mac, like picking it in the menu bar does.
    func use(_ id: AudioDeviceID) {
        var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice), id = id
        AudioObjectSetPropertyData(Self.system, &address, 0, nil, UInt32(MemoryLayout<AudioDeviceID>.size), &id)
    }

    private func refresh() {
        let new = Self.number(Self.system, kAudioHardwarePropertyDefaultOutputDevice).flatMap(Self.read)
        if new != device { device = new }
        let devices = Self.devices().filter(Self.isChoice).compactMap(Self.read)
        if devices != all { all = devices }
    }

    private static func isChoice(_ id: AudioDeviceID) -> Bool {
        number(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioObjectPropertyScopeOutput) == 1
            && number(id, kAudioDevicePropertyIsHidden) != 1
    }

    private static func read(_ id: AudioDeviceID) -> Device? {
        guard id != 0, let name = text(id, kAudioObjectPropertyName) else { return nil }
        return Device(id: id, name: name, icon: icon(
            name: name, model: text(id, kAudioDevicePropertyModelUID) ?? "",
            transport: number(id, kAudioDevicePropertyTransportType) ?? 0,
            source: number(id, kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeOutput)))
    }

    /// Apple's symbol for the device. AirPods are told apart by model, because people rename them.
    static func icon(name: String, model: String, transport: UInt32, source: UInt32?) -> String {
        let name = name.lowercased()
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            let parts = model.lowercased().split(separator: " ")   // "200e 4c": product, then Apple
            if parts.count == 2, parts[1] == "4c", let icon = airPods[String(parts[0])] { return icon }
            if name.contains("airpods") {
                return name.contains("max") ? "airpodsmax" : name.contains("pro") ? "airpodspro" : "airpods"
            }
            if name.contains("beats") { return "beats.headphones" }
            return name.contains("speaker") ? "hifispeaker" : "headphones"
        case kAudioDeviceTransportTypeBuiltIn:
            if source == 0x6864706E || name.contains("headphones") { return "headphones" }   // 'hdpn', the jack
            return name.contains("macbook") ? "laptopcomputer" : "speaker.wave.2"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeThunderbolt:
            return "display"
        case kAudioDeviceTransportTypeAirPlay:
            return "airplayaudio"
        case kAudioDeviceTransportTypeUSB:
            return name.contains("display") ? "display"
                : name.contains("headphone") || name.contains("headset") || name.contains("airpods") ? "headphones" : "hifispeaker"
        default:
            return "speaker.wave.2"
        }
    }

    private static let airPods = [
        "2002": "airpods", "200f": "airpods", "2013": "airpods.gen3", "2019": "airpods", "201b": "airpods",
        "200e": "airpodspro", "2014": "airpodspro", "2024": "airpodspro", "2027": "airpodspro",
        "200a": "airpodsmax", "201f": "airpodsmax",
    ]

    // MARK: Asking CoreAudio

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func devices() -> [AudioDeviceID] {
        var address = address(kAudioHardwarePropertyDevices), size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioDeviceID>.size))
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func number(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var address = address(selector, scope), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector), value: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value?.takeRetainedValue() as String? : nil
    }
}
