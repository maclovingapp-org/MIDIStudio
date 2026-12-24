import Foundation

/// One note. Times are in ticks of the song's `ticksPerQuarter`.
public struct Note: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    /// MIDI note number, 0...127. Middle C (C4) is 60.
    public var pitch: Int
    public var start: Int
    public var duration: Int
    /// 1...127.
    public var velocity: Int
    /// A color of its own, as a reminder. Nil shows the track's color.
    public var color: TrackColor?

    public init(id: UUID = UUID(), pitch: Int, start: Int, duration: Int, velocity: Int = 100, color: TrackColor? = nil) {
        self.id = id
        self.pitch = pitch.clamped(to: 0...127)
        self.start = max(0, start)
        self.duration = max(1, duration)
        self.velocity = velocity.clamped(to: 1...127)
        self.color = color
    }

    public var end: Int { start + duration }

    /// The same note with a new identity, moved if asked.
    public func copy(byTicks ticks: Int = 0, semitones: Int = 0) -> Note {
        Note(pitch: pitch + semitones, start: start + ticks, duration: duration, velocity: velocity, color: color)
    }
}

/// The sounds MIDI Studio plays, from Apple's built-in General MIDI sound bank. The first five are the ones offered
/// for new tracks; the drum kit is kept for drum parts in imported files (MIDI channel 10).
public enum Instrument: String, CaseIterable, Codable, Sendable, Identifiable {
    case grandPiano
    case electricPiano
    case strings
    case guitar
    case synthLead
    case drumKit

    public var id: String { rawValue }

    /// The five melodic instruments offered in the instrument menus.
    public static let melodic: [Instrument] = [.grandPiano, .electricPiano, .strings, .guitar, .synthLead]

    public var name: String {
        switch self {
        case .grandPiano: "Grand Piano"
        case .electricPiano: "Electric Piano"
        case .strings: "Strings"
        case .guitar: "Acoustic Guitar"
        case .synthLead: "Synth Lead"
        case .drumKit: "Drum Kit"
        }
    }

    public var symbol: String {
        switch self {
        case .grandPiano: "pianokeys"
        case .electricPiano: "pianokeys.inverse"
        case .strings: "music.quarternote.3"
        case .guitar: "guitars"
        case .synthLead: "waveform"
        case .drumKit: "circle.circle"
        }
    }

    /// General MIDI program number (0-based).
    public var program: Int {
        switch self {
        case .grandPiano: 0      // Acoustic Grand Piano
        case .electricPiano: 4  // Electric Piano 1
        case .strings: 48       // String Ensemble 1
        case .guitar: 25        // Acoustic Guitar (steel)
        case .synthLead: 81     // Lead 2 (sawtooth)
        case .drumKit: 0        // Standard kit, on the percussion bank
        }
    }

    public var isDrums: Bool { self == .drumKit }

    /// The closest of MIDI Studio's instruments for a General MIDI program found in an imported file.
    public static func closest(toProgram program: Int) -> Instrument {
        switch program {
        case 0...3, 6...7: .grandPiano
        case 4...5, 8...23: .electricPiano   // electric pianos, chromatic percussion, organs
        case 24...39: .guitar                 // guitars and basses
        case 40...55, 56...79: .strings       // strings, ensembles, brass, reeds, pipes
        case 80...103: .synthLead            // synth leads and pads
        default: .grandPiano
        }
    }
}

public struct Track: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var instrument: Instrument
    public var notes: [Note]
    public var isMuted: Bool
    public var isSolo: Bool
    /// 0...1, written as MIDI volume (CC 7).
    public var volume: Double
    /// Nil until the song gives it one (`assignTrackColors`).
    public var color: TrackColor?

    public init(id: UUID = UUID(), name: String, instrument: Instrument = .grandPiano, notes: [Note] = [],
                isMuted: Bool = false, isSolo: Bool = false, volume: Double = 0.8, color: TrackColor? = nil) {
        self.id = id
        self.name = name
        self.instrument = instrument
        self.notes = notes
        self.isMuted = isMuted
        self.isSolo = isSolo
        self.volume = volume.clamped(to: 0...1)
        self.color = color
    }

    public var end: Int {
        // Read 60 times a second during playback, so without making an array.
        notes.withUnsafeBufferPointer { notes in
            var end = 0
            for i in notes.indices { end = max(end, notes[i].start + notes[i].duration) }
            return end
        }
    }
}

