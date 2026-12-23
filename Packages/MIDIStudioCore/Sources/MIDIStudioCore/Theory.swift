import Foundation

public enum NoteName {
    static let sharps = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    static let flats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]

    /// "C4" for 60. Uses the convention where middle C is C4.
    public static func name(for pitch: Int, preferFlats: Bool = false) -> String {
        "\(pitchClass(pitch, preferFlats: preferFlats))\(octave(of: pitch))"
    }

    public static func pitchClass(_ pitch: Int, preferFlats: Bool = false) -> String {
        let pc = ((pitch % 12) + 12) % 12
        return preferFlats ? flats[pc] : sharps[pc]
    }

    public static func octave(of pitch: Int) -> Int { Int((Double(pitch) / 12).rounded(.down)) - 1 }

    public static func isBlack(_ pitch: Int) -> Bool { [1, 3, 6, 8, 10].contains(((pitch % 12) + 12) % 12) }
}

public enum Mode: String, CaseIterable, Codable, Sendable {
    case major
    case minor

    public var name: String { self == .major ? "Major" : "Minor" }

    /// Semitones of the seven scale degrees above the tonic.
    public var steps: [Int] {
        switch self {
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .minor: [0, 2, 3, 5, 7, 8, 10]   // natural minor
        }
    }
}

public struct MusicalKey: Hashable, Codable, Sendable, CustomStringConvertible {
    /// Pitch class of the tonic, 0 (C) ... 11 (B).
    public var tonic: Int
    public var mode: Mode

    public init(tonic: Int, mode: Mode) {
        self.tonic = ((tonic % 12) + 12) % 12
        self.mode = mode
    }

    public static let cMajor = MusicalKey(tonic: 0, mode: .major)

    /// Flat keys spell their notes with flats.
    public var prefersFlats: Bool {
        switch mode {
        case .major: [5, 10, 3, 8, 1, 6].contains(tonic)          // F B♭ E♭ A♭ D♭ G♭
        case .minor: [2, 7, 0, 5, 10, 3].contains(tonic)          // D G C F B♭ E♭
        }
    }

    public var description: String { "\(NoteName.pitchClass(tonic, preferFlats: prefersFlats)) \(mode.name)" }

    /// The scale's pitch classes.
    public var pitchClasses: [Int] { mode.steps.map { (tonic + $0) % 12 } }

    public func contains(_ pitch: Int) -> Bool { pitchClasses.contains(((pitch % 12) + 12) % 12) }

    /// The diatonic chord on scale degree `degree` (0...6): a triad, or a seventh chord when `seventh` is set,
    /// in root position starting at `octave` (MIDI octave numbering, C4 = 60).
    public func chord(degree: Int, octave: Int, seventh: Bool = false) -> Chord {
        let degree = ((degree % 7) + 7) % 7
        let steps = mode.steps
        func step(_ i: Int) -> Int { steps[i % 7] + (i / 7) * 12 }
        let rootOffset = step(degree)
        let root = (octave + 1) * 12 + tonic + rootOffset
        let toneCount = seventh ? 4 : 3
        let pitches = (0..<toneCount).map { i in root + step(degree + i * 2) - rootOffset }
        return Chord(degree: degree, pitches: pitches, preferFlats: prefersFlats)
    }

    public func chords(octave: Int, seventh: Bool = false) -> [Chord] {
        (0..<7).map { chord(degree: $0, octave: octave, seventh: seventh) }
    }

    /// All 24 major and minor keys, C major first.
    public static let all: [MusicalKey] = Mode.allCases.flatMap { mode in (0..<12).map { MusicalKey(tonic: $0, mode: mode) } }
}

public struct Chord: Hashable, Sendable {
    public var degree: Int
    public var pitches: [Int]
    var preferFlats: Bool

    /// "C", "Dm", "B°", "G7", "Cmaj7", "Bø7".
    public var name: String {
        guard pitches.count >= 3, let root = pitches.first else { return "" }
        let third = pitches[1] - root, fifth = pitches[2] - root
        let rootName = NoteName.pitchClass(root, preferFlats: preferFlats)
        let triad: String
        switch (third, fifth) {
        case (4, 7): triad = ""
        case (3, 7): triad = "m"
        case (3, 6): triad = "°"
        case (4, 8): triad = "+"
        default: triad = "?"
        }
        guard pitches.count >= 4 else { return rootName + triad }
        let seventh = pitches[3] - root
        switch (triad, seventh) {
        case ("", 11): return rootName + "maj7"
        case ("", 10): return rootName + "7"
        case ("m", 10): return rootName + "m7"
        case ("m", 11): return rootName + "m(maj7)"
        case ("°", 10): return rootName + "ø7"
        case ("°", 9): return rootName + "°7"
        default: return rootName + triad + "7"
        }
    }

    /// Roman numeral for the degree: I, ii, iii… (lowercase for minor and diminished chords).
    public var numeral: String {
        let numerals = ["I", "II", "III", "IV", "V", "VI", "VII"]
        guard pitches.count >= 3, let root = pitches.first else { return "" }
        let isMinorish = pitches[1] - root == 3
        let base = numerals[degree % 7]
        let dim = pitches[2] - root == 6 ? "°" : ""
        return (isMinorish ? base.lowercased() : base) + dim
    }
}
