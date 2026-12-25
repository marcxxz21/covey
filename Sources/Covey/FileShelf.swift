import AppKit
import QuickLookThumbnailing

/// How long the notch holds a file.
enum HoldTime: String, CaseIterable {
    case hour, day, week, forever
    static let key = "holdFilesFor"

    static var current: HoldTime {
        get { UserDefaults.standard.string(forKey: key).flatMap(HoldTime.init) ?? .day }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    var title: String {
        switch self {
        case .hour: "1 hour"
        case .day: "1 day"
        case .week: "1 week"
        case .forever: "Until I remove them"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .hour: 3600
        case .day: 86400
        case .week: 7 * 86400
        case .forever: nil
        }
    }
}

struct HeldFile: Identifiable, Codable {
    var id = UUID()
    /// Finds the file again after it is renamed or moved.
    var bookmark: Data
    var added = Date()
    /// Covey's own copy, for things that were not a file yet, like a picture from a web page.
    var isCopy: Bool
    /// Kept, so a file in a protected folder does not have to be read again after a restart.
    var thumbnail: Data?
    /// Where it is now, or nil while it cannot be found, e.g. on an unplugged drive.
    var url: URL?

    private enum CodingKeys: CodingKey { case id, bookmark, added, isCopy, thumbnail }

    var name: String { url?.lastPathComponent ?? "" }

    @MainActor var image: NSImage {
        thumbnail.flatMap { NSImage(data: $0) } ?? NSWorkspace.shared.icon(forFile: url?.path ?? "")
    }

    mutating func locate() {
        var isStale = false
        url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                       relativeTo: nil, bookmarkDataIsStale: &isStale)
        if let found = url, found.pathComponents.contains(".Trash") || !FileManager.default.fileExists(atPath: found.path) { url = nil }
        if isStale, let fresh = try? url?.bookmarkData() { bookmark = fresh }
    }
}

/// The files dropped on the notch. Only points at them: the originals are never moved or deleted.
@MainActor
final class FileShelf: ObservableObject {
    @Published private var held: [HeldFile] = []
    /// Files another app is still handing over.
    @Published private(set) var arriving = 0
    var onChange: (() -> Void)?
    var onAccept: (() -> Void)?

    private let folder: URL
    private var expiry: Timer?
    private let queue = OperationQueue()

    var files: [HeldFile] { held.filter { $0.url != nil } }
    var isActive: Bool { arriving > 0 || !files.isEmpty }

    static let types: [NSPasteboard.PasteboardType] =
        [.fileURL, .png, .tiff] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    init(folder: URL = .applicationSupportDirectory.appending(path: "Covey/Held Files", directoryHint: .isDirectory)) {
        self.folder = folder
        if let data = try? Data(contentsOf: listFile), let saved = try? JSONDecoder().decode([HeldFile].self, from: data) {
            held = saved
        }
        refresh()
    }

    // MARK: Taking files in

    func accept(_ pasteboard: NSPasteboard) -> Bool {
        let accepted = takeIn(pasteboard)
        if accepted { onAccept?() }
        return accepted
    }

    private func takeIn(_ pasteboard: NSPasteboard) -> Bool {
        let urls = pasteboard.fileURLs
        if !urls.isEmpty {
            urls.forEach(add)
            return true
        }
        let promises = pasteboard.filePromises
        if !promises.isEmpty {
            promises.forEach(receive)
            return true
        }
        guard NSImage.canInit(with: pasteboard), let folder = makeCopyFolder(),
              let url = pasteboard.writeImage(to: folder) else { return false }
        insert(url, isCopy: true)
        return true
    }

    private func add(_ url: URL) {
        guard url.isTemporary else { return insert(url, isCopy: false) }
        guard let copy = makeCopyFolder()?.appending(path: url.lastPathComponent),
              (try? FileManager.default.copyItem(at: url, to: copy)) != nil else { return }
        insert(copy, isCopy: true)
    }

