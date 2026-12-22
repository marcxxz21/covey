import AppKit

/// A player driven through AppleScript, with its playback-change notification as the trigger.
/// Nothing here polls: scripts run only when the player announces a change or the UI asks.
final class ScriptedPlayer: PlayerSource {
    let name: String
    var onUpdate: ((PlayerUpdate) -> Void)?

    private let bundleID: String
    private let notification: Notification.Name
    /// Returns {is playing, title, artist, duration in seconds, position, artwork url, is shuffling,
    /// is favorite}, or {} if stopped. The last two are "" when the player cannot tell.
    private let stateScript: String
    private let previousCommand: String
    private let shuffleCommand: String
    private let favoriteCommand: String?
    private let artworkScript: String?

    /// AppleScript calls block (for as long as the permission prompt is open), so they stay
    /// off the main thread. One shared queue, because NSAppleScript must not run concurrently.
    private static let queue = DispatchQueue(label: "local.covey.applescript", qos: .userInitiated)
    private var compiled: [String: NSAppleScript] = [:]   // only touched on `queue`
    private var last: Track?                              // only touched on main

    private init(name: String, bundleID: String, notification: String,
                 stateScript: String, previousCommand: String, shuffleCommand: String,
                 favoriteCommand: String? = nil, artworkScript: String? = nil) {
        self.name = name
        self.bundleID = bundleID
        self.notification = Notification.Name(notification)
        self.stateScript = stateScript
        self.previousCommand = previousCommand
        self.shuffleCommand = shuffleCommand
        self.favoriteCommand = favoriteCommand
        self.artworkScript = artworkScript
    }

    /// Spotify has no script command for liking a song, so it gets no favorite button.
    static func spotify() -> ScriptedPlayer {
        ScriptedPlayer(
            name: "Spotify",
            bundleID: "com.spotify.client",
            notification: "com.spotify.client.PlaybackStateChanged",
            stateScript: """
                if player state is stopped then return {}
                set t to current track
                set art to ""
                try
                    set art to artwork url of t
                end try
                return {player state is playing, name of t, artist of t, (duration of t) / 1000, player position, art, shuffling, ""}
                """,
            previousCommand: "previous track",
            shuffleCommand: "set shuffling to not shuffling")
    }

    /// «property pLov» is "favorited". Older versions of Music call it "loved", and the code works in both.
    static func appleMusic() -> ScriptedPlayer {
        ScriptedPlayer(
            name: "Music",
            bundleID: "com.apple.Music",
            notification: "com.apple.Music.playerInfo",
            stateScript: """
                if player state is stopped then return {}
                set t to current track
                set fav to ""
                try
                    set fav to «property pLov» of t
                end try
                return {player state is playing, name of t, artist of t, duration of t, player position, "", shuffle enabled, fav}
                """,
            previousCommand: "back track",
            shuffleCommand: "set shuffle enabled to not shuffle enabled",
            favoriteCommand: "set «property pLov» of current track to not («property pLov» of current track)",
            artworkScript: "return raw data of artwork 1 of current track")
    }

