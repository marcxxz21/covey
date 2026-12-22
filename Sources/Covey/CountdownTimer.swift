import AppKit
import SwiftUI

@MainActor
final class CountdownTimer: ObservableObject {
    static let presets = [1, 3, 5, 10, 15, 25, 30, 45, 60]

    @Published private(set) var endDate: Date?
    /// Time left while paused.
    @Published private(set) var pausedAt: TimeInterval?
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

    func start(_ seconds: TimeInterval) { run(for: seconds) }

    func togglePause() {
        if let pausedAt { run(for: pausedAt) } else if endDate != nil { set(endDate: nil, pausedAt: remaining(at: Date())) }
    }

    func add(_ seconds: TimeInterval) {
        guard isActive else { return }
        let total = remaining(at: Date()) + seconds
        if isPaused { set(endDate: nil, pausedAt: total) } else { run(for: total) }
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

    var body: some View {
        let left = timer.remaining(at: Date())
        let firstTick = (timer.endDate ?? Date()).addingTimeInterval(-left.rounded(.up))
        TimelineView(.periodic(from: firstTick, by: timer.isPaused ? 3600 : 1)) { context in
            // Nudged past the tick, so rounding up cannot land on the second that just ended.
            Text(CountdownTimer.format(timer.remaining(at: context.date.addingTimeInterval(0.02))))
                .font(.system(size: size, weight: .semibold).monospacedDigit())
                .foregroundStyle(timer.isPaused ? Color.orange.opacity(0.6) : .orange)
                .lineLimit(1)
                .fixedSize()
        }
    }
}
