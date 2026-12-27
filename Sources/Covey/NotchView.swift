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
            var p = Path(roundedRect: r, cornerRadius: min(radius, r.height / 2), style: .continuous)
            p.move(to: r.origin)   // clipping to a plain rounded rectangle lags behind while the height animates
            return p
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

extension AnyTransition {
    /// Gone before the shrinking player reaches it.
    static var quickOut: AnyTransition { .asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.1))) }

    /// Out first, then in, so two things in the same place never show through each other.
    static var swap: AnyTransition {
        .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.12)),
                    removal: .opacity.animation(.easeOut(duration: 0.18)))
    }
}

struct NotchView: View {
    @ObservedObject var state: IslandState
    @ObservedObject var model: PlaybackModel
    @ObservedObject var timer: CountdownTimer
    @ObservedObject var shelf: FileShelf
    @ObservedObject var output: AudioOutput
    var onClick: () -> Void
    var onTray: () -> Void
    @State private var outputAnchor = NSView()

    private var shown: Presentation { state.presentation }
    private var metrics: NotchMetrics { state.metrics }
    private var expanded: Bool { shown.mode == .expanded }
    private var notch: CGSize { metrics.notch }
    private var size: CGSize { metrics.size(for: shown) }
    /// Next to the camera only black blends in, so there glass waits until the player opens.
    private var isGlass: Bool { state.isGlass && (expanded || !metrics.hasNotch) }
    private var smallCover: CGFloat { min(22, notch.height - 8) }

    private var shape: NotchShape {
        metrics.hasNotch
            ? NotchShape(flare: shown.mode == .idle ? 0 : 6, radius: expanded ? 24 : 9)
            : NotchShape(flare: 0, radius: expanded ? 24 : notch.height / 2, topRadius: 1)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if shown.bubble > 0 { timerBubble }   // behind the island, which it comes out of
            island
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var island: some View {
        ZStack(alignment: .top) {
            if shown.mode != .idle, shown.music, let track = model.track { music(track) }
            if shown.timer { expanded ? AnyView(timerRow) : AnyView(compactTimer) }
            if shown.files, shown.mode == .compact { compactFiles }
            if shown.filesOpen { files }
            if expanded, shown.files, !shown.dropping { trayPlace }
            if let alert = shown.alert { alertRow(alert) }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        // Not in the stack: what leaves a stack drops to its back, and would vanish behind this instead of fading.
        .background {
            if isGlass {
                GlassBackground(shape: shape, solid: metrics.hasNotch ? notch.height : 0).transition(.opacity)
            } else {
                Color.black
            }
        }
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture(perform: onClick)
        .contextMenu { menu }
        .opacity(metrics.hasNotch || shown.mode != .idle ? 1 : shown.files ? 0.02 : 0)
    }

    @ViewBuilder private var menu: some View {
        Menu("Start Timer") {
            ForEach(CountdownTimer.presets, id: \.self) { minutes in
                Button("\(minutes) min") { timer.start(TimeInterval(minutes * 60)) }
            }
            Divider()
            Button("Custom…") { CustomTimerWindow.show(for: timer) }
        }
        if !shelf.files.isEmpty {
            Button("Remove All Files", action: shelf.removeAll)
        }
        Divider()
        Button("Settings…", action: SettingsWindow.show)
        Button("Quit Covey") { NSApp.terminate(nil) }
    }

    /// The timer next to the island, so it never has to take the place of the music.
    private var timerBubble: some View {
        let height = metrics.bubbleHeight
        let shape = NotchShape(flare: 0, radius: height / 2, topRadius: 1)
        return CountdownText(timer: timer, size: NotchMetrics.bubbleText, hasRing: true)
            .padding(.horizontal, NotchMetrics.bubblePadding)
            .frame(height: height)
            .background {
                if state.isGlass, !metrics.hasNotch { GlassBackground(shape: shape, solid: 0) } else { Color.black }
            }
            .clipShape(shape)
            .contentShape(shape)
            .onTapGesture(perform: onClick)
            .contextMenu { menu }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Timer, \(CountdownTimer.format(timer.remaining(at: Date()))) left")
            // Grows out of the island's edge, and is drawn back into it.
            .transition(.scale(scale: 0.4, anchor: .leading).combined(with: .opacity))
            .frame(width: shown.bubble, alignment: .leading)
            .offset(x: size.width / 2 + metrics.bubbleGap + shown.bubble / 2, y: (notch.height - height) / 2)
    }

    /// One cover and one set of bars, which travel between the small and the open layout.
    @ViewBuilder private func music(_ track: Track) -> some View {
        if expanded {
            details(track).transition(.quickOut)
            openButton.transition(.quickOut)
            if let isFavorite = track.isFavorite { favoriteButton(isFavorite).transition(.quickOut) }
        }
        cover
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, expanded ? 26 : 14)
            .padding(.top, expanded ? metrics.topInset + 6 : (notch.height - smallCover) / 2)
            .allowsHitTesting(!expanded)   // clicks belong to `openButton` underneath
            .transition(.swap)
        EqualizerBars(isPlaying: track.isPlaying, color: model.tint)
            .frame(width: 16, height: 14)
            .accessibilityHidden(true)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, expanded ? 26 : 16)
            .padding(.top, expanded ? metrics.topInset + 27 : (notch.height - 14) / 2)
            .allowsHitTesting(!expanded)
            .transition(.swap)
    }

