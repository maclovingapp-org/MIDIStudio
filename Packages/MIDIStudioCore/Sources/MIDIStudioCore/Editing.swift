import Foundation

/// A note length or grid step.
public enum GridValue: String, CaseIterable, Codable, Sendable, Identifiable {
    case off
    case bar
    case half
    case quarter
    case eighth
    case sixteenth
    case thirtySecond
    case eighthTriplet
    case sixteenthTriplet

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .off: "Off"
        case .bar: "1 Bar"
        case .half: "1/2"
        case .quarter: "1/4"
        case .eighth: "1/8"
        case .sixteenth: "1/16"
        case .thirtySecond: "1/32"
        case .eighthTriplet: "1/8 Triplet"
        case .sixteenthTriplet: "1/16 Triplet"
        }
    }

    /// Length in ticks, or nil when snapping is off.
    public func ticks(in song: Song) -> Int? {
        let q = song.ticksPerQuarter
        switch self {
        case .off: return nil
        case .bar: return song.ticksPerBar
        case .half: return q * 2
        case .quarter: return q
        case .eighth: return q / 2
        case .sixteenth: return q / 4
        case .thirtySecond: return max(1, q / 8)
        case .eighthTriplet: return q / 3
        case .sixteenthTriplet: return max(1, q / 6)
        }
    }
}

public extension Song {
    // MARK: Snapping

    func snap(_ tick: Int, to grid: GridValue) -> Int {
        guard let step = grid.ticks(in: self), step > 0 else { return max(0, tick) }
        return max(0, Int((Double(tick) / Double(step)).rounded()) * step)
    }

    func snapDown(_ tick: Int, to grid: GridValue) -> Int {
        guard let step = grid.ticks(in: self), step > 0 else { return max(0, tick) }
        return max(0, tick / step * step)
    }

    // MARK: Notes

    mutating func addNote(_ note: Note, to trackID: Track.ID) {
        guard let t = trackIndex(trackID) else { return }
        tracks[t].notes.append(note)
        tracks[t].notes.sortByTime()
    }

    mutating func addNotes(_ notes: [Note], to trackID: Track.ID) {
        guard let t = trackIndex(trackID), !notes.isEmpty else { return }
        tracks[t].notes += notes
        tracks[t].notes.sortByTime()
    }

    mutating func deleteNotes(_ ids: Set<Note.ID>, in trackID: Track.ID) {
        guard let t = trackIndex(trackID) else { return }
        tracks[t].notes.removeAll { ids.contains($0.id) }
    }

    /// Moves notes in time and pitch, keeping them inside the song's range.
    mutating func moveNotes(_ ids: Set<Note.ID>, in trackID: Track.ID, byTicks dt: Int, semitones dp: Int) {
        guard let t = trackIndex(trackID) else { return }
        let chosen = tracks[t].notes.filter { ids.contains($0.id) }
        guard let earliest = chosen.map(\.start).min(),
              let lowest = chosen.map(\.pitch).min(), let highest = chosen.map(\.pitch).max() else { return }
        let dt = max(dt, -earliest)
        let dp = min(max(dp, -lowest), 127 - highest)
        for i in tracks[t].notes.indices where ids.contains(tracks[t].notes[i].id) {
            tracks[t].notes[i].start += dt
            tracks[t].notes[i].pitch += dp
        }
        tracks[t].notes.sortByTime()
    }

    mutating func resizeNotes(_ ids: Set<Note.ID>, in trackID: Track.ID, byTicks dt: Int, minimum: Int = 1) {
        guard let t = trackIndex(trackID) else { return }
        for i in tracks[t].notes.indices where ids.contains(tracks[t].notes[i].id) {
            tracks[t].notes[i].duration = max(minimum, tracks[t].notes[i].duration + dt)
        }
    }

