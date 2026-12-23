import Foundation

/// A song's versions, oldest first.
public struct VersionHistory: Hashable, Sendable {
    public private(set) var versions: [SongVersion]

    /// Automatic versions are thinned out as they age, and older unnamed saves beyond this number are removed.
    public static let maximumSavedVersions = 200
    public static let maximumAutomaticVersions = 60

    public init(versions: [SongVersion] = []) {
        self.versions = versions.sorted { $0.date < $1.date }
    }

    public var isEmpty: Bool { versions.isEmpty }
    public var latest: SongVersion? { versions.last }

    public subscript(id: SongVersion.ID?) -> SongVersion? {
        guard let id else { return nil }
        return versions.first { $0.id == id }
    }

    /// Adds a version of `song`. When nothing changed since the latest version, no copy is made: the latest one
    /// becomes a saved version or takes the name instead. Returns the version that holds the song.
    @discardableResult
    public mutating func record(_ song: Song, kind: SongVersion.Kind, name: String? = nil, date: Date = .now) -> SongVersion.ID {
        let name = Self.cleaned(name)
        if let last = versions.indices.last, versions[last].song.hasSameMusic(as: song),
           name == nil || versions[last].name == nil {
            // The same music, but its colors and comments may be newer.
            versions[last].song = song
            if kind == .saved { versions[last].kind = .saved }
            if let name { versions[last].name = name }
            return versions[last].id
        }
        let version = SongVersion(date: date, kind: kind, name: name, song: song)
        versions.append(version)
        prune(now: date)
        return version.id
    }

    /// Gives a version a name, or removes it when the name is empty.
    public mutating func rename(_ id: SongVersion.ID, to name: String?) {
        guard let index = versions.firstIndex(where: { $0.id == id }) else { return }
        versions[index].name = Self.cleaned(name)
    }

    public mutating func remove(_ id: SongVersion.ID) {
        versions.removeAll { $0.id == id }
    }

    private static func cleaned(_ name: String?) -> String? {
        let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : name
    }

    /// Unnamed versions the app made by itself: all from the last hour, the newest of each hour for a day, then the
    /// newest of each day. Named versions always stay, and so does the latest version.
    mutating func prune(now: Date) {
        guard let newest = versions.last?.id else { return }
        var keep: Set<SongVersion.ID> = [newest]
        var buckets: Set<String> = []
        var automatic = 0, saved = 0
        for version in versions.reversed() {
            if version.name != nil { keep.insert(version.id); continue }
            if version.kind == .saved {
                saved += 1
                if saved <= Self.maximumSavedVersions { keep.insert(version.id) }
                continue
            }
            let age = now.timeIntervalSince(version.date)
            if age > 3600 {
                let bucket = age <= 86_400 ? "h\(Int(version.date.timeIntervalSince1970 / 3600))"
                                           : "d\(Int(version.date.timeIntervalSince1970 / 86_400))"
                guard buckets.insert(bucket).inserted else { continue }
            }
            automatic += 1
            if automatic <= Self.maximumAutomaticVersions { keep.insert(version.id) }
        }
        versions.removeAll { !keep.contains($0.id) }
    }
}

public extension Song {
    /// Whether both songs save the same music. Mute, solo and colors are about working with the song and note
    /// identities are internal, so none of them count.
    func hasSameMusic(as other: Song) -> Bool {
        ticksPerQuarter == other.ticksPerQuarter && tempo == other.tempo && timeSignature == other.timeSignature
            && key == other.key && tracks.count == other.tracks.count
            && minimumEnd == other.minimumEnd
            && zip(tracks, other.tracks).allSatisfy { $0.id == $1.id && $0.hasSameMusic(as: $1) }
    }
}

public extension Track {
    func hasSameMusic(as other: Track) -> Bool {
        name == other.name && instrument == other.instrument && volume == other.volume && hasSameNotes(as: other)
    }

    func hasSameNotes(as other: Track) -> Bool {
        notes.count == other.notes.count && zip(notes, other.notes).allSatisfy {
            $0.pitch == $1.pitch && $0.start == $1.start && $0.duration == $1.duration && $0.velocity == $1.velocity
        }
    }
}
