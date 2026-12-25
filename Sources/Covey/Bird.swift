import SwiftUI

/// The bird from the icon, which drops out of the notch to say there is a new version,
/// to say hi on special days, or because you whistled.
@MainActor
final class Bird {
    enum Visit: Equatable {
        case update(String), hello(String)
    }

    private let updates: Updates
    private let greetings = Greetings()
    private let isBusy: () -> Bool
    private let spot: () -> CGPoint?
    private var panel: NSPanel?
    private var state: BirdState?
    private var waiting: Timer?
    private var watching: Timer?
    private var script: Task<Void, Never>?
    private var visit: Visit?
    private var tricks = 0
    private var isBusyWithTrick = false
    private var isWatched = false
    private var isLeaving = false

    /// `spot` is where it can come out right now, or nil.
    init(updates: Updates, isBusy: @escaping () -> Bool, spot: @escaping () -> CGPoint?) {
        self.updates = updates
        self.isBusy = isBusy
        self.spot = spot
    }

    /// What it has to say of its own accord. A new version goes first, and is enough for one day.
    private var news: Visit? {
        if !updates.isAnnounced, let version = updates.available { return .update(version) }
        if let holiday = Holiday.today, !greetings.isDone(holiday), !updates.wasAnnouncedToday { return .hello(holiday.greeting()) }
        return nil
    }

