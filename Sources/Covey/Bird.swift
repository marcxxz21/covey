import SwiftUI

/// The bird from the icon, which drops out of the notch to say there is a new version.
@MainActor
final class Bird {
    private let updates: Updates
    private let isBusy: () -> Bool
    private let spot: () -> CGPoint?
    private var panel: NSPanel?
    private var state: BirdState?
    private var waiting: Timer?
    private var watching: Timer?
    private var script: Task<Void, Never>?
    private var isWatched = false
    private var isLeaving = false

    /// `spot` is where it can come out right now, or nil.
    init(updates: Updates, isBusy: @escaping () -> Bool, spot: @escaping () -> CGPoint?) {
        self.updates = updates
        self.isBusy = isBusy
        self.spot = spot
    }

    /// Comes out at the next good moment, and tries again every minute until there is one.
    func newsArrived() {
        waiting?.invalidate()
        waiting = nil
        guard !updates.isAnnounced else { return }
        let timer = Timer(fire: Date() + 5, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.comeOutIfPossible() }
        }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        waiting = timer
    }

    private func comeOutIfPossible() {
        guard !updates.isAnnounced, let version = updates.available else {
            waiting?.invalidate()
            waiting = nil
            return
        }
        // Only when someone is there to see it, and it is not in the way.
        guard panel == nil, !isBusy(), updates.isPretend || Self.someoneIsThere, let point = spot(), !Self.isFullScreen(at: point),
              let frames = BirdFrames.load(for: .today) else { return }
        waiting?.invalidate()
        waiting = nil
        updates.markAnnounced()
        comeOut(at: point, frames: frames, version: version)
    }

    private static var someoneIsThere: Bool {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 60
    }

    /// A film or a presentation: some app's window covers the whole screen.
    private static func isFullScreen(at point: CGPoint) -> Bool {
        guard let main = NSScreen.screens.first,
              let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: 0, dy: -1).contains(point) }),
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return false }
        return windows.contains { window in
            guard window[kCGWindowLayer as String] as? Int == 0, let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return false }
            // The window list counts down from the top. With a notch, full screen starts right below the camera,
            // which is still higher than a window under the menu bar.
            let top = main.frame.maxY - screen.frame.maxY
            return rect.width >= screen.frame.width && rect.minX == screen.frame.minX
                && rect.maxY >= top + screen.frame.height && rect.minY <= top + screen.safeAreaInsets.top
        }
    }

    // MARK: Coming and going

    private func comeOut(at point: CGPoint, frames: BirdFrames, version: String) {
        let state = BirdState(), size = BirdView.size
        let panel = NotchPanel(contentRect: NSRect(x: (point.x + BirdView.fromCenter - BirdView.axis).rounded(), y: point.y - size.height,
                                                   width: size.width, height: size.height),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // Under the island, so it comes out from behind it.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenNone, .ignoresCycle]
        panel.title = "Covey"
        let view = HoverHostingView(rootView: BirdView(state: state, frames: frames, version: version) { [weak self] in self?.clicked() })
        view.sizingOptions = []
        view.safeAreaRegions = []
        panel.contentView = view
        panel.orderFrontRegardless()
        self.panel = panel
        self.state = state
        isWatched = false
        isLeaving = false
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: "Covey \(version) is available", .priority: NSAccessibilityPriorityLevel.medium.rawValue])

        play { bird in
            try await Self.pause(0.05)   // one frame inside the notch first
            withAnimation(bird.reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.6, bounce: 0.38)) { bird.isOut = true }
            bird.shake(24)
            try await Self.pause(0.55)
            bird.turn(to: BirdFrames.look, in: 0.28)
            try await Self.pause(0.9)
            try await bird.wink()
            try await Self.pause(1.5)
            try await bird.wink()
            try await Self.pause(1.2)
        }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.watchPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        watching = timer
    }

    /// Runs a little scene, then leaves, unless another scene takes over.
    private func play(_ scene: @escaping @MainActor (BirdState) async throws -> Void) {
        guard let state else { return }
        script?.cancel()
        script = Task { [weak self] in
            do {
                try await scene(state)
                try Task.checkCancellation()
                self?.leave()
            } catch {}
        }
    }

    private static func pause(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds)) }

    /// Clicks go through the empty parts of the window, so it is asked where the pointer is instead.
    private func watchPointer() {
        guard let panel, let state, !isLeaving else { return }
        let point = NSEvent.mouseLocation
        let inside = BirdView.isOn(CGPoint(x: point.x - panel.frame.minX, y: panel.frame.maxY - point.y), pointing: state.isPointing)
        panel.ignoresMouseEvents = !inside
        guard inside != isWatched else { return }
        isWatched = inside
        if inside {
            updates.markNoticed()
            play { bird in
                bird.turn(to: BirdFrames.point, in: 0.42)
                bird.shake(-14)
                try await Self.pause(0.26)
                withAnimation(.spring(duration: 0.35, bounce: 0.25)) { bird.isPointing = true }
                while true {
                    try await Self.pause(2.4)
                    try await bird.wink()
                }
            }
        } else {
            play { bird in
                try await Self.pause(0.7)
                withAnimation(.easeOut(duration: 0.18)) { bird.isPointing = false }
                bird.turn(to: BirdFrames.look, in: 0.42)
                try await Self.pause(1)
            }
        }
    }

    private func clicked() {
        guard !isLeaving else { return }
        updates.openPage()
        script?.cancel()
        leave()
    }

    private func leave() {
        guard let state, !isLeaving else { return }
        isLeaving = true
        watching?.invalidate()
        watching = nil
        panel?.ignoresMouseEvents = true
        withAnimation(.easeOut(duration: 0.15)) { state.isPointing = false }
        withAnimation(.easeIn(duration: 0.32)) { state.isOut = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.panel?.close()
            self?.panel = nil   // and its pictures with it
            self?.state = nil
        }
    }
}

/// How the bird is posed.
@MainActor
final class BirdState: ObservableObject {
    @Published var isOut = false
    @Published var isPointing = false
    /// Which way it faces, as a frame number.
    @Published var turn = 0.0
    /// 0 open, 1 half closed, 2 closed.
    @Published var lid = 0
    /// Degrees the feather swings.
    @Published var swing = 0.0
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    func turn(to frame: Double, in seconds: Double) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: seconds)) { turn = frame }
    }

    func shake(_ degrees: Double) {
        guard !reduceMotion else { return }
        swing = degrees
        withAnimation(.interpolatingSpring(mass: 1, stiffness: 110, damping: 5)) { swing = 0 }
    }

    func wink() async throws {
        for (lid, time) in [(1, 0.035), (2, 0.07), (1, 0.035)] {
            self.lid = lid
            try? await Task.sleep(for: .seconds(time))
        }
        lid = 0
        try Task.checkCancellation()
    }
}
