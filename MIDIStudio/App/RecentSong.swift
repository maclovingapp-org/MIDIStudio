import Foundation

/// One row of the start screen's Recent Songs list.
struct RecentSong: Codable, Identifiable, Hashable {
    /// The file's path when it was last opened or saved.
    let path: String
    let name: String
    /// "3 tracks · 100 BPM · A Minor"
    let summary: String
    let date: Date
    /// Lets the sandboxed app open the file again after a relaunch.
    let bookmark: Data

    var id: String { path }
    var isMIDIFile: Bool { !path.lowercased().hasSuffix(".midistudio") }
}
