import AppKit

struct Track: Equatable {
    var title: String
    var artist: String
    var isPlaying: Bool
    var duration: TimeInterval
    /// Position when `sampledAt` was taken. Use `elapsed(at:)` for the live value.
    var position: TimeInterval
    /// 1.5 when a video plays at 1.5x.
    var rate = 1.0
    var sampledAt = Date()
    var artworkURL: URL?
    /// On or off, or nil when the player has no such thing. Then there is no button for it either.
    var isShuffling: Bool?
    var isFavorite: Bool?

    /// Changes when the song changes, not when it is paused or seeked.
    var songKey: String { "\(title)\n\(artist)" }

    func elapsed(at date: Date) -> TimeInterval {
        let live = isPlaying ? position + date.timeIntervalSince(sampledAt) * rate : position
        return duration > 0 ? min(max(live, 0), duration) : max(live, 0)
    }
}

enum PlayerCommand { case playPause, next, previous, shuffle, favorite }

enum PlayerUpdate {
    case track(Track)
    /// Stopped, or the app quit.
    case stopped
    /// macOS is not letting us control this app.
    case permissionDenied
    /// Control worked, so any earlier denial is over.
    case permissionGranted
}

/// Anything that can report and control playback. Add a new player by conforming to this
/// and listing it in `AppDelegate`.
protocol PlayerSource: AnyObject {
    var name: String { get }
    /// Always called on the main thread.
    var onUpdate: ((PlayerUpdate) -> Void)? { get set }
    func start()
    /// Re-reads the current state (used to catch seeks, which players do not announce).
    func refresh()
    func send(_ command: PlayerCommand)
    func seek(to position: TimeInterval)
    /// Brings the player's own window to the front.
    func open()
    func loadArtwork(for track: Track) async -> Data?
}

/// Like clicking the app in the Dock: brings it forward, and gives it a window again if it had none.
func openApp(_ bundleID: String) {
    let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.bundleURL
    guard let url = running ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
}
