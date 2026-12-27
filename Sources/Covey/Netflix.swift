import AppKit

/// Netflix shares neither the film's title nor a picture, so the browser hands over the tab's name and
/// its own logo. Covey shows Netflix's icon instead.
enum Netflix {
    /// Not a real address, just a key for the picture.
    static let iconKey = URL(string: "covey-netflix:icon")

    static func isPlaying(title: String, artist: String) -> Bool { title == "Netflix" && artist.isEmpty }

    /// The icon of Netflix's app. Downloaded the first time and kept, so Covey does not have to carry the logo.
    static func icon(savedAt file: URL = .cachesDirectory.appending(path: "Covey/Netflix.jpg")) async -> Data? {
        if let saved = try? Data(contentsOf: file) { return saved }

        struct Answer: Decodable {
            struct App: Decodable { let artworkUrl512: URL }
            let results: [App]
        }
        let session = URLSession(configuration: .ephemeral)   // no cookies, nothing kept
        defer { session.finishTasksAndInvalidate() }
        guard let (answer, _) = try? await session.data(from: URL(string: "https://itunes.apple.com/lookup?id=363590051")!),
              let address = (try? JSONDecoder().decode(Answer.self, from: answer))?.results.first?.artworkUrl512,
              address.scheme == "https",
              let (icon, response) = try? await session.data(from: address),
              (response as? HTTPURLResponse)?.statusCode == 200, NSImage(data: icon) != nil
        else { return nil }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? icon.write(to: file, options: .atomic)
        return icon
    }
}
