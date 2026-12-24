import Foundation

/// Makes notes slower or faster by a percentage of their length: 25% slower turns 4 bars into 5, 25% faster into 3.
public struct SpeedChange: Hashable, Sendable {
    public enum Direction: Hashable, Sendable { case slower, faster }

    public var direction: Direction
    public var percent: Double

    /// The percentages offered in the menus.
    public static let presets: [Double] = [10, 25, 50]

    public init(_ direction: Direction, percent: Double) {
        self.direction = direction
        self.percent = percent.clamped(to: Self.range(direction))
    }

    /// Slower can be up to five times as long, faster down to a tenth of the length.
    public static func range(_ direction: Direction) -> ClosedRange<Double> { direction == .slower ? 1...400 : 1...90 }

    /// What the length is multiplied by.
    public var factor: Double { direction == .slower ? 1 + percent / 100 : 1 - percent / 100 }
}

public extension Song {
    /// Where `ids` begin and end.
    func span(of ids: Set<Note.ID>, in trackID: Track.ID) -> Range<Int>? {
        NoteArea(around: notes(ids, in: trackID)).map { $0.start..<$0.end }
    }

    /// Changes the speed of a track's notes from the first to the last of `ids`, with every note that starts in between,
    /// so chords stay together. The first note stays in place. Slower, all that follows in the track moves later by the
    /// added length; faster, it stays and leaves a gap. Notes of one pitch never come to overlap.
    mutating func changeSpeed(of ids: Set<Note.ID>, in trackID: Track.ID, by change: SpeedChange) {
        guard let t = trackIndex(trackID), let span = span(of: ids, in: trackID) else { return }
        let start = span.lowerBound, end = span.upperBound
        // Where a time up to the end of the stretch goes. Later times keep their distance from its end.
        func stretched(_ tick: Int) -> Int {
            let scaled = start + Int((Double(min(tick, end) - start) * change.factor).rounded())
            return scaled + max(0, tick - end)
        }
        let added = max(0, stretched(end) - end)
        guard self.end + added <= Self.latestEnd else { return }
        func newStart(_ tick: Int) -> Int { tick < start ? tick : tick < end ? stretched(tick) : tick + added }
        func newEnd(_ tick: Int) -> Int { tick <= start ? tick : tick <= end ? stretched(tick) : tick + added }

        var firstStarts: [Int: Int] = [:]
        for i in tracks[t].notes.indices where tracks[t].notes[i].start >= start {
            let note = tracks[t].notes[i]
            let isLater = note.start >= end
            let moved = newStart(note.start)
            tracks[t].notes[i].start = moved
            tracks[t].notes[i].duration = isLater ? note.duration : max(1, stretched(note.end) - moved)
            if !isLater { firstStarts[note.pitch] = min(firstStarts[note.pitch] ?? .max, moved) }
        }
        // A note held from before the stretch ends where the same pitch now starts.
        for i in tracks[t].notes.indices where tracks[t].notes[i].start < start {
            let note = tracks[t].notes[i]
            if let next = firstStarts[note.pitch], note.end > next { tracks[t].notes[i].duration = next - note.start }
        }
        tracks[t].notes.sortByTime()

        moveAnnotations(of: trackID, start: newStart, end: newEnd)
    }
}
