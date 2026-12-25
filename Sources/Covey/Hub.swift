import Combine
import SwiftUI

struct IslandAlert: Equatable {
    var icon: String
    var text: String
    var color: Color
    /// Read out by VoiceOver; the island itself only has room for the icon and text.
    var label: String
    /// Shows a green checkmark instead of the text.
    var isCheck = false
}

/// Everything the island can show, shared by the islands on all screens.
@MainActor
final class Hub {
    let playback: PlaybackModel
    let timer = CountdownTimer()
    let power = PowerMonitor()
    let shelf = FileShelf()
    let output = AudioOutput()
    private(set) var alert: IslandAlert?
    /// Sent when the island may need a different shape.
    let changed = PassthroughSubject<Void, Never>()

    private var alertTimer: Timer?
    /// Something was just dropped: the tray shows for a moment.
    private var dropTimer: Timer?

    init(playback: PlaybackModel) {
        self.playback = playback
        playback.onChange = { [weak self] in self?.changed.send() }
        timer.onChange = { [weak self] in self?.changed.send() }
        shelf.onChange = { [weak self] in self?.changed.send() }
        shelf.onAccept = { [weak self] in
            self?.confirmDrop()
        }
        timer.onFinish = { [weak self] in
            NSSound(named: "Glass")?.play()
            self?.show(IslandAlert(icon: "timer", text: "Done", color: .orange, label: "Timer finished"), for: 10)
        }
        power.onAlert = { [weak self] alert, seconds in
            if Setting.batteryAlerts.isOn { self?.show(alert, for: seconds) }
        }
        output.onHeadphones = { [weak self] device in
            guard let self, alert == nil, Setting.headphoneAlerts.isOn else { return }   // the others matter more
            show(IslandAlert(icon: device.icon, text: "Connected", color: .white, label: device.name, isCheck: true), for: 3)
        }
    }

    func start() {
        playback.start()
        power.start()
        output.start()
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

    private func confirmDrop() {
        dropTimer?.invalidate()
        dropTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dropTimer = nil
                self?.changed.send()
            }
        }
        changed.send()
    }

    func presentation(pointerInside: Bool, filesOpen: Bool = false, dropping: Bool = false) -> Presentation {
        var p = Presentation()
        if dropping {
            p.mode = .expanded
            p.files = true
            p.filesOpen = true
            p.dropping = true
            return p
        }
        let hasMusic = playback.track != nil
        if pointerInside, hasMusic || timer.isActive || (filesOpen && shelf.isActive) {
            p.mode = .expanded
            p.music = hasMusic
            p.timer = timer.isActive
            p.files = shelf.isActive
            p.filesOpen = filesOpen && shelf.isActive
        } else if let alert {
            p.mode = .compact
            p.alert = alert
            p.bubble = timerBubble
        } else if dropTimer != nil, shelf.isActive {
            p.mode = .compact
            p.files = true
            p.bubble = timerBubble
        } else if playback.recentlyPlaying, hasMusic {
            p.mode = .compact
            p.music = true
            p.bubble = timerBubble
        } else if timer.isActive {
            p.mode = .compact
            p.timer = true
        } else if shelf.isActive {
            p.mode = pointerInside ? .compact : .idle   // held files alone only show on hover
            p.files = true
        }
        return p
    }

    /// Room for the timer beside the island, or 0 without one.
    private var timerBubble: CGFloat {
        guard timer.isActive else { return 0 }
        let text = CountdownTimer.format(timer.remaining(at: Date())) as NSString
        let font = NSFont.monospacedDigitSystemFont(ofSize: NotchMetrics.bubbleText, weight: .semibold)
        return (text.size(withAttributes: [.font: font]).width + CountdownText.ringSize + CountdownText.ringGap
            + 2 * NotchMetrics.bubblePadding).rounded(.up) + 1
    }
}

/// What one island is showing right now.
struct Presentation: Equatable {
    enum Mode { case idle, compact, expanded }
    var mode = Mode.idle
    var music = false
    var timer = false
    /// Files are held: the tray button is there, but the files stay hidden until it is clicked.
    var files = false
    var filesOpen = false
    /// A file is being dragged here: only the places to drop it are shown.
    var dropping = false
    var alert: IslandAlert?
    /// Width of the timer's own bubble, when something else has the island. 0 without one.
    var bubble: CGFloat = 0
}

/// Sizes for one screen.
struct NotchMetrics: Equatable {
    /// The real notch, or the empty middle of the pill on a screen without one.
    var notch = CGSize(width: 180, height: 32)
    var hasNotch = true

    static let bubblePadding: CGFloat = 9, bubbleText: CGFloat = 12
    /// Smaller beside a real notch, whose flare already leaves some room.
    var bubbleGap: CGFloat { hasNotch ? 2 : 6 }
    var bubbleHeight: CGFloat { hasNotch ? notch.height - 6 : notch.height }

    /// Room reserved at the top of the open player, where the camera is.
    var topInset: CGFloat { hasNotch ? notch.height : 10 }

    /// Each width is the notch plus an even number: windows snap to whole points, so an odd
    /// difference would leave the shape half a point off the notch.
    func size(for p: Presentation) -> CGSize {
        switch p.mode {
        case .idle:
            return p.files && !hasNotch ? size(for: Presentation(mode: .compact, files: true)) : notch
        case .compact:
            if p.files { return CGSize(width: notch.width + (hasNotch ? 104 : 24), height: notch.height) }
            let wing: CGFloat = p.alert?.isCheck == true ? notch.height + 14 : p.alert != nil || p.timer ? 66 : notch.height + 8
            return CGSize(width: notch.width + 2 * wing, height: notch.height)
        case .expanded:
            return CGSize(width: hasNotch ? notch.width + 182 : 360, height: topInset + shelfTop(for: p) + (p.filesOpen ? 80 : 0))
        }
    }
    /// Where the files start in the open player: below the music and the timer.
    func shelfTop(for p: Presentation) -> CGFloat {
        (p.music ? 142 : 0) + (p.timer ? (p.music ? 46 : 64) : 0)
    }
}