    mutating func setVelocity(_ velocity: Int, for ids: Set<Note.ID>, in trackID: Track.ID) {
        guard let t = trackIndex(trackID) else { return }
        for i in tracks[t].notes.indices where ids.contains(tracks[t].notes[i].id) {
            tracks[t].notes[i].velocity = velocity.clamped(to: 1...127)
        }
    }

    mutating func transpose(_ ids: Set<Note.ID>, in trackID: Track.ID, semitones: Int) {
        moveNotes(ids, in: trackID, byTicks: 0, semitones: semitones)
    }

    /// Snaps note starts to the grid. `strength` 1 moves them all the way, 0.5 halfway. Lengths are kept, and
    /// snapped too when `lengths` is set (never shorter than one grid step).
    mutating func quantize(_ ids: Set<Note.ID>, in trackID: Track.ID, to grid: GridValue, strength: Double = 1,
                           lengths: Bool = false) {
        guard let t = trackIndex(trackID), let step = grid.ticks(in: self) else { return }
        let strength = strength.clamped(to: 0...1)
        for i in tracks[t].notes.indices where ids.contains(tracks[t].notes[i].id) {
            var note = tracks[t].notes[i]
            let target = snap(note.start, to: grid)
            note.start = note.start + Int((Double(target - note.start) * strength).rounded())
            if lengths {
                note.duration = max(step, Int((Double(note.duration) / Double(step)).rounded()) * step)
            }
            tracks[t].notes[i] = note
        }
        tracks[t].notes.sortByTime()
    }

    /// Copies of `notes` with new identities, placed so the earliest starts at `tick`.
    static func pasted(_ notes: [Note], at tick: Int) -> [Note] {
        guard let earliest = notes.map(\.start).min() else { return [] }
        return notes.map { $0.copy(byTicks: tick - earliest) }
    }

    func notes(_ ids: Set<Note.ID>, in trackID: Track.ID) -> [Note] {
        guard let t = trackIndex(trackID) else { return [] }
        return tracks[t].notes.filter { ids.contains($0.id) }
    }

    // MARK: Tracks

    /// A name like "Piano 2" that no track uses yet.
    func unusedTrackName(for instrument: Instrument) -> String {
        let base = instrument == .grandPiano ? "Piano" : instrument.name
        let names = Set(tracks.map(\.name))
        if !names.contains(base) { return base }
        var n = 2
        while names.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    @discardableResult
    mutating func addTrack(instrument: Instrument = .grandPiano) -> Track.ID {
        let track = Track(name: unusedTrackName(for: instrument), instrument: instrument)
        tracks.append(track)
        return track.id
    }

    @discardableResult
    mutating func duplicateTrack(_ id: Track.ID) -> Track.ID? {
        guard let t = trackIndex(id) else { return nil }
        var copy = tracks[t]
        copy.id = UUID()
        copy.name = "\(copy.name) Copy"
        copy.isSolo = false
        copy.color = nil
        copy.notes = copy.notes.map { $0.copy() }
        tracks.insert(copy, at: t + 1)
        return copy.id
    }

    mutating func removeTrack(_ id: Track.ID) {
        tracks.removeAll { $0.id == id }
        updateAnnotations()
    }
}

extension Array where Element == Note {
    mutating func sortByTime() {
        sort { ($0.start, $0.pitch) < ($1.start, $1.pitch) }
    }
}

public extension Song {
    /// Adds the tracks of another song below this one's, from bar 1 and in this song's tempo. Returns the new tracks.
    /// The only track of a file that doesn't name it gets the file's name.
    @discardableResult
    mutating func addTracks(of other: Song, fileName: String) -> [Track.ID] {
        var added: [Track.ID] = []
        for old in other.tracks {
            var track = old.withNewNoteIDs()
            track.id = UUID()
            track.color = nil
            track.isMuted = false
            track.isSolo = false
            track.rescale(from: other.ticksPerQuarter, to: ticksPerQuarter)
            track.name = unusedName(other.tracks.count == 1 && old.name == old.instrument.name ? fileName : old.name)
            tracks.append(track)
            added.append(track.id)
        }
        return added
    }
}
