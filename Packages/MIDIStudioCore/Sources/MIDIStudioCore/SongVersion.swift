import Foundation

/// The song as it was at one moment.
public struct SongVersion: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        /// Made when the song was saved.
        case saved
        /// Made by itself while working.
        case automatic
        /// Made just before a version was restored or a track was deleted.
        case safety
    }

    public let id: UUID
    public var date: Date
    public var kind: Kind
    /// The name the person gave it, such as "Before chorus". Named versions are never removed automatically.
    public var name: String?
    public internal(set) var song: Song

    public init(id: UUID = UUID(), date: Date = .now, kind: Kind, name: String? = nil, song: Song) {
        self.id = id
        self.date = date
        self.kind = kind
        self.name = name
        self.song = song
    }
}
