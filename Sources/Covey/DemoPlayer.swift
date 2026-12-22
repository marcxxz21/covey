import AppKit

/// A pretend player for trying the interface without a music app: `open Covey.app --args --demo`.
final class DemoPlayer: PlayerSource {
    let name = "Demo"
    var onUpdate: ((PlayerUpdate) -> Void)?

    private let songs: [(title: String, artist: String, duration: TimeInterval, color: NSColor)] = [
        ("First Demo Song", "Test Artist", 185, .systemOrange),
        ("A Demo Song With a Title Too Long to Fit on One Line", "Another Test Artist", 242, .systemTeal),
        ("Short One", "Test Artist", 20, .systemPink),
    ]
    private var index = 0
    private var shuffling = false
    private var favorites: Set<Int> = []
    private lazy var track = song()

    func start() { refresh() }
    func refresh() { onUpdate?(.track(track)) }

    func send(_ command: PlayerCommand) {
        switch command {
        case .playPause:
            track.position = track.elapsed(at: Date())
            track.sampledAt = Date()
            track.isPlaying.toggle()
        case .next, .previous:
            index = (index + (command == .next ? 1 : songs.count - 1)) % songs.count
            track = song()
        case .shuffle:
            shuffling.toggle()
            track.isShuffling = shuffling
        case .favorite:
            favorites.formSymmetricDifference([index])
            track.isFavorite = favorites.contains(index)
        }
        NSLog("Covey demo: %@, playing: %d", track.title, track.isPlaying ? 1 : 0)
        refresh()
    }

    func open() { NSLog("Covey demo: open") }

    func seek(to position: TimeInterval) {
        track.position = position
        track.sampledAt = Date()
        NSLog("Covey demo: seek to %.0f", position)
        refresh()
    }

    func loadArtwork(for track: Track) async -> Data? {
        let color = songs[index].color
        return NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            NSGradient(starting: color, ending: .black)?.draw(in: rect, angle: -60)
            return true
        }.tiffRepresentation
    }

    private func song() -> Track {
        Track(title: songs[index].title, artist: songs[index].artist, isPlaying: true,
              duration: songs[index].duration, position: 0,
              isShuffling: shuffling, isFavorite: favorites.contains(index))
    }
}
