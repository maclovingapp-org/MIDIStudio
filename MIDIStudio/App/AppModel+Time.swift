import MIDIStudioCore

/// Adding and cutting time.
extension AppModel {
    static let timePresets = [60, 120, 300]

    var selectedTrackName: String { selectedTrackIndex.flatMap { song?.tracks[$0].name } ?? "" }

    /// An empty track has nothing to move.
    var canAddTimeBefore: Bool { selectedTrackIndex.map { song?.tracks[$0].notes.isEmpty == false } ?? false }

    func addTime(seconds: Double, _ edge: TimeEdge) {
        guard let song, let track = selectedTrackID, edge == .after || canAddTimeBefore else { return }
        let bars = song.bars(closestTo: seconds)
        perform(edge == .before ? "Add Time Before" : "Add Time After") { $0.addBars(bars, edge, of: track) }
    }

    /// Whether cutting `range` from the selected track changes anything.
    func canDeleteTime(_ range: Range<Int>) -> Bool {
        guard let song, let track = selectedTrackID else { return false }
        var cut = song
        cut.deleteTime(range, in: track)
        return cut != song
    }

    func deleteTime(_ range: Range<Int>) {
        guard let track = selectedTrackID, canDeleteTime(range) else { return }
        finishColoring()
        perform("Delete Time") { $0.deleteTime(range, in: track) }
        selectedNotes = Set(song?.notes(selectedNotes, in: track).map(\.id) ?? [])
    }
}