    /// Photos and browsers hand over a promise, and write the file once told where.
    private func receive(_ promise: NSFilePromiseReceiver) {
        guard let destination = makeCopyFolder() else { return }
        var waiting = max(promise.fileTypes.count, 1)
        arriving += waiting
        onChange?()
        // Some apps never deliver. Stop waiting then; a file that still comes later is kept anyway.
        DispatchQueue.main.asyncAfter(deadline: .now() + 120) {
            self.arriving -= waiting
            waiting = 0
            self.onChange?()
        }
        promise.receivePromisedFiles(atDestination: destination, options: [:], operationQueue: queue) { url, error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if waiting > 0 {
                        waiting -= 1
                        self.arriving -= 1
                    }
                    if error == nil { self.insert(url, isCopy: true) } else { self.onChange?() }
                }
            }
        }
    }

    private func insert(_ url: URL, isCopy: Bool) {
        guard let bookmark = try? url.bookmarkData() else { return }
        held.removeAll { !$0.isCopy && $0.url?.standardizedFileURL == url.standardizedFileURL }   // dropped again: starts over
        let file = HeldFile(bookmark: bookmark, isCopy: isCopy, url: url)
        held.insert(file, at: 0)
        save()

        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 48, height: 48), scale: 2,
                                                   representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, _ in
            guard let image = thumbnail?.cgImage else { return }
            let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let index = self.held.firstIndex(where: { $0.id == file.id }) else { return }
                    self.held[index].thumbnail = png
                    self.save()
                }
            }
        }
    }

    // MARK: Letting go

    func remove(_ id: UUID) { drop { $0.id == id } }
    func removeAll() { drop { _ in true } }

    /// Lets go of what has been here too long, and finds files that were moved.
    func refresh() {
        for index in held.indices { held[index].locate() }
        let limit = HoldTime.current.seconds.map { Date().addingTimeInterval(-$0) } ?? .distantPast
        drop { $0.added <= limit }
    }

    private func drop(where isGone: (HeldFile) -> Bool) {
        let gone = held.filter(isGone)
        for file in gone where file.isCopy {
            // Each copy sits in a folder of its own, or shares it with the rest of its promise.
            guard let url = file.url, url.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/") else { continue }
            try? FileManager.default.removeItem(at: url)
            rmdir(url.deletingLastPathComponent().path)   // only succeeds when empty
        }
        held.removeAll(where: isGone)
        if gone.isEmpty { schedule(); onChange?() } else { save() }
    }

    // MARK: Keeping

    private var listFile: URL { folder.appending(path: "files.json") }

    private func save() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(held).write(to: listFile, options: .atomic)
        schedule()
        onChange?()
    }

    private func makeCopyFolder() -> URL? {
        let new = folder.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        return (try? FileManager.default.createDirectory(at: new, withIntermediateDirectories: true)) == nil ? nil : new
    }

    /// One alarm for the oldest file, instead of checking now and then.
    private func schedule() {
        expiry?.invalidate()
        expiry = nil
        guard let seconds = HoldTime.current.seconds, let oldest = held.map(\.added).min() else { return }
        let timer = Timer(fire: oldest.addingTimeInterval(seconds), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = min(seconds / 100, 60)
        RunLoop.main.add(timer, forMode: .common)
        expiry = timer
    }
}

// MARK: Reading a drop

extension NSPasteboard {
    var fileURLs: [URL] {
        readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    var filePromises: [NSFilePromiseReceiver] {
        readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
    }

    /// Saves a picture that is not a file, like one dragged from a web page.
    func writeImage(to folder: URL) -> URL? {
        let url = folder.appending(path: "Image.png")
        guard let tiff = NSImage(pasteboard: self)?.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
              (try? png.write(to: url)) != nil else { return nil }
        return url
    }
}

extension URL {
    /// Something like a screenshot's floating preview: the app that made it will clean it up.
    var isTemporary: Bool {
        resolvingSymlinksInPath().path.hasPrefix(URL.temporaryDirectory.resolvingSymlinksInPath().path)
            || pathComponents.contains("TemporaryItems")
    }
}
