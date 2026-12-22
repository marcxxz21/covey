import CoreAudio
import CoreMediaIO
import Foundation

enum PrivacyUse { case camera, microphone }

/// Notices when any app uses the camera or microphone. It only sees that they are on, never what they
/// capture, so it needs no permission. Everything here is a listener; nothing polls.
/// The camera half is adapted from Cove (MIT), see THIRD_PARTY_LICENSES.txt.
@MainActor
final class PrivacyMonitor {
    private(set) var use: PrivacyUse?
    var onChange: (() -> Void)?

    private var watchedApps: Set<AudioObjectID> = []
    private var watchedCameras: Set<CMIOObjectID> = []

    func start() {
        var apps = Self.audio(kAudioHardwarePropertyProcessObjectList)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &apps, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.watchApps(); self?.refresh() }
        }
        var cameras = Self.video(kCMIOHardwarePropertyDevices)
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &cameras, .main) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.watchCameras(); self?.refresh() }
        }
        watchApps()
        watchCameras()
        refresh()
    }

    private func refresh() {
        let new: PrivacyUse? = if Self.cameras().contains(where: Self.isRunning) { .camera }
            else if Self.audioApps().contains(where: Self.isRecording) { .microphone }
            else { nil }
        guard new != use else { return }
        use = new
        onChange?()
    }

    // MARK: Microphone. Asked per app: a headset that is only playing music also counts as a "running" input device.

    private func watchApps() {
        let apps = Set(Self.audioApps())
        for app in apps.subtracting(watchedApps) {
            var address = Self.audio(kAudioProcessPropertyIsRunningInput)
            AudioObjectAddPropertyListenerBlock(app, &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        watchedApps = apps
    }

    private static func audioApps() -> [AudioObjectID] {
        var address = audio(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var apps = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &apps) == noErr else { return [] }
        return Array(apps.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func isRecording(_ app: AudioObjectID) -> Bool {
        var address = audio(kAudioProcessPropertyIsRunningInput), size = UInt32(MemoryLayout<UInt32>.size), on: UInt32 = 0
        guard AudioObjectGetPropertyData(app, &address, 0, nil, &size, &on) == noErr, on != 0 else { return false }
        // "Hey Siri" listens all the time; macOS leaves it out of its own indicator too.
        address = audio(kAudioProcessPropertyBundleID)
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(app, &address, 0, nil, &size, &name) == noErr else { return true }
        return !((name?.takeRetainedValue() as String?) ?? "").lowercased().hasPrefix("com.apple.corespeech")
    }

    private static func audio(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    // MARK: Camera

    private func watchCameras() {
        let cameras = Set(Self.cameras())
        for camera in cameras.subtracting(watchedCameras) {
            var address = Self.video(kCMIODevicePropertyDeviceIsRunningSomewhere)
            CMIOObjectAddPropertyListenerBlock(camera, &address, .main) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        watchedCameras = cameras
    }

    private static func cameras() -> [CMIOObjectID] {
        var address = video(kCMIOHardwarePropertyDevices), size: UInt32 = 0, used: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == 0, size > 0 else { return [] }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &devices) == 0 else { return [] }
        return Array(devices.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    private static func isRunning(_ camera: CMIOObjectID) -> Bool {
        var address = video(kCMIODevicePropertyDeviceIsRunningSomewhere), used: UInt32 = 0, on: UInt32 = 0
        return CMIOObjectGetPropertyData(camera, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &used, &on) == 0 && on != 0
    }

    private static func video(_ selector: Int) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector),
                                  mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }
}
