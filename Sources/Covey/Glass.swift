import SwiftUI

/// What the island is made of.
enum Look: String, CaseIterable {
    case black, glass
    static let key = "look"

    static var current: Look {
        get { UserDefaults.standard.string(forKey: key).flatMap(Look.init) ?? .black }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    var title: String { self == .black ? "Black" : "Glass" }

    @MainActor static var isGlass: Bool {
        current == .glass && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }
}

/// Liquid Glass, or a plain blur before macOS 26, darkened a little so white text stays readable.
struct GlassBackground: View {
    var shape: NotchShape
    /// Height that stays black around the camera, before fading into glass. 0 for a pill.
    var solid: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            if #available(macOS 26, *) {
                shape.fill(.black.opacity(0.18))   // behind the glass, so it picks its dark style over a white window
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                BehindWindowBlur()
                Color.black.opacity(0.35)
            }
            if solid > 0 {
                VStack(spacing: 0) {
                    Color.black.frame(height: solid)
                    LinearGradient(stops: Self.fade, startPoint: .top, endPoint: .bottom).frame(height: 80)
                }
            }
        }
    }

    /// Eased at both ends, so no band shows where the black stops.
    private static let fade = (0...12).map { step in
        let t = Double(step) / 12
        return Gradient.Stop(color: .black.opacity(1 - t * t * (3 - 2 * t)), location: t)
    }
}

private struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active   // the panel is never key
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
