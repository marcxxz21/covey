import SwiftUI

/// Square at the screen edge with small outward flares, rounded at the bottom, like the notch itself.
/// With a `topRadius` it is a free-floating pill instead.
struct NotchShape: Shape {
    var flare: CGFloat
    var radius: CGFloat
    var topRadius: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(flare, AnimatablePair(radius, topRadius)) }
        set { flare = newValue.first; radius = newValue.second.first; topRadius = newValue.second.second }
    }

    func path(in r: CGRect) -> Path {
        if topRadius > 0 {
            return Path(roundedRect: r, cornerRadius: min(radius, r.height / 2), style: .continuous)
        }
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + flare, y: r.minY + flare), control: CGPoint(x: r.minX + flare, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + flare, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + flare + radius, y: r.maxY), control: CGPoint(x: r.minX + flare, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - flare - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - flare, y: r.maxY - radius), control: CGPoint(x: r.maxX - flare, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - flare, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - flare, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct NotchView: View {
    @ObservedObject var state: IslandState
    @ObservedObject var model: PlaybackModel
    @ObservedObject var timer: CountdownTimer
    var onClick: () -> Void

    private var shown: Presentation { state.presentation }
    private var metrics: NotchMetrics { state.metrics }
    private var expanded: Bool { shown.mode == .expanded }
    private var notch: CGSize { metrics.notch }
    private var size: CGSize { metrics.size(for: shown) }
    private var smallCover: CGFloat { min(22, notch.height - 8) }
    /// Space the camera/mic dot takes at the right end of the compact island.
    private var dotSpace: CGFloat { !expanded && shown.dot != nil ? 12 : 0 }

    private var shape: NotchShape {
        metrics.hasNotch
            ? NotchShape(flare: shown.mode == .idle && shown.dot == nil ? 0 : 6, radius: expanded ? 24 : 9)
            : NotchShape(flare: 0, radius: expanded ? 24 : notch.height / 2, topRadius: 1)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
            if shown.mode != .idle, shown.music, let track = model.track { music(track) }
            if shown.timer { expanded ? AnyView(timerRow) : AnyView(compactTimer) }
            if let alert = shown.alert { alertRow(alert) }
            if let dot = shown.dot { privacyDot(dot) }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture(perform: onClick)
        .contextMenu {
            Menu("Start Timer") {
                ForEach(CountdownTimer.presets, id: \.self) { minutes in
                    Button("\(minutes) min") { timer.start(TimeInterval(minutes * 60)) }
                }
            }
            Button("Quit Covey") { NSApp.terminate(nil) }
        }
        .opacity(metrics.hasNotch || shown.mode != .idle || shown.dot != nil ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    /// One cover and one set of bars, which travel between the small and the open layout.
    @ViewBuilder private func music(_ track: Track) -> some View {
        if expanded {
            details(track).transition(.opacity)
        }
        cover
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, expanded ? 26 : 14)
            .padding(.top, expanded ? metrics.topInset + 6 : (notch.height - smallCover) / 2)
            .transition(.opacity)
        if expanded || !shown.timer {   // the countdown takes the bars' place in the small layout
            EqualizerBars(isPlaying: track.isPlaying, color: model.tint)
                .frame(width: 16, height: 14)
                .accessibilityHidden(true)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, expanded ? 26 : 16 + dotSpace)
                .padding(.top, expanded ? metrics.topInset + 27 : (notch.height - 14) / 2)
                .transition(.opacity)
        }
    }

    // MARK: Small layouts

    private func ends<Left: View, Right: View>(@ViewBuilder _ left: () -> Left, @ViewBuilder _ right: () -> Right) -> some View {
        HStack(spacing: 0) {
            left()
            Spacer(minLength: 0)
            right()
        }
        .padding(.leading, 16)
        .padding(.trailing, 16 + dotSpace)
        .frame(height: notch.height)
        .transition(.opacity)
    }

    private var compactTimer: some View {
        ends {
            if !shown.music {
                Image(systemName: "timer").symbolRenderingMode(.monochrome)
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(.orange)
            }
        } _: {
            CountdownText(timer: timer, size: 13)
        }
    }

    private func alertRow(_ alert: IslandAlert) -> some View {
        ends {
            Image(systemName: alert.icon).symbolRenderingMode(.monochrome).font(.system(size: 14, weight: .semibold))
        } _: {
            Text(alert.text).font(.system(size: 13, weight: .semibold).monospacedDigit()).lineLimit(1).fixedSize()
        }
        .foregroundStyle(alert.color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(alert.label), \(alert.text)")
    }

    private func privacyDot(_ use: PrivacyUse) -> some View {
        Circle()
            .fill(use == .camera ? .green : .orange)
            .frame(width: 6, height: 6)
            .accessibilityLabel(use == .camera ? "Camera in use" : "Microphone in use")
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, expanded ? 26 : 14)
            .padding(.top, expanded ? max((metrics.topInset - 6) / 2, 8) : (notch.height - 6) / 2)
            .transition(.opacity)
    }

    // MARK: Open layout

    private var timerRow: some View {
        HStack(spacing: 8) {
            CountdownText(timer: timer, size: shown.music ? 20 : 28)
            Spacer(minLength: 0)
            Button("+1 min") { timer.add(60) }
                .buttonStyle(TimerButtonStyle())
            Button { timer.togglePause() } label: { Image(systemName: timer.isPaused ? "play.fill" : "pause.fill") }
                .buttonStyle(TimerButtonStyle())
                .accessibilityLabel(timer.isPaused ? "Resume timer" : "Pause timer")
            Button { timer.cancel() } label: { Image(systemName: "xmark") }
                .buttonStyle(TimerButtonStyle())
                .accessibilityLabel("Cancel timer")
        }
        .padding(.horizontal, 26)
        .frame(width: size.width, height: shown.music ? 34 : 52)
        .padding(.top, metrics.topInset + (shown.music ? 138 : 2))
        .transition(.opacity)
    }

    private var cover: some View {
        let side: CGFloat = expanded ? 56 : smallCover
        return ZStack {
            Color(white: 0.18)
            if let artwork = model.artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: side * 0.45))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: expanded ? 10 : 5, style: .continuous))
        .accessibilityHidden(true)
    }

    private func details(_ track: Track) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 56)
            .padding(.leading, 56 + 12)
            .padding(.trailing, 16 + 12)

            if model.needsPermission {
                permissionHint
            } else {
                ProgressRow(track: track, seek: model.seek).padding(.top, 9)
                controls(track).padding(.top, 4)
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, metrics.topInset + 6)
        // Fixed width, so text does not re-wrap while the shape grows around it.
        .frame(width: metrics.hasNotch ? notch.width + 182 : 360)
    }

    private func controls(_ track: Track) -> some View {
        HStack(spacing: 20) {
            button("backward.fill", "Previous", size: 16) { model.send(.previous) }
            button(track.isPlaying ? "pause.fill" : "play.fill", track.isPlaying ? "Pause" : "Play", size: 22) {
                model.send(.playPause)
            }
            button("forward.fill", "Next", size: 16) { model.send(.next) }
        }
    }

    private func button(_ symbol: String, _ label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size))
        }
        .buttonStyle(ControlStyle())
        .accessibilityLabel(label)
    }

    private var permissionHint: some View {
        VStack(spacing: 8) {
            Text("Allow Covey to control \(model.playerName)")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
            Button("Open System Settings", action: openAutomationSettings)
                .font(.system(size: 12, weight: .medium))
        }
        .padding(.top, 12)
    }
}

