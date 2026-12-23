import Foundation

/// What the pen draws with one click.
public enum PenShape: String, CaseIterable, Codable, Sendable, Identifiable {
    case note, chord, seventh

    public var id: String { rawValue }

    /// The pitches for a click on `pitch`. Chords come from the key and start on that note, or on the key's next note
    /// down when it isn't in the key.
    public func pitches(from pitch: Int, in key: MusicalKey) -> [Int] {
        guard self != .note, let root = ((0..<12).map { pitch - $0 } + (1..<12).map { pitch + $0 }).first(where: { $0 >= 0 && key.contains($0) }),
              let degree = key.pitchClasses.firstIndex(of: root % 12) else { return [pitch] }
        let chord = key.chord(degree: degree, octave: 4, seventh: self == .seventh).pitches
        return chord.map { $0 - chord[0] + root }.filter { $0 <= 127 }
    }
}

public extension Song {
    /// The notes the pen draws from a press at `tick`, not yet in the song. They last `length`, or up to the end of the
    /// grid step at `dragged` when that's later. They never overlap a note of the same pitch: they stop where the next
    /// one starts, and a pitch that's already sounding is left out.
    func penNotes(_ shape: PenShape, pitch: Int, at tick: Int, draggedTo dragged: Int? = nil, length: Int, velocity: Int,
                  grid: GridValue, in trackID: Track.ID) -> [Note] {
        guard let t = trackIndex(trackID) else { return [] }
        let track = tracks[t]
        let pitches = (track.instrument.isDrums ? .note : shape).pitches(from: pitch, in: key)
        let others = track.notes.filter { pitches.contains($0.pitch) }
        var start = snapDown(tick, to: grid)
        // A press in what's left of a step begins where the note in that step ends.
        for note in others where note.start <= start && start < note.end && note.end <= tick { start = note.end }
        let step = grid.ticks(in: self) ?? 1
        let end = max(start + max(1, length), dragged.map { snapDown($0, to: grid) + step } ?? 0)
        return pitches.compactMap { pitch in
            let same = others.filter { $0.pitch == pitch }
            guard !same.contains(where: { $0.start <= start && start < $0.end }) else { return nil }
            let limit = same.map(\.start).filter { $0 > start }.min() ?? .max
            return Note(pitch: pitch, start: start, duration: min(end, limit) - start, velocity: velocity)
        }
    }
}
