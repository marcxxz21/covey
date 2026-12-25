import AppKit
import Combine
import SwiftUI

/// Never takes focus, and may sit on top of the menu bar.
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class HoverHostingView<Content: View>: NSHostingView<Content> {
    var onHoverChange: (() -> Void)?
    var onSwipe: ((PlayerCommand) -> Void)?
    private var swipe: CGFloat = 0
    private var swipeUsed = false

    /// Two-finger swipe skips tracks: fingers left for next, right for previous. Idea and threshold from Cove.
    override func scrollWheel(with event: NSEvent) {
        guard event.hasPreciseScrollingDeltas, event.momentumPhase.isEmpty else { return }
        if event.phase.contains(.began) {
            swipe = 0
            swipeUsed = false
        }
        guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
        // Follow the fingers whatever the "natural scrolling" setting is.
        swipe += event.isDirectionInvertedFromDevice ? event.scrollingDeltaX : -event.scrollingDeltaX
        if !swipeUsed, abs(swipe) > 45 {
            swipeUsed = true
            onSwipe?(swipe < 0 ? .next : .previous)
        }
    }

    // The panel is never key, so without this the first click on a button would be swallowed.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas where area.owner === self && area.userInfo?["hover"] != nil {
            removeTrackingArea(area)
        }
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: ["hover": true]))
    }

    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); onHoverChange?() }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); onHoverChange?() }
}

/// Holds the SwiftUI view at a fixed size, always centred on the notch. If the view were resized with
/// the window, SwiftUI would animate that too, and the island would slide in from the side.
/// Also where files are dropped.
final class CanvasView: NSView {
    /// Which side the file is over, or nil once it is gone.
    var onDragOver: ((DropTarget?) -> Void)?
    var onDrop: ((NSPasteboard, DropTarget) -> Bool)?
    private var canvas: NSView?
    var canvasSize = CGSize.zero { didSet { placeCanvas() } }
    /// Where the middle of the notch is in this window. Not always its middle: a bubble is on one side.
    var center: CGFloat = 0 { didSet { placeCanvas() } }

    func hold(_ view: NSView) {
        autoresizesSubviews = false
        clipsToBounds = true
        canvas = view
        addSubview(view)
        placeCanvas()
        registerForDraggedTypes(FileShelf.types)
    }

    // A file from the notch itself has a source in this app, and is not taken back.
    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSource == nil, sender.draggingSourceOperationMask.contains(.copy) else { return [] }
        onDragOver?(target(of: sender))
        return .copy
    }
    override func draggingExited(_ sender: (any NSDraggingInfo)?) { onDragOver?(nil) }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        onDrop?(sender.draggingPasteboard, target(of: sender)) ?? false
    }

    /// Each place takes its whole half, so there is no gap to miss.
    private func target(of sender: any NSDraggingInfo) -> DropTarget {
        convert(sender.draggingLocation, from: nil).x < center ? .hold : .airDrop
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        placeCanvas()
    }

    private func placeCanvas() {
        canvas?.frame = NSRect(x: center - canvasSize.width / 2, y: bounds.height - canvasSize.height,
                              width: canvasSize.width, height: canvasSize.height)
    }
}

/// What one screen's island is drawing.
@MainActor
final class IslandState: ObservableObject {
    @Published var presentation = Presentation()
    @Published var metrics = NotchMetrics()
    @Published var isGlass = false
    @Published var dropTarget: DropTarget?
}

/// Keeps one island on every screen that should have one.
@MainActor
final class IslandManager {
    private let hub: Hub
    private(set) var islands: [CGDirectDisplayID: IslandController] = [:]
    private var dragMonitor: Any?
    /// The drag pasteboard keeps its last contents, so only a change since the button went down is a new drag.
    private var dragCount = NSPasteboard(name: .drag).changeCount

    init(hub: Hub) {
        self.hub = hub
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // Opens the notch as a file comes near. A pill with nothing to show has no window to drag onto.
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.follow(type) }
        }
        update()
    }

    /// Where the bird can come out: on the screen you are looking at, if nothing is open there.
    var birdSpot: CGPoint? {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
        return (screen?.displayID.flatMap { islands[$0] } ?? islands.values.first)?.birdSpot
    }

    private func follow(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            dragCount = NSPasteboard(name: .drag).changeCount
        case .leftMouseDragged:
            let point = NSEvent.mouseLocation
            for island in islands.values {
                island.dragMoved(to: point) {
                    let pasteboard = NSPasteboard(name: .drag)
                    return pasteboard.changeCount != self.dragCount && pasteboard.availableType(from: FileShelf.types) != nil
                }
            }
        default:
            islands.values.forEach { $0.dragEnded() }
        }
    }

    func update() {
        var current: Set<CGDirectDisplayID> = []
        for screen in NSScreen.screens {
            guard let id = screen.displayID, ScreenChoice.includes(screen) else { continue }
            current.insert(id)
            let island = islands[id] ?? IslandController(hub: hub)
            islands[id] = island
            island.place(on: screen)
        }
        for (id, island) in islands where !current.contains(id) {
            island.close()
            islands[id] = nil
        }
    }
}