public struct TimeSignature: Hashable, Codable, Sendable, CustomStringConvertible {
    public var beats: Int
    /// The note value of one beat: 2, 4, 8 or 16.
    public var unit: Int

    public init(_ beats: Int, _ unit: Int) {
        self.beats = beats.clamped(to: 1...32)
        self.unit = [1, 2, 4, 8, 16, 32].contains(unit) ? unit : 4
    }

    public static let common = TimeSignature(4, 4)
    public static let presets: [TimeSignature] = [.init(2, 4), .init(3, 4), .common, .init(5, 4), .init(6, 8), .init(7, 8),
                                                  .init(12, 8)]
    public var description: String { "\(beats)/\(unit)" }
}

public struct Song: Hashable, Codable, Sendable {
    public var ticksPerQuarter: Int
    /// Quarter notes per minute.
    public var tempo: Double
    public var timeSignature: TimeSignature
    public var key: MusicalKey
    public var tracks: [Track]
    /// The song lasts at least until this tick, in silence after its last note.
    public var minimumEnd = 0
    /// Stretches of time with a color of their own.
    public var coloredRanges: [ColoredRange] = []
    /// Notes to self.
    public var comments: [SongComment] = []

    public init(ticksPerQuarter: Int = 480, tempo: Double = 120, timeSignature: TimeSignature = .common,
                key: MusicalKey = .cMajor, tracks: [Track] = []) {
        self.ticksPerQuarter = max(24, ticksPerQuarter)
        self.tempo = tempo.clamped(to: Song.tempoRange)
        self.timeSignature = timeSignature
        self.key = key
        self.tracks = tracks
    }

    public static let tempoRange: ClosedRange<Double> = 20...300

    /// A new song with one empty piano track.
    public static func empty() -> Song {
        Song(tracks: [Track(name: "Piano", instrument: .grandPiano)])
    }

    /// Ticks in one bar.
    public var ticksPerBar: Int { ticksPerBeat * timeSignature.beats }
    /// Ticks in one beat of the time signature (an eighth in 6/8).
    public var ticksPerBeat: Int { ticksPerQuarter * 4 / timeSignature.unit }

    /// The tick after the last note, or after the silence added behind it.
    public var end: Int { max(tracks.map(\.end).max() ?? 0, minimumEnd) }

    public var noteCount: Int { tracks.reduce(0) { $0 + $1.notes.count } }

    public func seconds(forTicks ticks: Int) -> Double {
        Double(ticks) / Double(ticksPerQuarter) * 60 / tempo
    }

    public func ticks(forSeconds seconds: Double) -> Int {
        Int((seconds * tempo / 60 * Double(ticksPerQuarter)).rounded())
    }

    /// The pitches heard at `tick`, each with the position of the track that plays it. Muted tracks don't count. When
    /// several tracks play the same pitch, `preferred` wins, then the first one. `candidates` narrows down which notes of a
    /// track to look at.
    public func soundingPitches(at tick: Int, preferring preferred: Int? = nil,
                                candidates: (Track) -> Range<Int> = { $0.notes.indices }) -> [Int: Int] {
        var pitches: [Int: Int] = [:]
        for (index, track) in tracks.enumerated() where isAudible(track) {
            let range = candidates(track)
            track.notes.withUnsafeBufferPointer { notes in
                for i in range where notes[i].start <= tick && tick < notes[i].start + notes[i].duration {
                    if pitches[notes[i].pitch] == nil || index == preferred { pitches[notes[i].pitch] = index }
                }
            }
        }
        return pitches
    }

    /// Whether a track is heard, taking mute and solo into account.
    public func isAudible(_ track: Track) -> Bool {
        if tracks.contains(where: \.isSolo) { return track.isSolo }
        return !track.isMuted
    }

    public func trackIndex(_ id: Track.ID?) -> Int? {
        guard let id else { return nil }
        return tracks.firstIndex { $0.id == id }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