    /// Comes out at the next good moment, and tries again every minute until there is one.
    func newsArrived() {
        waiting?.invalidate()
        waiting = nil
        guard news != nil else { return }
        let timer = Timer(fire: Date() + 5, interval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.comeOutIfPossible() }
        }
        timer.tolerance = 2
        RunLoop.main.add(timer, forMode: .common)
        waiting = timer
    }

    private func comeOutIfPossible() {
        guard let news else {
            waiting?.invalidate()
            waiting = nil
            return
        }
        // Only when someone is there to see it, and it is not in the way.
        guard panel == nil, !isBusy(), updates.isPretend || Self.someoneIsThere, let point = spot(), !Self.isFullScreen(at: point)
        else { return }
        comeOut(at: point, for: news)
    }

    /// Someone whistled. It comes at once, or shows its next trick if it is already here.
    func call() {
        guard panel == nil else { return nextTrick() }
        guard let point = spot(), !Self.isFullScreen(at: point) else { return }
        comeOut(at: point, for: updates.available.map { .update($0) } ?? .hello(Holiday.today?.greeting() ?? "Hello!"), whistled: true)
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

    private func comeOut(at point: CGPoint, for visit: Visit, whistled: Bool = false) {
        guard let frames = BirdFrames.load(for: .today) else { return }
        waiting?.invalidate()
        waiting = nil
        switch visit {
        case .update: if !updates.isAnnounced { updates.markAnnounced() }
        case .hello: if let holiday = Holiday.today { greetings.markDone(holiday) }
        }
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
        let view = HoverHostingView(rootView: BirdView(state: state, frames: frames, visit: visit) { [weak self] in self?.clicked() })
        view.sizingOptions = []
        view.safeAreaRegions = []
        panel.contentView = view
        panel.orderFrontRegardless()
        self.panel = panel
        self.state = state
        self.visit = visit
        isWatched = false
        isLeaving = false
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: visit.announcement, .priority: NSAccessibilityPriorityLevel.medium.rawValue])

        play { [weak self] bird in
            try await Self.pause(0.05)   // one frame inside the notch first
            if whistled { try await bird.peek() }
            withAnimation(bird.reduceMotion ? .easeOut(duration: 0.3) : .spring(duration: 0.6, bounce: whistled ? 0.47 : 0.38)) { bird.isOut = true }
            bird.shake(24)
            try await Self.pause(0.55)
            bird.turn(to: BirdFrames.look, in: 0.28)
            if whistled {
                try await Self.pause(0.4)
                try await self?.showTrick(bird)
                return try await Self.saySomething(bird, for: 5)
            }
            try await Self.pause(0.9)
            try await bird.wink()
            guard case .hello = visit else {
                try await Self.pause(1.5)
                try await bird.wink()
                try await Self.pause(1.2)
                return
            }
            try await Self.saySomething(bird, for: 3)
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
        guard let panel, let state, state.isOut, !isLeaving else { return }
        let point = NSEvent.mouseLocation
        let inside = BirdView.isOn(CGPoint(x: point.x - panel.frame.minX, y: panel.frame.maxY - point.y), pointing: state.isPointing)
        panel.ignoresMouseEvents = !inside
        guard inside != isWatched, !isBusyWithTrick else { return }
        isWatched = inside
        if inside {
            if case .update = visit { updates.markNoticed() }
            play { bird in
                try await Self.showLabel(bird)
                while true {
                    try await Self.pause(2.4)
                    try await bird.wink()
                }
            }
        } else {
            play { bird in
                try await Self.pause(0.7)
                try await Self.hideLabel(bird)
                try await Self.pause(1)
            }
        }
    }

    private func nextTrick() {
        guard state?.isOut == true, !isLeaving, !isBusyWithTrick else { return }
        play { [weak self] bird in
            if bird.isPointing {
                try await Self.hideLabel(bird)
                try await Self.pause(0.4)
            }
            try await self?.showTrick(bird)
            self?.isWatched = false   // so it notices again if you are still pointing at it
            try await Self.saySomething(bird, for: 5)
        }
    }

    /// A different one every time. Nothing but leaving interrupts it.
    private func showTrick(_ bird: BirdState) async throws {
        guard !bird.reduceMotion else { return try await bird.wink() }
        isBusyWithTrick = true
        defer {
            isBusyWithTrick = false
            tricks += 1
        }
        if Holiday.today?.isQuiet() == true { return try await bird.lookAround() }
        switch tricks % 3 {
        case 0: try await bird.groove()
        case 1: try await bird.lookAround()
        default: try await bird.swingAbout()
        }
    }

    /// Shows its words without being pointed at.
    private static func saySomething(_ bird: BirdState, for seconds: Double) async throws {
        try await pause(0.3)
        try await showLabel(bird)
        try await pause(seconds)
        try await bird.wink()
        try await hideLabel(bird)
        try await pause(0.6)
    }

    private static func showLabel(_ bird: BirdState) async throws {
        bird.settle()
        guard !bird.isPointing else { return }
        bird.turn(to: BirdFrames.point, in: 0.42)
        bird.shake(-14)
        try await pause(0.26)
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { bird.isPointing = true }
    }

    private static func hideLabel(_ bird: BirdState) async throws {
        withAnimation(.easeOut(duration: 0.18)) { bird.isPointing = false }
        bird.turn(to: BirdFrames.look, in: 0.42)
    }

    private func clicked() {
        guard !isLeaving else { return }
        guard case .update = visit else { return nextTrick() }
        updates.openPage()
        leave()
    }

    private func leave() {
        guard let state, !isLeaving else { return }
        isLeaving = true
        script?.cancel()
        watching?.invalidate()
        watching = nil
        panel?.ignoresMouseEvents = true
        withAnimation(.easeOut(duration: 0.15)) { state.isPointing = false }
        withAnimation(.easeIn(duration: 0.32)) {
            state.isOut = false
            state.dip = 0
            state.lean = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.panel?.close()
            self?.panel = nil   // and its pictures with it
            self?.state = nil
            self?.visit = nil
            self?.newsArrived()   // in case something came up meanwhile
        }
    }
}

extension Bird.Visit {
    var announcement: String {
        switch self {
        case .update(let version): "Covey \(version) is available"
        case .hello(let words): words
        }
    }
}

/// Remembers which holidays it said hi for: once when one begins, and once on the day itself.
@MainActor
final class Greetings {
    private static let key = "greeted"
    private let defaults: UserDefaults
    private var pretendDone = false

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func isDone(_ holiday: Holiday, on date: Date = Date()) -> Bool {
        if Holiday.pretend != nil { return pretendDone }
        let key = holiday.rawValue + (holiday.isTheDay(date) ? "Day" : "")
        return defaults.dictionary(forKey: Self.key)?[key] as? Int == holiday.season(on: date)
    }

