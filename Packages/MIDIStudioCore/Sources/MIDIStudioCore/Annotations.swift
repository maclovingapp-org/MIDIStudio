import Foundation

/// A stretch of time with a color of its own, as a reminder. It isn't music.
public struct ColoredRange: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var start: Int
    public var end: Int
    public var color: TrackColor
    /// The track it belongs to, or nil for the whole song.
    public var trackID: Track.ID?

    public init(id: UUID = UUID(), start: Int, end: Int, color: TrackColor, trackID: Track.ID? = nil) {
        self.id = id
        self.start = max(0, start)
        self.end = max(self.start + 1, end)
        self.color = color
        self.trackID = trackID
    }
}

/// A box on the piano roll: from `start` up to `end`, and from the `low` to the `high` pitch.
public struct NoteArea: Hashable, Codable, Sendable {
    public var start: Int
    public var end: Int
    public var low: Int
    public var high: Int

    public init(start: Int, end: Int, low: Int, high: Int) {
        self.start = max(0, start)
        self.end = max(self.start + 1, end)
        self.low = min(low, high).clamped(to: 0...127)
        self.high = max(low, high).clamped(to: 0...127)
    }

    /// The box around some notes, or nil when there are none.
    public init?(around notes: [Note]) {
        guard let start = notes.map(\.start).min(), let end = notes.map(\.end).max(),
              let low = notes.map(\.pitch).min(), let high = notes.map(\.pitch).max() else { return nil }
        self.init(start: start, end: end, low: low, high: high)
    }
}

/// A note to self about the whole song, a track, some notes or an area of the piano roll.
public struct SongComment: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var text: String
    public var date: Date
    public var isDone: Bool
    /// Nil when the comment is about the whole song.
    public var trackID: Track.ID?
    /// The notes it's about. Empty for an area, a track or the song.
    public var noteIDs: Set<Note.ID>
    /// Where it is on the piano roll. With notes it follows them, and stays at their last place when they're deleted.
    public var area: NoteArea?

    public init(id: UUID = UUID(), text: String, date: Date = .now, isDone: Bool = false, trackID: Track.ID? = nil,
                noteIDs: Set<Note.ID> = [], area: NoteArea? = nil) {
        self.id = id
        self.text = text
        self.date = date
        self.isDone = isDone
        self.trackID = trackID
        self.noteIDs = trackID == nil ? [] : noteIDs
        self.area = trackID == nil ? nil : area
    }
}

public extension Song {
    // MARK: Colors

    /// Gives notes a color of their own, or with nil the track's color again.
    mutating func setNoteColor(_ color: TrackColor?, for ids: Set<Note.ID>, in trackID: Track.ID) {
        guard let t = trackIndex(trackID) else { return }
        for i in tracks[t].notes.indices where ids.contains(tracks[t].notes[i].id) { tracks[t].notes[i].color = color }
    }

    /// Puts a colored range in the song, in place of the one with the same identity. Ranges for the same track (or for
    /// the whole song) never overlap: older ones make room.
    mutating func place(_ range: ColoredRange) {
        var kept: [ColoredRange] = []
        for old in coloredRanges where old.id != range.id {
            guard old.trackID == range.trackID, old.start < range.end, range.start < old.end else { kept.append(old); continue }
            if old.start < range.start {
                var left = old
                left.end = range.start
                kept.append(left)
            }
            if old.end > range.end {
                var right = old
                right.start = range.end
                if old.start < range.start { right.id = UUID() }
                kept.append(right)
            }
        }
        coloredRanges = (kept + [range]).sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    /// The ranges to show with a track selected: the whole song's first, so the track's own lie on top.
    func coloredRanges(showing trackID: Track.ID?) -> [ColoredRange] {
        coloredRanges.filter { $0.trackID == nil } + coloredRanges.filter { $0.trackID != nil && $0.trackID == trackID }
    }

    // MARK: Comments

    /// Moves comments along with their notes, and drops comments and colors of tracks that are gone.
    mutating func updateAnnotations() {
        guard !comments.isEmpty || !coloredRanges.isEmpty else { return }
        let known = Set(tracks.map(\.id))
        coloredRanges.removeAll { range in range.trackID.map { !known.contains($0) } ?? false }
        comments.removeAll { comment in comment.trackID.map { !known.contains($0) } ?? false }
        for i in comments.indices where !comments[i].noteIDs.isEmpty {
            if let track = comments[i].trackID, let area = NoteArea(around: notes(comments[i].noteIDs, in: track)) { comments[i].area = area }
        }
    }
}

extension Song {
    /// Today's comments and colored ranges stay when a version is restored. Those of a track that had been deleted come
    /// back with it. Comments find their notes again by pitch and time, because restored notes have new identities.
    mutating func keepAnnotations(of current: Song, andReturningTracksOf version: Song) {
        let here = Set(current.tracks.map(\.id))
        let returning = Set(tracks.map(\.id)).subtracting(here)
        let resolution = ticksPerQuarter
        var comments: [SongComment] = [], ranges: [ColoredRange] = []
        for (source, isCurrent) in [(current, true), (version, false)] {
            let belongs = { (track: Track.ID?) in track.map { isCurrent || returning.contains($0) } ?? isCurrent }
            let scale = { (tick: Int) in tick * resolution / source.ticksPerQuarter }
            ranges += source.coloredRanges.filter { belongs($0.trackID) }.map {
                ColoredRange(id: $0.id, start: scale($0.start), end: scale($0.end), color: $0.color, trackID: $0.trackID)
            }
            comments += source.comments.filter { belongs($0.trackID) }.map { old in
                var comment = old
                comment.area = old.area.map { NoteArea(start: scale($0.start), end: scale($0.end), low: $0.low, high: $0.high) }
                if let id = old.trackID, let index = trackIndex(id), !old.noteIDs.isEmpty {
                    let places = Set(source.notes(old.noteIDs, in: id).map { [$0.pitch, scale($0.start)] })
                    let found = tracks[index].notes.filter { old.noteIDs.contains($0.id) || places.contains([$0.pitch, $0.start]) }
                    if !found.isEmpty { comment.noteIDs = Set(found.map(\.id)) }
                }
                return comment
            }
        }
        self.comments = comments
        coloredRanges = ranges
        updateAnnotations()
    }
}