    // MARK: Small layouts

    private func ends<Left: View, Right: View>(@ViewBuilder _ left: () -> Left, @ViewBuilder _ right: () -> Right) -> some View {
        HStack(spacing: 0) {
            left()
            Spacer(minLength: 0)
            right()
        }
        .padding(.horizontal, 16)
        .frame(height: notch.height)
        .transition(.swap)
    }

    private var compactTimer: some View {
        ends {
            Image(systemName: "timer").symbolRenderingMode(.monochrome)
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.orange)
        } _: {
            // Smaller from ten hours up, or it would run under the notch.
            CountdownText(timer: timer, size: timer.remaining(at: Date()) >= 36000 ? 11 : 13)
        }
    }

    /// Tray and number together: beside the camera, or in the middle of a pill.
    private var compactFiles: some View {
        trayLabel
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, alignment: metrics.hasNotch ? .trailing : .center)
            .padding(.trailing, metrics.hasNotch ? 14 : 0)
            .frame(height: notch.height)
            .transition(.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Files held: \(heldCount)")
    }

    private var heldCount: Int { shelf.files.count + shelf.arriving }

    private var trayLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "tray.full").font(.system(size: 12, weight: .medium))
            Text("\(heldCount)").font(.system(size: 12, weight: .semibold).monospacedDigit())
        }
        .fixedSize()
    }

    private func alertRow(_ alert: IslandAlert) -> some View {
        ends {
            Image(systemName: alert.icon).symbolRenderingMode(.monochrome).font(.system(size: 14, weight: .semibold))
        } _: {
            if alert.isCheck {
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.green)
            } else {
                Text(alert.text).font(.system(size: 13, weight: .semibold).monospacedDigit()).lineLimit(1).fixedSize()
            }
        }
        .foregroundStyle(alert.color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(alert.label), \(alert.text)")
    }

    // MARK: Open layout

    private var timerRow: some View {
        HStack(spacing: 8) {
            CountdownText(timer: timer, size: shown.music ? 20 : 28)
            Spacer(minLength: 0)
            if shown.files, !shown.music, !metrics.hasNotch { trayButton }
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

    /// Beside the camera, where the open player is empty. A pill has no such place, so there it sits
    /// next to the bars, or in the timer's row.
    @ViewBuilder private var trayPlace: some View {
        if metrics.hasNotch {
            trayButton
                .frame(height: notch.height)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 19)
                .transition(.opacity)
        } else if shown.music {
            trayButton
                .frame(height: 56)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 26 + 16 + 8)
                .padding(.top, metrics.topInset + 6)
                .transition(.opacity)
        }
    }

    private var trayButton: some View {
        Button(action: onTray) { trayLabel }
        .buttonStyle(TrayStyle(isOn: shown.filesOpen))
        .help(shown.filesOpen ? "Hide Files" : "Show Files")
        .accessibilityLabel(shown.filesOpen ? "Hide files" : "Show files, \(heldCount) held")
    }

    private var files: some View {
        ShelfView(shelf: shelf, isDropping: shown.dropping, target: state.dropTarget)
            .frame(width: size.width, height: 80, alignment: .bottom)
            .padding(.top, metrics.topInset + metrics.shelfTop(for: shown))
            .transition(.opacity)
    }

    private var cover: some View {
        let side: CGFloat = expanded ? 56 : smallCover
        return ZStack {
            Color(white: 0.18)
            if let artwork = model.artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: model.track?.artworkURL == Netflix.iconKey ? "tv" : "music.note")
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
                if !track.artist.isEmpty {
                    Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 56)
            .padding(.leading, 56 + 12)
            .padding(.trailing, 16 + 12 + besideBars + (track.isFavorite == nil ? 0 : 32))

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

    /// Lies over the cover and title: click the song to go to the app that plays it.
    private var openButton: some View {
        Button(action: model.openPlayer) { Color.clear }
            .buttonStyle(OpenStyle())
            .frame(width: size.width - 40, height: 64)
            .padding(.top, metrics.topInset + 2)
            .help("Open \(model.playerName)")
            .accessibilityLabel("Open \(model.playerName)")
    }

    /// Room the tray takes next to the bars.
    private var besideBars: CGFloat { shown.files && !metrics.hasNotch ? 48 : 0 }

    /// Beside the title, as in Apple Music.
    private func favoriteButton(_ isOn: Bool) -> some View {
        toggle(isOn ? "star.fill" : "star", "Favorite", isOn: isOn) { model.send(.favorite) }
            .frame(height: 56)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, 26 + 16 + besideBars)
            .padding(.top, metrics.topInset + 6)
    }

    /// Where the sound plays, in the corner where the iPhone shows it. Click to pick another place.
    @ViewBuilder private var outputButton: some View {
        if let device = output.device {
            Button { OutputMenu.show(for: output, under: outputAnchor) } label: {
                Image(systemName: device.icon).font(.system(size: 15, weight: .medium))
            }
            .background(MenuAnchor(view: outputAnchor))
            .buttonStyle(ControlStyle(color: .white.opacity(0.65)))
            .help(device.name)
            .accessibilityLabel("Sound output, \(device.name)")
        } else {
            Color.clear.frame(width: 44, height: 36)
        }
    }

    private func controls(_ track: Track) -> some View {
        HStack(spacing: 20) {
            toggle("shuffle", "Shuffle", isOn: track.isShuffling) { model.send(.shuffle) }
            button("backward.fill", "Previous", size: 16) { model.send(.previous) }
            button(track.isPlaying ? "pause.fill" : "play.fill", track.isPlaying ? "Pause" : "Play", size: 22) {
                model.send(.playPause)
            }
            button("forward.fill", "Next", size: 16) { model.send(.next) }
            outputButton
        }
    }

    /// Leaves its place empty when the player does not have it, so the other buttons stay centred.
    @ViewBuilder private func toggle(_ symbol: String, _ label: String, isOn: Bool?, action: @escaping () -> Void) -> some View {
        if let isOn {
            Button(action: action) {
                Image(systemName: symbol).font(.system(size: 14, weight: .medium))
            }
            .buttonStyle(ControlStyle(color: isOn ? model.tint : .white.opacity(0.5), dot: isOn))
            .accessibilityLabel(label)
            .accessibilityAddTraits(isOn ? .isSelected : [])
        } else {
            Color.clear.frame(width: 44, height: 36)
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
    var color = Color.white
    /// Marks a switch that is on, for covers whose tint is close to white.
    var dot = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(color)
            .frame(width: 44, height: 36)
            .overlay(alignment: .bottom) {
                Circle().fill(color).frame(width: 3, height: 3).padding(.bottom, 4).opacity(dot ? 1 : 0)
            }
            .background(.white.opacity(hovering ? 0.12 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
    }
}

private struct OpenStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white.opacity(configuration.isPressed ? 0.16 : hovering ? 0.09 : 0),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.12), value: hovering)
            .onHover { hovering = $0 }
    }
}

private struct TrayStyle: ButtonStyle {
    var isOn: Bool
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(isOn || hovering ? 1 : 0.65))
            .fixedSize()
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(.white.opacity(configuration.isPressed ? 0.24 : isOn || hovering ? 0.14 : 0),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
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
    /// Films need room for the hours.
    private var labelWidth: CGFloat { track.duration >= 3600 ? 52 : 40 }

    var body: some View {
        // Ticks only while this view exists, i.e. while the player is open, and exactly when the
        // song reaches a new second.
        let lastSecond = track.sampledAt.addingTimeInterval(-track.position.truncatingRemainder(dividingBy: 1))
        TimelineView(.periodic(from: lastSecond, by: track.isPlaying ? 1 : 3600)) { context in
            // Nudged past the tick, so rounding down cannot land on the second before.
            let live = track.elapsed(at: max(context.date.addingTimeInterval(0.02), track.sampledAt))
            let elapsed = scrub.map { $0 * track.duration } ?? live
            HStack(spacing: 8) {
                Text(Self.format(elapsed)).frame(width: labelWidth, alignment: .leading)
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
                Text(track.duration > 0 ? "-" + Self.format(max(track.duration - elapsed, 0)) : "").frame(width: labelWidth, alignment: .trailing)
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
