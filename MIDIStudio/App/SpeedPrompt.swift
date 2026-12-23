import MIDIStudioCore

/// Asks for a percentage to make the selected notes slower or faster by.
struct SpeedPrompt: Identifiable {
    let direction: SpeedChange.Direction
    var id: String { direction.title }
}

extension SpeedChange.Direction {
    var title: String { self == .slower ? "Make Slower" : "Make Faster" }
}
