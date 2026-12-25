import SwiftUI

/// The bird from every side, drawn in 3D beforehand. Only in memory while it is out.
struct BirdFrames {
    /// The poses it stops at: sideways, looking at you, pointing right.
    static let look = 8.0, point = 26.0
    static let cell = CGSize(width: 112, height: 160)
    /// How much of the neck is above the notch's edge, so it can bounce without coming loose.
    static let spare: CGFloat = 24.15
    private static let columns = 10, turns = 27

    let bodies: [CGImage], feathers: [CGImage]
    /// Half closed and closed, for looking at you and for pointing.
    let blinks: [CGImage]

    /// Dressed up on special days.
    static func load(for holiday: Holiday?) -> BirdFrames? {
        let usual = Bundle.main.url(forResource: "Bird", withExtension: "heic")
        return load(from: holiday.flatMap { Bundle.main.url(forResource: "Bird-\($0.outfit())", withExtension: "heic") } ?? usual)
    }

    static func load(from url: URL?) -> BirdFrames? {
        guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        let size = CGSize(width: cell.width * 2, height: cell.height * 2)
        let all = (0..<(2 * turns + 4)).compactMap { i in
            sheet.cropping(to: CGRect(x: CGFloat(i % columns) * size.width, y: CGFloat(i / columns) * size.height,
                                      width: size.width, height: size.height))
        }
        guard all.count == 2 * turns + 4 else { return nil }
        return BirdFrames(bodies: Array(all[..<turns]), feathers: Array(all[turns..<(2 * turns)]), blinks: Array(all[(2 * turns)...]))
    }

    func body(turn: Double, lid: Int) -> CGImage {
        let i = min(max(Int(turn.rounded()), 0), bodies.count - 1)
        if lid > 0, i == Int(Self.look) { return blinks[lid - 1] }
        if lid > 0, i == Int(Self.point) { return blinks[lid + 1] }
        return bodies[i]
    }
}

struct BirdView: View {
    static let size = CGSize(width: 272, height: 156)
    /// Where its neck is in the window, and how far that is from the middle of the notch.
    static let axis: CGFloat = 76, fromCenter: CGFloat = 22
    private static let labelStart = axis + 43, labelMiddle: CGFloat = 67, labelHeight: CGFloat = 31

    @ObservedObject var state: BirdState
    let frames: BirdFrames
    let visit: Bird.Visit
    var onClick: () -> Void

    static func isOn(_ point: CGPoint, pointing: Bool) -> Bool {
        let bird = CGRect(x: axis - 40, y: 0, width: 82, height: 134)
        let label = CGRect(x: axis, y: labelMiddle - 24, width: size.width - axis, height: 48)
        return bird.contains(point) || (pointing && label.contains(point))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                Pose(turn: state.turn) { Image(decorative: frames.body(turn: $0, lid: state.lid), scale: 2) }
                Pose(turn: state.turn) { Image(decorative: frames.feathers[min(max(Int($0.rounded()), 0), frames.feathers.count - 1)], scale: 2) }
                    .rotationEffect(.degrees(state.swing), anchor: UnitPoint(x: 0.5, y: 0.75))   // where it leaves the head
            }
            .rotationEffect(.degrees(state.lean), anchor: UnitPoint(x: 0.5, y: BirdFrames.spare / BirdFrames.cell.height))   // from the notch
            .shadow(color: .black.opacity(0.28), radius: 5, y: 2)   // it is nearly white, and so are many windows
            .contentShape(Rectangle())
            .onTapGesture(perform: onClick)
            .accessibilityHidden(true)
            .opacity(state.reduceMotion && !state.isOut ? 0 : 1)
            .offset(x: Self.axis - BirdFrames.cell.width / 2,
                    y: -BirdFrames.spare - (state.isOut || state.reduceMotion ? 0 : 142) + state.dip)

            ZStack(alignment: .leading) {   // stays put, so the label grows out of the beak and not from a corner
                if state.isPointing { label.transition(.scale(scale: 0.5, anchor: .leading).combined(with: .opacity)) }
            }
            .frame(width: Self.size.width - Self.labelStart, height: Self.labelHeight, alignment: .leading)
            .offset(x: Self.labelStart, y: Self.labelMiddle - Self.labelHeight / 2)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .environment(\.colorScheme, .dark)
    }

    private var isUpdate: Bool {
        if case .update = visit { true } else { false }
    }

    private var words: String {
        switch visit {
        case .update(let version): version
        case .hello(let words): words
        }
    }

    private var label: some View {
        HStack(spacing: 9) {
            Text(words).font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
            if isUpdate {
                Button("Get", action: onClick)
                    .buttonStyle(GetButtonStyle())
                    .accessibilityLabel("Get Covey \(words)")
            }
        }
        .lineLimit(1)
        .padding(.leading, 13)
        .padding(.trailing, isUpdate ? 5 : 13)
        .frame(height: Self.labelHeight)
        .background(.black, in: Capsule())
        .fixedSize()
    }
}

/// Goes through the frames in between while the turn animates.
private struct Pose: View, Animatable {
    var turn: Double
    var image: (Double) -> Image
    var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }
    var body: some View { image(turn) }
}

/// The blue of the icon.
private struct GetButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 21)
            .background(Color(red: 0.165, green: 0.435, blue: 0.91), in: Capsule())
            .brightness(configuration.isPressed ? -0.1 : hovering ? 0.08 : 0)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
            .animation(.easeOut(duration: 0.12), value: hovering)
    }
}
