import MIDIStudioCore

extension Song {
    /// "3 tracks · 100 BPM · A Minor"
    var summary: String {
        let count = tracks.count == 1 ? "1 track" : "\(tracks.count) tracks"
        return "\(count) · \(tempoText) · \(key)"
    }

    var tempoText: String { tempo.formatted(.number.precision(.fractionLength(0...1))) + " BPM" }

    /// Bar, beat and sixteenth, counted from 1: "12.3.1".
    func positionText(at tick: Int) -> String {
        let inBar = tick % ticksPerBar
        let sixteenth = max(1, ticksPerBeat / 4)
        return "\(tick / ticksPerBar + 1).\(inBar / ticksPerBeat + 1).\(min(4, inBar % ticksPerBeat / sixteenth + 1))"
    }

    /// Minutes, seconds and tenths: "1:04.2".
    func timeText(at tick: Int) -> String {
        let tenths = Int(seconds(forTicks: tick) * 10)
        let seconds = tenths / 10 % 60
        return "\(tenths / 600):\(seconds < 10 ? "0" : "")\(seconds).\(tenths % 10)"
    }
}

extension Song {
    /// "Bar 9" or "Bars 9–13" for the bars a stretch of time touches.
    func barsText(_ range: Range<Int>) -> String {
        let first = range.lowerBound / ticksPerBar + 1
        let last = max(first, (range.upperBound - 1) / ticksPerBar + 1)
        return first == last ? "Bar \(first)" : "Bars \(first)–\(last)"
    }

    /// What a comment is about: "Bars 9–13 · 4 notes", "Bar 2 · Area" or "Whole track".
    func placeText(of comment: SongComment) -> String {
        guard let track = comment.trackID else { return "Whole song" }
        guard let area = comment.area else { return "Whole track" }
        let count = notes(comment.noteIDs, in: track).count
        let what = comment.noteIDs.isEmpty ? "Area" : count == 0 ? "Deleted notes" : count == 1 ? "1 note" : "\(count) notes"
        return "\(barsText(area.start..<area.end)) · \(what)"
    }
}
