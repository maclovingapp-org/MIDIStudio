import MIDIStudioCore

/// Song values as plain properties, so controls bind to them and every change still goes through undo.
extension AppModel {
    var songTempo: Double {
        get { song?.tempo ?? 120 }
        set { setTempo(newValue) }
    }

    var songTimeSignature: TimeSignature {
        get { song?.timeSignature ?? .common }
        set { setTimeSignature(newValue) }
    }

    var songKey: MusicalKey {
        get { song?.key ?? .cMajor }
        set { setKey(newValue) }
    }

    /// The average velocity of the selected notes; setting it gives them all the same one.
    var selectedVelocity: Double {
        get {
            guard let id = selectedTrackID, let notes = song?.notes(selectedNotes, in: id), !notes.isEmpty else { return Double(velocity) }
            return Double(notes.map(\.velocity).reduce(0, +) / notes.count)
        }
        set { setVelocity(Int(newValue.rounded()), for: selectedNotes) }
    }

    /// The text of the comment being written.
    var editedCommentText: String {
        get { editingComment?.comment.text ?? "" }
        set { editingComment?.comment.text = newValue }
    }

    /// Whether the time being colored is colored for the selected track only.
    var editedRangeIsForTrack: Bool {
        get { editingRange?.isForTrack ?? false }
        set { setRangeIsForTrack(newValue) }
    }

    private func track(_ id: Track.ID) -> Track? { song?.trackIndex(id).flatMap { song?.tracks[$0] } }

    subscript(volumeOf id: Track.ID) -> Double {
        get { track(id)?.volume ?? 0 }
        set { setVolume(newValue, for: id) }
    }

    subscript(instrumentOf id: Track.ID) -> Instrument {
        get { track(id)?.instrument ?? .grandPiano }
        set { setInstrument(newValue, for: id) }
    }

    subscript(colorOf id: Track.ID) -> TrackColor {
        get { track(id)?.color ?? .blue }
        set { setColor(newValue, for: id) }
    }

    subscript(muteOf id: Track.ID) -> Bool {
        get { track(id)?.isMuted ?? false }
        set { if newValue != self[muteOf: id] { toggleMute(id) } }
    }

    subscript(soloOf id: Track.ID) -> Bool {
        get { track(id)?.isSolo ?? false }
        set { if newValue != self[soloOf: id] { toggleSolo(id) } }
    }
}
