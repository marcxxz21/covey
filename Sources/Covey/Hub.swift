import Combine
import SwiftUI

struct IslandAlert: Equatable {
    var icon: String
    var text: String
    var color: Color
    /// Read out by VoiceOver; the island itself only has room for the icon and text.
    var label: String
}

/// Everything the island can show, shared by the islands on all screens.
@MainActor
final class Hub {
    let playback: PlaybackModel
    let timer = CountdownTimer()
    let power = PowerMonitor()
    let privacy = PrivacyMonitor()
    private(set) var alert: IslandAlert?
    /// Sent when the island may need a different shape.
    let changed = PassthroughSubject<Void, Never>()

    private var alertTimer: Timer?

    init(playback: PlaybackModel) {
        self.playback = playback
        playback.onChange = { [weak self] in self?.changed.send() }
        timer.onChange = { [weak self] in self?.changed.send() }
        timer.onFinish = { [weak self] in
            NSSound(named: "Glass")?.play()
            self?.show(IslandAlert(icon: "timer", text: "Done", color: .orange, label: "Timer finished"), for: 10)
        }
        power.onAlert = { [weak self] alert, seconds in
            if Setting.batteryAlerts.isOn { self?.show(alert, for: seconds) }
        }
        privacy.onChange = { [weak self] in self?.changed.send() }
    }

    func start() {
        playback.start()
        power.start()
        privacy.start()
    }

    func show(_ alert: IslandAlert, for seconds: TimeInterval) {
        self.alert = alert
        alertTimer?.invalidate()
        alertTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.alert = nil
                self?.changed.send()
            }
        }
        changed.send()
    }

    func presentation(pointerInside: Bool) -> Presentation {
        var p = Presentation()
        p.dot = Setting.privacyDot.isOn ? privacy.use : nil
        let hasMusic = playback.track != nil
        if pointerInside, hasMusic || timer.isActive {
            p.mode = .expanded
            p.music = hasMusic
            p.timer = timer.isActive
        } else if let alert {
            p.mode = .compact
            p.alert = alert
        } else if playback.recentlyPlaying || timer.isActive {
            p.mode = .compact
            p.music = playback.recentlyPlaying && hasMusic
            p.timer = timer.isActive
        }
        return p
    }
}

/// What one island is showing right now.
struct Presentation: Equatable {
    enum Mode { case idle, compact, expanded }
    var mode = Mode.idle
    var music = false
    var timer = false
    var alert: IslandAlert?
    var dot: PrivacyUse?
}

/// Sizes for one screen.
struct NotchMetrics: Equatable {
    /// The real notch, or the empty middle of the pill on a screen without one.
    var notch = CGSize(width: 180, height: 32)
    var hasNotch = true

    /// Room reserved at the top of the open player, where the camera is.
    var topInset: CGFloat { hasNotch ? notch.height : 10 }

    /// Each width is the notch plus an even number: windows snap to whole points, so an odd
    /// difference would leave the shape half a point off the notch.
    func size(for p: Presentation) -> CGSize {
        switch p.mode {
        case .idle:
            return CGSize(width: notch.width + (p.dot == nil ? 0 : 44), height: notch.height)
        case .compact:
            let wing: CGFloat = (p.alert != nil || p.timer ? 66 : notch.height + 8) + (p.dot == nil ? 0 : 12)
            return CGSize(width: notch.width + 2 * wing, height: notch.height)
        case .expanded:
            let content: CGFloat = (p.music ? 142 : 0) + (p.timer ? (p.music ? 46 : 64) : 0)
            return CGSize(width: hasNotch ? notch.width + 182 : 360, height: topInset + content)
        }
    }
}