    func markDone(_ holiday: Holiday, on date: Date = Date()) {
        if Holiday.pretend != nil { return pretendDone = true }
        var all = defaults.dictionary(forKey: Self.key) ?? [:]
        all[holiday.rawValue] = holiday.season(on: date)
        if holiday.isTheDay(date) { all[holiday.rawValue + "Day"] = holiday.season(on: date) }
        defaults.set(all, forKey: Self.key)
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
    /// How far it hangs below its usual place.
    @Published var dip = 0.0
    /// Degrees the whole bird leans, hanging from the notch.
    @Published var lean = 0.0
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    func turn(to frame: Double, in seconds: Double) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: seconds)) { turn = frame }
    }

    func shake(_ degrees: Double) {
        guard !reduceMotion else { return }
        swing = degrees
        withAnimation(.interpolatingSpring(mass: 1, stiffness: 110, damping: 5)) { swing = 0 }
    }

    func hop() {
        guard !reduceMotion else { return }
        shake(26)
        dip = 14   // less than the neck it has to spare
        withAnimation(.interpolatingSpring(mass: 1, stiffness: 260, damping: 9)) { dip = 0 }
    }

    /// Only its eyes, left and right, and back in.
    func peek() async throws {
        guard !reduceMotion else { return }
        withAnimation(.spring(duration: 0.35, bounce: 0.25)) { dip = 92 }
        try await Task.sleep(for: .seconds(0.45))
        turn(to: 24, in: 0.3)
        try await Task.sleep(for: .seconds(0.5))
        turn(to: 4, in: 0.3)
        try await Task.sleep(for: .seconds(0.4))
        try await wink()
        withAnimation(.easeIn(duration: 0.16)) { dip = 0 }
        turn(to: 0, in: 0.16)
        try await Task.sleep(for: .seconds(0.3))
    }

    /// Nodding along, at 120 beats a minute.
    func groove() async throws {
        for beat in 0..<6 {
            let side = beat.isMultiple(of: 2) ? 1.0 : -1.0
            withAnimation(.easeOut(duration: 0.13)) {
                dip = 11
                lean = 5.5 * side
            }
            turn(to: beat < 3 ? 6 : 20, in: 0.25)
            shake(9 * side)
            if beat == 2 || beat == 5 { Task { try? await wink() } }
            try await Task.sleep(for: .seconds(0.13))
            withAnimation(.easeInOut(duration: 0.3)) { dip = 0 }
            try await Task.sleep(for: .seconds(0.37))
        }
        settle()
        turn(to: BirdFrames.look, in: 0.3)
        try await Task.sleep(for: .seconds(0.3))
    }

    /// Who called?
    func lookAround() async throws {
        for (frame, leaning, time) in [(26.0, -6.0, 0.75), (0, 6, 0.75), (20, -4, 0.45), (6, 3, 0.45)] {
            turn(to: frame, in: 0.36)
            withAnimation(.easeInOut(duration: 0.36)) { lean = leaning }
            shake(leaning * 2)
            try await Task.sleep(for: .seconds(time))
        }
        settle()
        turn(to: BirdFrames.look, in: 0.25)
        try await Task.sleep(for: .seconds(0.3))
        try await wink()
    }

    /// Back and forth like a pendulum, less every time.
    func swingAbout() async throws {
        for (i, angle) in [10.0, -10, 9, -7, 4, -2].enumerated() {
            withAnimation(.easeInOut(duration: 0.38)) { lean = angle }
            turn(to: i.isMultiple(of: 2) ? 4 : 17, in: 0.38)
            shake(-angle)
            try await Task.sleep(for: .seconds(0.38))
        }
        settle()
        turn(to: BirdFrames.look, in: 0.3)
        try await Task.sleep(for: .seconds(0.35))
        hop()
        try await wink()
        try await Task.sleep(for: .seconds(0.4))
    }

    func settle() {
        guard lean != 0 || dip != 0 else { return }
        withAnimation(.spring(duration: 0.3)) {
            lean = 0
            dip = 0
        }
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
