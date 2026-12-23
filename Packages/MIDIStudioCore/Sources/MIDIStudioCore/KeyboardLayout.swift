import Foundation

/// What a key on the Mac keyboard does in keyboard mode. Keys are matched by their physical position (virtual key
/// code), so the layout stays the same on QWERTY, AZERTY or any other keyboard layout.
public enum KeyAction: Hashable, Sendable {
    /// Semitones above the C of the current octave.
    case note(Int)
    /// Diatonic chord on scale degree 0...6 of the song's key.
    case chord(Int)
    case octaveDown
    case octaveUp
    case velocityDown
    case velocityUp
}

/// The Musical Typing layout: the home row plays white keys, the row above plays black keys, Z and X move the octave,
/// C and V change how hard notes are played, and 1 to 7 play the chords of the song's key.
public enum KeyboardLayout {
    /// (virtual key code, label, action). Key codes are the ANSI positions from `Carbon.HIToolbox.Events`.
    public static let keys: [(code: UInt16, label: String, action: KeyAction)] = [
        (0, "A", .note(0)), (13, "W", .note(1)), (1, "S", .note(2)), (14, "E", .note(3)), (2, "D", .note(4)),
        (3, "F", .note(5)), (17, "T", .note(6)), (5, "G", .note(7)), (16, "Y", .note(8)), (4, "H", .note(9)),
        (32, "U", .note(10)), (38, "J", .note(11)), (40, "K", .note(12)), (31, "O", .note(13)), (37, "L", .note(14)),
        (35, "P", .note(15)), (41, ";", .note(16)), (39, "'", .note(17)),
        (6, "Z", .octaveDown), (7, "X", .octaveUp), (8, "C", .velocityDown), (9, "V", .velocityUp),
        (18, "1", .chord(0)), (19, "2", .chord(1)), (20, "3", .chord(2)), (21, "4", .chord(3)),
        (23, "5", .chord(4)), (22, "6", .chord(5)), (26, "7", .chord(6))
    ]

    private static let byCode: [UInt16: KeyAction] = Dictionary(uniqueKeysWithValues: keys.map { ($0.code, $0.action) })

    public static func action(forKeyCode code: UInt16) -> KeyAction? { byCode[code] }

    /// The key label for a note offset above the current octave's C, if a key plays it.
    public static func label(forNoteOffset offset: Int) -> String? {
        keys.first { $0.action == .note(offset) }?.label
    }

    /// Velocity steps for C and V.
    public static let velocities = [20, 40, 60, 80, 100, 115, 127]
    public static let defaultVelocity = 100

    public static func velocity(after velocity: Int, up: Bool) -> Int {
        if up { return velocities.first { $0 > velocity } ?? velocities.last! }
        return velocities.last { $0 < velocity } ?? velocities.first!
    }

    /// The octave of the A key, C1 to C7 (A plays C4, middle C, by default).
    public static let octaveRange = 1...7
    public static let defaultOctave = 4
}