func openAutomationSettings() {
    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
}

private struct ControlStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .frame(width: 44, height: 36)
            .background(.white.opacity(hovering ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
    }
}

private struct TimerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(minWidth: 34)
            .frame(height: 28)
            .background(.white.opacity(configuration.isPressed ? 0.28 : 0.14), in: Capsule())
            .contentShape(Capsule())
    }
}

private struct ProgressRow: View {
    var track: Track
    var seek: (TimeInterval) -> Void
    /// Where the user is dragging to, 0...1.
    @State private var scrub: Double?
    @State private var hovering = false

    var body: some View {
        // Ticks only while this view exists, i.e. while the player is open.
        TimelineView(.periodic(from: .now, by: track.isPlaying ? 0.5 : 60)) { context in
            let live = track.elapsed(at: max(context.date, track.sampledAt))
            let elapsed = scrub.map { $0 * track.duration } ?? live
            HStack(spacing: 8) {
                Text(Self.format(elapsed)).frame(width: 40, alignment: .leading)
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.22))
                        Capsule().fill(.white.opacity(0.9))
                            .frame(width: track.duration > 0 ? geometry.size.width * elapsed / track.duration : 0)
                    }
                    .frame(height: hovering || scrub != nil ? 8 : 5)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { scrub = min(max($0.location.x / geometry.size.width, 0), 1) }
                        .onEnded { _ in
                            if let scrub, track.duration > 0 { seek(scrub * track.duration) }
                            scrub = nil
                        })
                }
                .onHover { hovering = $0 }
                .animation(.easeOut(duration: 0.12), value: hovering)
                .accessibilityElement()
                .accessibilityLabel("Position")
                .accessibilityValue(Self.format(elapsed))
                Text(track.duration > 0 ? "-" + Self.format(max(track.duration - elapsed, 0)) : "").frame(width: 40, alignment: .trailing)
            }
            .font(.system(size: 11).monospacedDigit())
            .foregroundStyle(.white.opacity(0.65))
            .lineLimit(1)
        }
        .frame(height: 16)
    }

    private static func format(_ time: TimeInterval) -> String {
        let s = Int(time)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }
}
