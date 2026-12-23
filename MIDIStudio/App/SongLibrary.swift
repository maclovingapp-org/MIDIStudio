import Foundation
import MIDIStudioCore

/// The app's own folder for songs that haven't been saved to a folder yet. Every song is saved by itself, so a new one
/// goes here until the person chooses a place for it.
struct SongLibrary {
    let folder: URL

    static func standard() -> SongLibrary {
        // Tests never touch the person's songs.
        let base = AppConfiguration.isRunningTests
            ? FileManager.default.temporaryDirectory.appending(path: "library-\(UUID().uuidString)", directoryHint: .isDirectory)
            : URL.applicationSupportDirectory.appending(path: AppConfiguration.appName, directoryHint: .isDirectory)
        return SongLibrary(folder: base.appending(path: "Songs", directoryHint: .isDirectory))
    }

    func contains(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path
    }

    /// A file that doesn't exist yet: "Untitled", then "Untitled 2" and so on.
    func newFile(named name: String) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var base = name.replacing("/", with: "-").replacing(":", with: "-")
        while base.hasPrefix(".") { base.removeFirst() }
        if base.isEmpty { base = "Untitled" }
        var n = 1
        while true {
            let url = folder.appending(path: (n == 1 ? base : "\(base) \(n)") + "." + SongFile.fileExtension)
            if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return url }
            n += 1
        }
    }

    func songs() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.pathExtension == SongFile.fileExtension }
    }
}
