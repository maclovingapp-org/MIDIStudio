import MIDIStudioCore

extension SongVersion {
    var title: String {
        if let name { return name }
        switch kind {
        case .saved: return "Saved"
        case .automatic: return "Automatic"
        case .safety: return "Before a big change"
        }
    }

    var symbol: String {
        if name != nil { return "bookmark.fill" }
        switch kind {
        case .saved: return "checkmark.circle"
        case .automatic: return "clock"
        case .safety: return "shield"
        }
    }

    var summary: String {
        let tracks = song.tracks.count == 1 ? "1 track" : "\(song.tracks.count) tracks"
        return "\(tracks) · \(song.noteCount) notes"
    }
}
