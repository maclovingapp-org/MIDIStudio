import MIDIStudioCore

extension PenShape {
    var title: String {
        switch self {
        case .note: "Note"
        case .chord: "Chord"
        case .seventh: "Seventh"
        }
    }
}

extension AppModel {
    /// Turns the pen on or off. The comment tool takes the next click while it's on, so the pen ends it.
    func togglePen() {
        isPenOn = isPlacingComment || !isPenOn
        isPlacingComment = false
    }

    /// What the pen would draw from a press at `tick`, dragged to `dragged`.
    func penNotes(pitch: Int, at tick: Int, draggedTo dragged: Int? = nil) -> [Note] {
        guard let song, let track = selectedTrackID else { return [] }
        return song.penNotes(preferences.penShape, pitch: pitch, at: tick, draggedTo: dragged, length: newNoteLength(in: song),
                             velocity: velocity, grid: preferences.grid, in: track)
    }

    func addPenNotes(_ notes: [Note]) {
        guard let track = selectedTrackID, !notes.isEmpty else { return }
        perform(notes.count == 1 ? "Add Note" : "Add Chord") { $0.addNotes(notes, to: track) }
        selectedNotes = Set(notes.map(\.id))
    }
}
