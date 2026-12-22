import AppKit
import SwiftUI

/// The little "playing" bars. Core Animation runs them in the window server, so they cost this
/// app no CPU, and they are removed entirely when paused.
struct EqualizerBars: NSViewRepresentable {
    var isPlaying: Bool
    var color: Color

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ view: BarsView, context: Context) {
        view.update(isPlaying: isPlaying, color: NSColor(color).cgColor)
    }

    final class BarsView: NSView {
        static let size = CGSize(width: 16, height: 14)
        private var bars: [CALayer] = []
        private var animating = false
        private var isPlaying = false

        init() {
            super.init(frame: CGRect(origin: .zero, size: Self.size))
            wantsLayer = true
            for index in 0..<4 {
                let bar = CALayer()
                bar.bounds = CGRect(x: 0, y: 0, width: 2.5, height: Self.size.height)
                bar.position = CGPoint(x: 1.25 + CGFloat(index) * 4.5, y: Self.size.height / 2)
                bar.cornerRadius = 1.25
                bar.transform = CATransform3DMakeScale(1, 0.25, 1)
                layer?.addSublayer(bar)
                bars.append(bar)
            }
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        func update(isPlaying: Bool, color: CGColor) {
            self.isPlaying = isPlaying
            bars.forEach { $0.backgroundColor = color }
            sync()
        }

        // Core Animation drops animations when a view leaves its window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            animating = false
            sync()
        }

        private func sync() {
            let should = isPlaying && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            guard should != animating else { return }
            animating = should
            let patterns: [[CGFloat]] = [
                [0.35, 0.80, 0.45, 1.00, 0.35], [0.90, 0.40, 0.75, 0.30, 0.90],
                [0.50, 1.00, 0.35, 0.70, 0.50], [0.70, 0.30, 0.90, 0.50, 0.70],
            ]
            for (index, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                guard should else { continue }
                let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                animation.values = patterns[index]
                animation.duration = 1.1 + Double(index) * 0.13
                animation.repeatCount = .infinity
                animation.calculationMode = .cubic
                animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
                bar.add(animation, forKey: "bounce")
            }
        }
    }
}
