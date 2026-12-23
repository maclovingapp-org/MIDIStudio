import Foundation

/// Where to add time.
public enum TimeEdge: Hashable, Sendable { case before, after }

public extension Song {
    /// The full bars closest to `seconds`, at least one.
    func bars(closestTo seconds: Double) -> Int {
        max(1, Int((Double(ticks(forSeconds: seconds)) / Double(ticksPerBar)).rounded()))
    }

    /// Songs end long before ticks stop fitting in a file.
    private static var latestEnd: Int { 1 << 30 }

    /// Adds empty bars. Before: everything in the track moves later, and the other tracks stay. After: the song ends
    /// later, in silence.
    mutating func addBars(_ bars: Int, _ edge: TimeEdge, of trackID: Track.ID) {
        let added = bars * ticksPerBar
        guard let t = trackIndex(trackID), added > 0, end + added <= Self.latestEnd else { return }
        switch edge {
        case .before:
            for i in tracks[t].notes.indices { tracks[t].notes[i].start += added }
            if minimumEnd > 0 { minimumEnd += added }
            moveAnnotations(of: trackID, start: { $0 + added }, end: { $0 + added })
        case .after:
            minimumEnd = end + added
        }
    }

    /// Cuts a stretch of time out of a track. What follows in the track moves earlier to close the gap; the other tracks
    /// stay. Notes that reach into the stretch keep the part outside it. Silence at the end of the song gets shorter too.
    mutating func deleteTime(_ range: Range<Int>, in trackID: Track.ID) {
        guard let t = trackIndex(trackID), !range.isEmpty else { return }
        func moved(_ tick: Int) -> Int {
            tick <= range.lowerBound ? tick : tick < range.upperBound ? range.lowerBound : tick - range.count
        }
        let others = tracks.filter { $0.id != trackID }.map(\.end).max() ?? 0
        minimumEnd -= max(0, min(range.upperBound, minimumEnd) - max(range.lowerBound, others))

        // Less than a 32nd of a note that was cut isn't worth keeping.
        let sliver = ticksPerQuarter / 8
        tracks[t].notes = tracks[t].notes.compactMap { note in
            let start = moved(note.start), length = moved(note.end) - start
            guard length == note.duration || length >= max(1, sliver) else { return nil }
            var note = note
            note.start = start
            note.duration = length
            return note
        }
        tracks[t].notes.sortByTime()
        coloredRanges.removeAll { $0.trackID == trackID && moved($0.start) == moved($0.end) }
        moveAnnotations(of: trackID, start: moved, end: moved)
    }
}

extension Song {
    /// Moves a track's colored time and comments along with its notes. Comments on notes that are still there follow
    /// them anyway (`updateAnnotations`).
    mutating func moveAnnotations(of trackID: Track.ID, start: (Int) -> Int, end: (Int) -> Int) {
        for i in coloredRanges.indices where coloredRanges[i].trackID == trackID {
            let from = start(coloredRanges[i].start)
            coloredRanges[i].end = max(from + 1, end(coloredRanges[i].end))
            coloredRanges[i].start = from
        }
        for i in comments.indices where comments[i].trackID == trackID {
            guard let area = comments[i].area else { continue }
            // A comment whose time is gone stays, a beat long at most.
            let from = start(area.start)
            comments[i].area = NoteArea(start: from, end: max(end(area.end), from + min(area.end - area.start, ticksPerBeat)),
                                        low: area.low, high: area.high)
        }
    }
}