    private var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    func start() {
        // .deliverImmediately: the default holds notifications back while our app is inactive,
        // and this app is never active.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(playerChanged), name: notification, object: nil,
            suspensionBehavior: .deliverImmediately)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appQuit), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        refresh()
    }

    @objc private func appQuit(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app?.bundleIdentifier == bundleID { emit(.stopped) }
    }

    @objc private func playerChanged(_ note: Notification) {
        let info = note.userInfo ?? [:]
        let state = info["Player State"] as? String
        // Sent while the player is quitting. Scripting it now could relaunch it.
        guard state != "Stopped" else { return emit(.stopped) }

        // Show what the notification already tells us, then fill in the rest.
        if let title = info["Name"] as? String {
            let artist = info["Artist"] as? String ?? ""
            var track = Track(title: title, artist: artist, isPlaying: state == "Playing", duration: 0, position: 0)
            let ms = (info["Duration"] ?? info["Total Time"]) as? NSNumber
            track.duration = (ms?.doubleValue ?? 0) / 1000
            let sameSong = last?.songKey == track.songKey
            if let position = info["Playback Position"] as? NSNumber {
                track.position = position.doubleValue
            } else if sameSong, let last {
                track.position = last.elapsed(at: track.sampledAt)
            }
            if sameSong { track.artworkURL = last?.artworkURL }
            track.isShuffling = last?.isShuffling
            track.isFavorite = last?.isFavorite.map { sameSong && $0 }
            emit(.track(track))
        }
        refresh()
    }

    func refresh() {
        guard isRunning else { return }
        run(stateScript) { [weak self] result in
            if case .success = result { self?.onUpdate?(.permissionGranted) }
            switch result {
            case .success(let list) where list.numberOfItems >= 8:
                let text = { (i: Int) in list.atIndex(i)?.stringValue ?? "" }
                let flag = { (i: Int) -> Bool? in
                    guard let item = list.atIndex(i), item.descriptorType != typeUnicodeText else { return nil }
                    return item.booleanValue
                }
                let number = { (i: Int) in list.atIndex(i)?.doubleValue ?? 0 }
                self?.emit(.track(Track(
                    title: text(2), artist: text(3), isPlaying: list.atIndex(1)?.booleanValue ?? false,
                    duration: number(4), position: number(5), artworkURL: URL(string: text(6)),
                    isShuffling: flag(7), isFavorite: flag(8))))
            case .success:
                self?.emit(.stopped)
            case .failure(let error) where error.code == Int(errAEEventNotPermitted):
                self?.onUpdate?(.permissionDenied)
            case .failure(let error):
                // Usually a player that is still starting up; its next notification retries.
                NSLog("Covey: %@ script failed (%d): %@", self?.name ?? "", error.code, error.message)
            }
        }
    }

    func send(_ command: PlayerCommand) {
        guard isRunning else { return }
        switch command {
        case .playPause: perform("playpause")
        case .next: perform("next track")
        case .previous: perform(previousCommand)
        // These take a moment to show up in the player's own answer.
        case .shuffle: perform(shuffleCommand, refreshAfter: 0.4)
        case .favorite: if let favoriteCommand { perform(favoriteCommand, refreshAfter: 0.4) }
        }
    }

    func open() { openApp(bundleID) }

    func seek(to position: TimeInterval) {
        guard isRunning else { return }
        // Not cached: every position is a different script.
        perform("set player position to \(max(position, 0))", cache: false)
    }

    private func perform(_ body: String, cache: Bool = true, refreshAfter delay: TimeInterval = 0) {
        run(body, cache: cache) { [weak self] result in
            if case .failure(let error) = result, error.code == Int(errAEEventNotPermitted) {
                self?.onUpdate?(.permissionDenied)
            } else if delay > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self?.refresh() }
            } else {
                self?.refresh()
            }
        }
    }

    func loadArtwork(for track: Track) async -> Data? {
        if let url = track.artworkURL, url.scheme == "https" {
            return try? await URLSession.shared.data(from: url).0
        }
        guard let artworkScript, isRunning else { return nil }
        return await withCheckedContinuation { continuation in
            run(artworkScript) { continuation.resume(returning: try? $0.get().data) }
        }
    }

    private func emit(_ update: PlayerUpdate) {
        if case .track(let track) = update { last = track } else { last = nil }
        onUpdate?(update)
    }

    private struct ScriptError: Error { let code: Int; let message: String }

    /// Runs `body` inside a tell block for this player; `completion` is called on main.
    private func run(_ body: String, cache: Bool = true,
                     completion: @escaping (Result<NSAppleEventDescriptor, ScriptError>) -> Void) {
        Self.queue.async { [self] in
            let script: NSAppleScript
            if let cached = compiled[body] {
                script = cached
            } else {
                // `is running` never launches the app, unlike `tell`.
                script = NSAppleScript(source: """
                    if application id "\(bundleID)" is running then
                    with timeout of 60 seconds
                    tell application id "\(bundleID)"
                    \(body)
                    end tell
                    end timeout
                    end if
                    return {}
                    """)!
                if cache { compiled[body] = script }
            }
            var info: NSDictionary?
            let value = script.executeAndReturnError(&info)
            let result: Result<NSAppleEventDescriptor, ScriptError>
            if let info {
                result = .failure(ScriptError(
                    code: info[NSAppleScript.errorNumber] as? Int ?? 0,
                    message: info[NSAppleScript.errorMessage] as? String ?? "unknown error"))
            } else {
                result = .success(value)
            }
            DispatchQueue.main.async { completion(result) }
        }
    }
}
