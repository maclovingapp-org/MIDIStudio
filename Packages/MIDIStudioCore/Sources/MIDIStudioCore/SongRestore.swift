import Foundation

/// What to bring back from a version.
public struct RestoreRequest: Hashable, Sendable {
    public enum Setting: String, CaseIterable, Sendable, Identifiable {
        case tempo, timeSignature, key
        public var id: String { rawValue }
    }

    /// Where restored tracks go.
    public enum Placement: Hashable, Sendable {
        /// Over the track as it is now (or back in, when it was deleted).
        case replace
        /// As a new track below the current one, which stays as it is.
        case newTrack
    }

    /// Tracks of the version to restore.
    public var tracks: Set<Track.ID>
    /// Bars to restore, counted from 0, in the version's time signature. Nil restores whole tracks.
    public var bars: Range<Int>?
    public var settings: Set<Setting>
    public var placement: Placement

    public init(tracks: Set<Track.ID> = [], bars: Range<Int>? = nil, settings: Set<Setting> = [], placement: Placement = .replace) {
        self.tracks = tracks
        self.bars = bars
        self.settings = settings
        self.placement = placement
    }

    public var isEmpty: Bool { tracks.isEmpty && settings.isEmpty }
}

/// How a version's track compares with the song now.
public struct TrackComparison: Identifiable, Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case same
        case changed
        /// The track is not in the song any more.
        case deleted
    }

    public let track: Track
    public let status: Status
    public var id: Track.ID { track.id }
}

public extension Song {
    /// The number of bars up to the last note, at least one.
    var barCount: Int { max(1, (end + ticksPerBar - 1) / ticksPerBar) }

    /// Each track of `version`, compared with this song.
    func comparison(with version: Song) -> [TrackComparison] {
        version.tracks.map { track in
            guard let index = trackIndex(track.id) else { return TrackComparison(track: track, status: .deleted) }
            return TrackComparison(track: track, status: tracks[index].hasSameMusic(as: track) ? .same : .changed)
        }
    }

    /// The whole song as it was in `version`. Tracks that are still here keep their mute, solo and color.
    func restoringAll(from version: Song) -> Song {
        var restored = version
        for index in restored.tracks.indices {
            restored.tracks[index] = restored.tracks[index].withNewNoteIDs()
            restored.tracks[index].isMuted = false
            restored.tracks[index].isSolo = false
            if let current = trackIndex(restored.tracks[index].id) {
                restored.tracks[index].isMuted = tracks[current].isMuted
                restored.tracks[index].isSolo = tracks[current].isSolo
                restored.tracks[index].color = tracks[current].color
            }
        }
        restored.keepAnnotations(of: self, andReturningTracksOf: version)
        return restored
    }

    /// This song with only the requested parts of `version` brought back.
    func restoring(_ request: RestoreRequest, from version: Song) -> Song {
        var song = self
        if request.settings.contains(.tempo) { song.tempo = version.tempo }
        if request.settings.contains(.timeSignature) { song.timeSignature = version.timeSignature }
        if request.settings.contains(.key) { song.key = version.key }

        let range = request.bars.map { ($0.lowerBound * version.ticksPerBar)..<($0.upperBound * version.ticksPerBar) }
        for (position, old) in version.tracks.enumerated() where request.tracks.contains(old.id) {
            var restored = old.withNewNoteIDs()
            restored.isMuted = false
            restored.isSolo = false
            if let range { restored.notes.removeAll { !range.contains($0.start) } }
            restored.rescale(from: version.ticksPerQuarter, to: song.ticksPerQuarter)
            let current = song.trackIndex(old.id)

            if request.placement == .newTrack {
                restored.id = UUID()
                restored.color = nil
                restored.name = song.unusedName("\(old.name) (Restored)")
                song.tracks.insert(restored, at: current.map { $0 + 1 } ?? song.tracks.count)
            } else if let current {
                if let range {
                    // Only the notes of these bars change; the track keeps its name, instrument and volume.
                    let scale = { (tick: Int) in tick * song.ticksPerQuarter / version.ticksPerQuarter }
                    let here = scale(range.lowerBound)..<scale(range.upperBound)
                    song.tracks[current].notes.removeAll { here.contains($0.start) }
                    song.tracks[current].notes += restored.notes
                    song.tracks[current].notes.sortByTime()
                } else {
                    restored.isMuted = song.tracks[current].isMuted
                    restored.isSolo = song.tracks[current].isSolo
                    restored.color = song.tracks[current].color
                    song.tracks[current] = restored
                }
            } else {
                song.tracks.insert(restored, at: min(position, song.tracks.count))
            }
        }
        song.keepAnnotations(of: self, andReturningTracksOf: version)
        return song
    }

    internal func unusedName(_ base: String) -> String {
        let names = Set(tracks.map(\.name))
        guard names.contains(base) else { return base }
        var n = 2
        while names.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }
}

extension Track {
    /// The same notes with new identities, so restored notes never clash with ones that are still in the song.
    func withNewNoteIDs() -> Track {
        var track = self
        track.notes = notes.map { $0.copy() }
        return track
    }

    mutating func rescale(from old: Int, to new: Int) {
        guard old != new else { return }
        for i in notes.indices {
            notes[i].start = notes[i].start * new / old
            notes[i].duration = max(1, notes[i].duration * new / old)
        }
    }
}
