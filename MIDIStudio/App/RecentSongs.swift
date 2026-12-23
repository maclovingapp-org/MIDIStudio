import Foundation
import MIDIStudioCore
import Observation

/// The songs opened or saved last, newest first, kept between launches. Songs that only the app keeps are always listed,
/// because this is the only way to open them again.
@MainActor
@Observable
final class RecentSongs {
    private(set) var songs: [RecentSong]
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "recentSongs"
    static let maximum = 10
    private let library: SongLibrary

    init(defaults: UserDefaults, library: SongLibrary) {
        self.defaults = defaults
        self.library = library
        songs = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([RecentSong].self, from: $0) } ?? []
        matchLibrary()
    }

    /// Drops app-kept songs whose file is gone and adds ones the list doesn't know.
    private func matchLibrary() {
        let files = library.songs()
        let paths = Set(files.map(Self.path))
        songs.removeAll { isKeptByApp($0) && !paths.contains($0.path) }
        let known = Set(songs.map(\.path))
        for url in files where !known.contains(Self.path(url)) {
            guard let data = try? Data(contentsOf: url), let song = try? SongFile(data: data).song else { continue }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .now
            songs.append(RecentSong(path: Self.path(url), name: url.deletingPathExtension().lastPathComponent,
                                    summary: song.summary, date: date, bookmark: Data()))
        }
        songs.sort { $0.date > $1.date }
    }

    private static func path(_ url: URL) -> String { url.standardizedFileURL.path(percentEncoded: false) }

    /// Whether the song is in the app's own folder.
    func isKeptByApp(_ song: RecentSong) -> Bool { library.contains(URL(filePath: song.path)) }

    func add(_ url: URL, song: Song, date: Date = .now) {
        // The app can always open its own folder; other places need a bookmark after a relaunch.
        guard let bookmark = library.contains(url) ? Data() : try? url.bookmarkData(options: .withSecurityScope) else { return }
        let path = Self.path(url)
        songs.removeAll { $0.path == path }
        songs.insert(RecentSong(path: path, name: url.deletingPathExtension().lastPathComponent, summary: song.summary,
                                date: date, bookmark: bookmark), at: 0)
        var others = 0
        songs.removeAll {
            guard !isKeptByApp($0) else { return false }
            others += 1
            return others > Self.maximum
        }
        store()
    }

    /// Takes a file off the list, after it moved.
    func forget(_ url: URL) {
        let path = Self.path(url)
        songs.removeAll { $0.path == path }
        store()
    }

    /// Where a listed file that's no longer at `url` is now. Files in the Trash count as deleted.
    func movedFile(from url: URL) -> URL? {
        let path = Self.path(url)
        guard let song = songs.first(where: { $0.path == path }), let found = self.url(for: song) else { return nil }
        let accessing = found.startAccessingSecurityScopedResource()
        defer { if accessing { found.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.fileExists(atPath: found.path(percentEncoded: false)),
              !found.pathComponents.contains(".Trash"), !found.pathComponents.contains(".Trashes") else { return nil }
        return found
    }

    /// Where the file is now, or nil when it's gone.
    func url(for song: RecentSong) -> URL? {
        if isKeptByApp(song) {
            return FileManager.default.fileExists(atPath: song.path) ? URL(filePath: song.path) : nil
        }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: song.bookmark, options: [.withSecurityScope, .withoutUI],
                                 bookmarkDataIsStale: &isStale) else { return nil }
        return url
    }

    func remove(_ song: RecentSong) {
        songs.removeAll { $0.id == song.id }
        store()
    }

    /// Songs that only the app keeps stay.
    func clear() {
        songs.removeAll { !isKeptByApp($0) }
        store()
    }

    private func store() {
        defaults.set(try? JSONEncoder().encode(songs), forKey: Self.key)
    }
}