/// Owns the window on one screen. The window is kept exactly as big as what is drawn, so clicks next
/// to the island reach whatever is underneath; it only grows for the duration of an animation.
@MainActor
final class IslandController {
    private static let animationTime: TimeInterval = 0.38
    private static let alertCloseTime: TimeInterval = 0.5   // nobody is waiting for it, so it can take its time
    private static let openDelay: TimeInterval = 0.08   // ignore the pointer just passing by
    private static let closeDelay: TimeInterval = 0.2

    private let hub: Hub
    private let panel: NotchPanel
    private let content = CanvasView()
    private let state = IslandState()
    private var topCenter = CGPoint.zero
    private var pointerInside = false
    private var dropping = false
    private var filesOpen = false
    private var changes: AnyCancellable?
    private var menuObservers: [NSObjectProtocol] = []
    private var settle: DispatchWorkItem?
    private var hover: DispatchWorkItem?
    private var expandedTimer: Timer?
    private var ticks = 0
    private var menuOpen = false

    init(hub: Hub) {
        self.hub = hub
        panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.title = "Covey"
        panel.appearance = NSAppearance(named: .darkAqua)   // or glass turns pale over a white window

        let view = HoverHostingView(rootView: NotchView(
            state: state, model: hub.playback, timer: hub.timer, shelf: hub.shelf, output: hub.output, onClick: { [weak self] in self?.clicked() },
            onTray: { [weak self] in self?.setFilesOpen(self?.filesOpen == false) }))
        view.sizingOptions = []
        view.safeAreaRegions = []   // otherwise content is pushed out from under the notch
        view.onHoverChange = { [weak self] in self?.checkPointer() }
        view.onSwipe = { [weak hub] in hub?.playback.send($0) }
        content.hold(view)
        content.onDragOver = { [weak self] in
            self?.setDropping($0 != nil)
            self?.setDropTarget($0)
        }
        content.onDrop = { [weak self] in self?.drop($0, on: $1) ?? false }
        panel.contentView = content

        changes = hub.changed.sink { [weak self] in self?.update() }
        // The right-click menu reaches outside the player; moving onto it must not close the player.
        menuObservers = [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)].map { name, open in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.menuOpen = open
                    self?.checkPointer()
                }
            }
        }
    }

    func close() {
        changes = nil
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        settle?.cancel()
        hover?.cancel()
        expandedTimer?.invalidate()
        panel.close()
    }

    /// Sizes come from what macOS reports, never from a list of models.
    func place(on screen: NSScreen) {
        state.isGlass = Look.isGlass
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, screen.safeAreaInsets.top > 0 {
            state.metrics = NotchMetrics(notch: CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top))
            topCenter = CGPoint(x: (left.maxX + right.minX) / 2, y: screen.frame.maxY)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        } else {
            // A pill that fits inside the menu bar, if this screen has one. Kept out of full-screen
            // apps, where it would sit on top of a film; a real notch is black there anyway.
            let menuBar = max(screen.frame.maxY - screen.visibleFrame.maxY, 30)
            state.metrics = NotchMetrics(notch: CGSize(width: 40, height: min(menuBar - 4, 30)), hasNotch: false)
            topCenter = CGPoint(x: screen.frame.midX.rounded(.down), y: screen.frame.maxY - 2)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenNone, .ignoresCycle]
        }
        // Room for every size, and an even amount wider than the notch so it stays on whole points.
        content.canvasSize = CGSize(width: state.metrics.notch.width + 380, height: 340)
        settle?.cancel()
        state.presentation = hub.presentation(pointerInside: pointerInside, filesOpen: filesOpen, dropping: dropping)
        rest()
    }

    /// The middle of the notch's lower edge, or of the screen's upper edge without one. Nil while the player is open.
    var birdSpot: CGPoint? {
        guard state.presentation.mode != .expanded else { return nil }
        return CGPoint(x: topCenter.x, y: state.metrics.hasNotch ? topCenter.y - state.metrics.notch.height : topCenter.y + 2)
    }

    private func frame(for presentation: Presentation) -> NSRect {
        let size = state.metrics.size(for: presentation)
        let bubble = presentation.bubble > 0 ? state.metrics.bubbleGap + presentation.bubble : 0
        return NSRect(x: topCenter.x - size.width / 2, y: topCenter.y - size.height, width: size.width + bubble, height: size.height)
    }

    private func setPanel(to frame: NSRect) {
        panel.setFrame(frame, display: false)
        content.center = topCenter.x - panel.frame.minX
        panel.displayIfNeeded()
    }

    /// Without a notch to hide behind, an idle island is simply gone. While it holds files it stays,
    /// too faint to see, so there is something to hover.
    private func isHidden(_ presentation: Presentation) -> Bool {
        !state.metrics.hasNotch && presentation.mode == .idle && !presentation.files
    }

    private func update() {
        if !hub.shelf.isActive { filesOpen = false }
        let new = hub.presentation(pointerInside: pointerInside, filesOpen: filesOpen, dropping: dropping)
        guard new != state.presentation else { return }
        transition(to: new)
    }

    private func transition(to new: Presentation) {
        settle?.cancel()
        let old = state.presentation
        setPanel(to: panel.frame.union(frame(for: new)))
        if !panel.isVisible { panel.orderFrontRegardless() }
        // While shrinking, the window is bigger than what is drawn: let clicks through until it has caught up.
        panel.ignoresMouseEvents = new.mode != .expanded

        let time = old.alert != nil && new.alert == nil && new.mode != .expanded ? Self.alertCloseTime : Self.animationTime
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? nil : .spring(duration: time, bounce: 0)) {
            state.presentation = new
        }

        let work = DispatchWorkItem { [weak self] in self?.rest() }
        settle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + time + 0.05, execute: work)

        if new.mode != .expanded {
            expandedTimer?.invalidate()
            expandedTimer = nil
        } else if old.mode != .expanded {
            startExpandedTimer()
        }
    }

    /// The animation is over: shrink the window to exactly what is drawn.
    private func rest() {
        setPanel(to: frame(for: state.presentation))
        panel.ignoresMouseEvents = false
        if isHidden(state.presentation) { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        checkPointer()
    }

    /// Runs only while the player is open: catches a missed "pointer left", and picks up seeks.
    private func startExpandedTimer() {
        hub.playback.refresh()
        if !dropping { hub.shelf.refresh() }
        ticks = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if NSEvent.pressedMouseButtons == 0 { self.dragEnded() }
                self.checkPointer()
                self.ticks += 1
                if self.ticks % 6 == 0 { self.hub.playback.refresh() }
            }
        }
        timer.tolerance = 0.1
        expandedTimer = timer
    }

    /// Grown by a point because at the very top of the screen the pointer is on the frame's edge.
    private var pointerIsOver: Bool {
        guard !isHidden(state.presentation) else { return false }
        let point = NSEvent.mouseLocation
        if frame(for: state.presentation).insetBy(dx: -1, dy: -1).contains(point) { return true }
        // The timer's bubble reaches past the open player. Pointing at it must not close what it opened.
        return pointerInside && hub.timer.isActive
            && frame(for: hub.presentation(pointerInside: false)).insetBy(dx: -1, dy: -1).contains(point)
    }

    private func checkPointer() {
        // Keep still while a menu is open, or while a drag on the progress bar strays outside.
        if menuOpen || (state.presentation.mode == .expanded && NSEvent.pressedMouseButtons != 0) { return }
        let inside = pointerIsOver
        guard inside != pointerInside else {
            hover?.cancel()
            hover = nil
            return
        }
        guard hover == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            hover = nil
            if pointerIsOver == inside { setPointerInside(inside) }
        }
        hover = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? Self.openDelay : Self.closeDelay), execute: work)
    }

    // MARK: Dropping files

    /// Opens a little before the file arrives, and stays open until it is clearly away again.
    func dragMoved(to point: CGPoint, hasFiles: () -> Bool) {
        let place = frame(for: hub.presentation(pointerInside: false, dropping: true))
        if dropping {
            if !place.insetBy(dx: -24, dy: -24).contains(point) { setDropping(false) }
        } else if place.insetBy(dx: 40, dy: -1).contains(point), hasFiles() {
            setDropping(true)
        }
    }

    /// Waits a moment, because the button can come up before macOS hands over the file.
    func dragEnded() {
        guard dropping else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            if NSEvent.pressedMouseButtons == 0 { self?.setDropping(false) }
        }
    }

    private func setDropping(_ new: Bool) {
        guard dropping != new else { return }
        dropping = new
        if !new { setDropTarget(nil) }
        update()
    }

    private func setDropTarget(_ new: DropTarget?) {
        if state.dropTarget != new { state.dropTarget = new }   // asked many times a second
    }

    private func drop(_ pasteboard: NSPasteboard, on target: DropTarget) -> Bool {
        // Closes again; the hub shows the new count for a moment.
        dropping = false
        pointerInside = false
        filesOpen = false
        setDropTarget(nil)
        let accepted = target == .hold ? hub.shelf.accept(pasteboard) : AirDrop.send(pasteboard)
        update()
        return accepted
    }

    private func setPointerInside(_ inside: Bool) {
        guard pointerInside != inside else { return }
        pointerInside = inside
        if !inside { filesOpen = false }
        update()
    }

    /// With nothing else to show, hovering only brings up the tray; clicking it opens the files.
    private func clicked() {
        let isTray = state.presentation.mode != .expanded && state.presentation.files
        setPointerInside(true)
        if isTray { setFilesOpen(true) }
    }

    private func setFilesOpen(_ open: Bool) {
        guard filesOpen != open else { return }
        if open { hub.shelf.refresh() }
        filesOpen = open
        update()
    }
}
