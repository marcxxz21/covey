import AppKit
import SwiftUI

@MainActor
final class CountdownTimer: ObservableObject {
    static let presets = [1, 3, 5, 10, 15, 25, 30, 45, 60]

    @Published private(set) var endDate: Date?
    /// Time left while paused.
    @Published private(set) var pausedAt: TimeInterval?
    /// What a full ring stands for.
    private var total: TimeInterval = 0
    var onChange: (() -> Void)?
    var onFinish: (() -> Void)?

    private var finish: Timer?
    /// Keeps macOS from napping the app and ringing late. Held only while counting.
    private var activity: NSObjectProtocol?

    var isActive: Bool { endDate != nil || pausedAt != nil }
    var isPaused: Bool { pausedAt != nil }

    func remaining(at date: Date) -> TimeInterval {
        pausedAt ?? max(endDate?.timeIntervalSince(date) ?? 0, 0)
    }

    /// How much is left, 0...1.
    func fraction(at date: Date) -> Double { total > 0 ? min(remaining(at: date) / total, 1) : 0 }

    func start(_ seconds: TimeInterval) {
        total = seconds
        run(for: seconds)
    }

    func togglePause() {
        if let pausedAt { run(for: pausedAt) } else if endDate != nil { set(endDate: nil, pausedAt: remaining(at: Date())) }
    }

    func add(_ seconds: TimeInterval) {
        guard isActive else { return }
        let left = remaining(at: Date()) + seconds
        total = max(total, left)
        if isPaused { set(endDate: nil, pausedAt: left) } else { run(for: left) }
    }

    func cancel() { set(endDate: nil, pausedAt: nil) }

    private func run(for seconds: TimeInterval) { set(endDate: Date().addingTimeInterval(seconds), pausedAt: nil) }

    private func set(endDate: Date?, pausedAt: TimeInterval?) {
        finish?.invalidate()
        finish = nil
        self.endDate = endDate
        self.pausedAt = pausedAt
        if let endDate {
            activity = activity ?? ProcessInfo.processInfo.beginActivity(
                options: .userInitiatedAllowingIdleSystemSleep, reason: "Timer running")
            let timer = Timer(fire: endDate, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.cancel()
                    self?.onFinish?()
                }
            }
            RunLoop.main.add(timer, forMode: .common)   // also while a menu is open
            finish = timer
        } else if let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        onChange?()
    }

    static func format(_ time: TimeInterval) -> String {
        let s = Int(time.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// The time left, redrawn once a second and exactly when the second changes.
struct CountdownText: View {
    @ObservedObject var timer: CountdownTimer
    var size: CGFloat
    /// Adds a ring that empties, like the timer in the Dynamic Island.
    var hasRing = false

    var body: some View {
        let left = timer.remaining(at: Date())
        let firstTick = (timer.endDate ?? Date()).addingTimeInterval(-left.rounded(.up))
        TimelineView(.periodic(from: firstTick, by: timer.isPaused ? 3600 : 1)) { context in
            // Nudged past the tick, so rounding up cannot land on the second that just ended.
            let now = context.date.addingTimeInterval(0.02)
            HStack(spacing: Self.ringGap) {
                if hasRing { ring(timer.fraction(at: now)) }
                Text(CountdownTimer.format(timer.remaining(at: now)))
                    .font(.system(size: size, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(timer.isPaused ? Color.orange.opacity(0.6) : .orange)
        }
    }

    static let ringSize: CGFloat = 12, ringGap: CGFloat = 5

    private func ring(_ fraction: Double) -> some View {
        ZStack {
            Circle().inset(by: 1.25).stroke(lineWidth: 2.5).opacity(0.3)
            Circle().inset(by: 1.25).trim(from: 0, to: fraction)
                .stroke(style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: Self.ringSize, height: Self.ringSize)
        .accessibilityHidden(true)
    }
}
