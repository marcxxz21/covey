import AppKit
import SwiftUI

/// Decides which player to show, and whether something has been playing lately.
@MainActor
final class PlaybackModel: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage?
    @Published private(set) var tint = Color.white
    @Published private(set) var needsPermission = false
    /// True while playing and for a few seconds after.
    private(set) var recentlyPlaying = false

    var onChange: (() -> Void)?
    var playerName: String { active?.name ?? "" }

    private static let idleDelay: TimeInterval = 5

    private let sources: [PlayerSource]
    private var active: PlayerSource?
    private var tracks: [ObjectIdentifier: Track] = [:]
    private var denied: Set<ObjectIdentifier> = []
    private var idleTimer: Timer?
    private var artworkTask: Task<Void, Never>?
    private var artworkKey: String?

    init(sources: [PlayerSource]) {
        self.sources = sources
    }

    func start() {
        for source in sources {
            source.onUpdate = { [weak self, weak source] update in
                MainActor.assumeIsolated {
                    if let self, let source { self.apply(update, from: source) }
                }
            }
            source.start()
        }
    }

    func send(_ command: PlayerCommand) {
        // Light up at once; the player's own answer follows and corrects it.
        if command == .shuffle { track?.isShuffling?.toggle() }
        if command == .favorite { track?.isFavorite?.toggle() }
        active?.send(command)
    }
    func refresh() { active?.refresh() }
    func openPlayer() { active?.open() }

    func seek(to position: TimeInterval) {
        // Move at once; the player's own answer follows and corrects it.
        track?.position = position
        track?.sampledAt = Date()
        active?.seek(to: position)
    }

    private func apply(_ update: PlayerUpdate, from source: PlayerSource) {
        let id = ObjectIdentifier(source)
        switch update {
        case .track(let new):
            tracks[id] = new
        case .stopped:
            tracks[id] = nil
        case .permissionDenied:
            denied.insert(id)
        case .permissionGranted:
            denied.remove(id)
        }

        // Whoever just started playing takes over. Otherwise stay put while there is something to show.
        if tracks[id]?.isPlaying == true {
            active = source
        } else if active.flatMap({ tracks[ObjectIdentifier($0)] })?.isPlaying != true {
            active = sources.first { tracks[ObjectIdentifier($0)]?.isPlaying == true }
                ?? active.flatMap { tracks[ObjectIdentifier($0)] == nil ? nil : $0 }
                ?? sources.first { tracks[ObjectIdentifier($0)] != nil }
        }

        track = active.flatMap { tracks[ObjectIdentifier($0)] }
        needsPermission = active.map { denied.contains(ObjectIdentifier($0)) } ?? false
        updateArtwork()
        updateIdleTimer()
        onChange?()
    }

    private func updateIdleTimer() {
        if track?.isPlaying == true {
            idleTimer?.invalidate()
            idleTimer = nil
            recentlyPlaying = true
        } else if track == nil {
            idleTimer?.invalidate()
            idleTimer = nil
            recentlyPlaying = false
        } else if recentlyPlaying, idleTimer == nil {
            idleTimer = Timer.scheduledTimer(withTimeInterval: Self.idleDelay, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.idleTimer = nil
                    self?.recentlyPlaying = false
                    self?.onChange?()
                }
            }
        }
    }

    private func updateArtwork() {
        guard let track, let active else {
            artworkTask?.cancel()
            artworkKey = nil
            artwork = nil
            tint = .white
            return
        }
        // The URL is part of the key because it can arrive after the title does.
        let key = "\(active.name)\n\(track.songKey)\n\(track.artworkURL?.absoluteString ?? "")"
        guard key != artworkKey else { return }
        artworkKey = key
        artworkTask?.cancel()
        artworkTask = Task {
            let data = await active.loadArtwork(for: track)
            guard !Task.isCancelled else { return }
            let image = data.flatMap(Self.thumbnail)
            withAnimation(.easeInOut(duration: 0.25)) {
                artwork = image.map { NSImage(cgImage: $0, size: .zero) }
                tint = image.flatMap(Self.tint) ?? .white
            }
        }
    }

    /// Covers are often 640 px or more; we draw them at 56 pt.
    private static func thumbnail(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 128,
        ] as CFDictionary)
    }

    /// The cover's average colour, lightened so it reads on black.
    private static func tint(of image: CGImage) -> Color? {
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let average = NSColor(deviceRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                              blue: CGFloat(pixel[2]) / 255, alpha: 1)
        return Color(hue: average.hueComponent, saturation: min(average.saturationComponent, 0.55),
                     brightness: max(average.brightnessComponent, 0.9))
    }
}
