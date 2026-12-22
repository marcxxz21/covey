import AppKit
import SwiftUI

/// The little "playing" bars. macOS draws them, so they cost this app no CPU, but every redraw costs
/// macOS some. So all bars step together, a few times a second, instead of gliding at 30 frames a
/// second: with music playing all day, that adds up. They are removed entirely when paused.
struct EqualizerBars: NSViewRepresentable {
    var isPlaying: Bool
    var color: Color

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ view: BarsView, context: Context) {
        view.update(isPlaying: isPlaying, color: NSColor(color).cgColor)
    }

    final class BarsView: NSView {
        static let size = CGSize(width: 16, height: 14)
        private static let steps = 64
        private static let stepsPerSecond = 8.0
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
            for (index, bar) in bars.enumerated() {
                bar.removeAllAnimations()
                guard should else { continue }
                let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
                // Whole waves per loop, so it repeats without a jump. Slow ones, so each step is small.
                let waves = [5.0, 6, 4, 7][index]
                animation.values = (0..<Self.steps).map { step in
                    NSNumber(value: 0.62 + 0.36 * sin(2 * .pi * waves * Double(step) / Double(Self.steps) + Double(index) * 1.7))
                }
                animation.duration = Double(Self.steps) / Self.stepsPerSecond
                animation.repeatCount = .infinity
                animation.calculationMode = .discrete
                bar.add(animation, forKey: "bounce")
            }
        }
    }
}
