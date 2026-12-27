import AppKit

/// Whatever macOS says is playing in any other app: YouTube in a browser, for example.
/// Relies on an unofficial route, see Helper/NowPlaying.m. Spotify and Music never go through here.
final class SystemPlayer: PlayerSource {
    let name = "Browser"
    var onUpdate: ((PlayerUpdate) -> Void)?

    private static let handledElsewhere: Set = ["com.spotify.client", "com.apple.Music"]
    private static let perl = """
        use DynaLoader; my $l = DynaLoader::dl_load_file($ARGV[0], 0) or exit 3; \
        DynaLoader::dl_install_xsub("main::run", DynaLoader::dl_find_symbol($l, "covey_now_playing") || exit 3); run();
        """

    private struct Message: Decodable {
        var app, title, artist, artworkID, artwork: String?
        var playing: Bool?
        var duration, position, rate, sampledAt: Double?
    }

    private var helper: Process?
    private var input: FileHandle?
    private var artwork: (id: String, data: Data)?
    private var app: String?
    private var restarts = 0

    /// Turns the whole feature on or off; off means the helper is not running at all.
    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue else { return }
            restarts = 0
            isEnabled ? launch() : quit()
        }
    }

    func start() {}
    func refresh() { write("refresh") }
    /// The browser itself; macOS does not say which tab is playing.
    func open() { if let app { openApp(app) } }
    func seek(to position: TimeInterval) { write("seek \(max(position, 0))") }

    func send(_ command: PlayerCommand) {
        switch command {
        case .playPause: write("toggle")
        case .next: write("next")
        case .previous: write("previous")
        case .shuffle, .favorite: break   // never offered, see Track
        }
    }

    func loadArtwork(for track: Track) async -> Data? {
        if track.artworkURL == Netflix.iconKey { return await Netflix.icon() }
        return await MainActor.run { track.artworkURL == artwork.flatMap { Self.url(for: $0.id) } ? artwork?.data : nil }
    }

    /// Not a real address, just a key that changes when the picture does.
    private static func url(for artworkID: String) -> URL? { URL(string: "covey-artwork:\(artworkID)") }

    private func write(_ command: String) {
        try? input?.write(contentsOf: Data((command + "\n").utf8))
    }

    private func launch() {
        guard let library = Bundle.main.privateFrameworksURL?.appendingPathComponent("libCoveyNowPlaying.dylib") else { return }
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = ["-e", Self.perl, library.path]
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice

        var buffer = Data()
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty { return handle.readabilityHandler = nil }
            buffer.append(chunk)
            guard chunk.contains(10) else { return }
            var lines = buffer.split(separator: 10, omittingEmptySubsequences: false)
            buffer = Data(lines.removeLast())
            let messages = lines.compactMap { try? JSONDecoder().decode(Message.self, from: $0) }
            DispatchQueue.main.async {
                guard let self, self.helper === process else { return }
                messages.forEach(self.receive)
            }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.helperEnded(process) }
        }
        do {
            try process.run()
            helper = process
            input = stdin.fileHandleForWriting
        } catch {
            NSLog("Covey: could not start the now-playing helper: %@", error.localizedDescription)
        }
    }

    private func quit() {
        helper = nil
        try? input?.close()   // the helper exits when its input closes
        input = nil
        artwork = nil
        onUpdate?(.stopped)
    }

    private func helperEnded(_ process: Process) {
        guard helper === process else { return }   // we closed it ourselves
        NSLog("Covey: now-playing helper ended (%d)", process.terminationStatus)
        quit()
        guard restarts < 3 else { return }
        restarts += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if let self, self.isEnabled, self.helper == nil { self.launch() }
        }
    }

    private func receive(_ message: Message) {
        guard let title = message.title, !Self.handledElsewhere.contains(message.app ?? "") else {
            onUpdate?(.stopped)
            return
        }
        app = message.app
        if let id = message.artworkID, let text = message.artwork, let data = Data(base64Encoded: text) {
            artwork = (id, data)
        }
        let artist = message.artist ?? "", isNetflix = Netflix.isPlaying(title: title, artist: artist)
        onUpdate?(.track(Track(
            title: title, artist: artist, isPlaying: message.playing ?? false,
            duration: message.duration ?? 0, position: message.position ?? 0, rate: message.rate ?? 1,
            sampledAt: message.sampledAt.map(Date.init(timeIntervalSince1970:)) ?? Date(),
            artworkURL: isNetflix ? Netflix.iconKey : message.artworkID.flatMap(Self.url))))
    }
}
