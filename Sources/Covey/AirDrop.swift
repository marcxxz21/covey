import AppKit

/// Hands dropped files to macOS's own AirDrop window. One object per drop, kept until AirDrop is done.
@MainActor
final class AirDrop: NSObject, NSSharingServiceDelegate {
    private static var active: Set<AirDrop> = []

    /// For copies of things that would otherwise be gone, or were not a file yet. Deleted afterwards.
    private let folder = URL.temporaryDirectory.appending(path: "Covey AirDrop/\(UUID().uuidString)", directoryHint: .isDirectory)
    private let service = NSSharingService(named: .sendViaAirDrop)
    private let queue = OperationQueue()

    static func send(_ pasteboard: NSPasteboard) -> Bool {
        let drop = AirDrop()
        guard drop.takeIn(pasteboard) else { return false }
        active.insert(drop)
        return true
    }

    private func takeIn(_ pasteboard: NSPasteboard) -> Bool {
        guard service != nil else { return false }
        let urls = pasteboard.fileURLs
        if !urls.isEmpty {
            let files = urls.compactMap { $0.isTemporary ? copy($0) : $0 }
            guard !files.isEmpty else { return false }
            // Not now: the app the files came from is still waiting for the drag to end.
            DispatchQueue.main.async { self.share(files) }
            return true
        }
        guard makeFolder() else { return false }
        let promises = pasteboard.filePromises
        if !promises.isEmpty {
            receive(promises)
            return true
        }
        guard let image = pasteboard.writeImage(to: folder) else { return false }
        DispatchQueue.main.async { self.share([image]) }
        return true
    }

    /// Photos and browsers write their files once told where; AirDrop opens when all have arrived.
    private func receive(_ promises: [NSFilePromiseReceiver]) {
        var waiting = promises.reduce(0) { $0 + max($1.fileTypes.count, 1) }
        var files: [URL] = []
        for promise in promises {
            promise.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { url, error in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if error == nil { files.append(url) }
                        waiting -= 1
                        if waiting == 0 { self.share(files) }
                    }
                }
            }
        }
    }

    private func share(_ files: [URL]) {
        guard let service, !files.isEmpty, service.canPerform(withItems: files) else {
            NSSound.beep()
            return finish()
        }
        service.delegate = self
        NSApp.activate(ignoringOtherApps: true)   // or its window opens behind the others
        service.perform(withItems: files)
    }

    func sharingService(_ service: NSSharingService, didShareItems items: [Any]) { finish() }
    /// Also when the user cancels.
    func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: any Error) { finish() }

    private func finish() {
        try? FileManager.default.removeItem(at: folder)
        Self.active.remove(self)
    }

    private func makeFolder() -> Bool {
        (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil
    }

    private func copy(_ url: URL) -> URL? {
        let copy = folder.appending(path: url.lastPathComponent)
        return makeFolder() && (try? FileManager.default.copyItem(at: url, to: copy)) != nil ? copy : nil
    }
}
