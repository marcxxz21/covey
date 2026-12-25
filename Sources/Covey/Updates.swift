import AppKit

/// Asks GitHub about once a day whether there is a newer Covey. It only tells; downloading is up to you.
@MainActor
final class Updates {
    static let page = URL(string: "https://github.com/marcxxz21/covey/releases/latest")!
    private static let question = URL(string: "https://api.github.com/repos/marcxxz21/covey/releases/latest")!
    private static let latestKey = "latestVersion", checkedKey = "updateCheckedAt", announcedKey = "announcedVersion"
    private static let announcedAtKey = "announcedAt", announcedEnoughKey = "announcedEnough"
    private static let day: TimeInterval = 24 * 60 * 60

    /// The newer version, or nil when this is the newest.
    private(set) var available: String? { didSet { if available != oldValue || !isAnnounced { onChange?() } } }
    var onChange: (() -> Void)?

    private let current: String
    private let defaults: UserDefaults
    /// For trying it out: `open Covey.app --args --pretend-update`.
    let isPretend: Bool
    private var scheduler: NSBackgroundActivityScheduler?
    private var pretendAnnounced = false

    init(current: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0",
         defaults: UserDefaults = .standard, isPretend: Bool = CommandLine.arguments.contains("--pretend-update")) {
        self.current = current
        self.defaults = defaults
        self.isPretend = isPretend
    }

    /// Starts or stops, whichever the setting says.
    func apply() {
        refresh()
        guard Setting.updateCheck.isOn, !isPretend else {
            scheduler?.invalidate()
            scheduler = nil
            return
        }
        guard scheduler == nil else { return }
        // macOS picks the moment, so it costs next to nothing.
        let scheduler = NSBackgroundActivityScheduler(identifier: "covey.updates")
        scheduler.interval = Self.day
        scheduler.repeats = true
        scheduler.schedule { [weak self] done in
            Task { @MainActor in
                await self?.check()
                done(.finished)
            }
        }
        self.scheduler = scheduler
        // It counts from when Covey opened, which on a Mac that restarts every day would be never.
        if Date().timeIntervalSince(defaults.object(forKey: Self.checkedKey) as? Date ?? .distantPast) > Self.day {
            Task {
                try? await Task.sleep(for: .seconds(10))
                await check()
            }
        }
    }

    func check() async {
        guard Setting.updateCheck.isOn, !isPretend else { return }
        struct Release: Decodable { let tag_name: String }
        let session = URLSession(configuration: .ephemeral)   // no cookies, nothing kept
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: Self.question),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let version = (try? JSONDecoder().decode(Release.self, from: data)).flatMap({ Self.version(from: $0.tag_name) })
        else { return }
        defaults.set(version, forKey: Self.latestKey)
        defaults.set(Date(), forKey: Self.checkedKey)
        refresh()
    }

    private func refresh() {
        if isPretend {
            available = "9.9.9"
        } else if Setting.updateCheck.isOn, let latest = defaults.string(forKey: Self.latestKey), Self.isNewer(latest, than: current) {
            available = latest
        } else {
            available = nil
        }
    }

    /// The bird comes out for every version, and once more a week later in case nobody noticed.
    var isAnnounced: Bool {
        guard let available else { return true }
        if isPretend { return pretendAnnounced }
        guard defaults.string(forKey: Self.announcedKey) == available else { return false }
        let last = defaults.object(forKey: Self.announcedAtKey) as? Date ?? .distantPast
        return defaults.bool(forKey: Self.announcedEnoughKey) || Date().timeIntervalSince(last) < 7 * Self.day
    }

    var wasAnnouncedToday: Bool {
        if isPretend { return pretendAnnounced }
        return (defaults.object(forKey: Self.announcedAtKey) as? Date).map(Calendar.current.isDateInToday) ?? false
    }

    func markAnnounced() {
        if isPretend { return pretendAnnounced = true }
        defaults.set(defaults.string(forKey: Self.announcedKey) == available, forKey: Self.announcedEnoughKey)
        defaults.set(available, forKey: Self.announcedKey)
        defaults.set(Date(), forKey: Self.announcedAtKey)
    }

    /// They pointed at the bird, so they know.
    func markNoticed() {
        if !isPretend { defaults.set(true, forKey: Self.announcedEnoughKey) }
    }

    func openPage() { NSWorkspace.shared.open(Self.page) }

    /// "v0.1.15" is 0.1.15. Anything that isn't numbers and dots is ignored.
    static func version(from tag: String) -> String? {
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return version.first?.isNumber == true && version.allSatisfy { $0 == "." || ("0"..."9").contains($0) } ? version : nil
    }

    static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
}
