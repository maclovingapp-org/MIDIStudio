import MIDIStudioCore

/// Asks how many seconds to add before the track or after the song.
struct TimePrompt: Identifiable {
    let edge: TimeEdge
    var id: TimeEdge { edge }
}
