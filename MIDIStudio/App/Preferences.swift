import Foundation
import MIDIStudioCore
import Observation

/// How the Mac keyboard behaves in the editor.
enum InputMode: String, CaseIterable, Identifiable {
    /// The keyboard edits (Delete, arrows, shortcuts). Notes come from the mouse, the on-screen piano and any
    /// connected MIDI keyboard.
    case regular
    /// The letter keys play notes, 1 to 7 play chords, Z/X change octave and C/V velocity.
    case computerKeyboard

    var id: String { rawValue }
    var title: String { self == .regular ? "Regular" : "Keyboard" }
    var symbol: String { self == .regular ? "cursorarrow" : "keyboard" }
    var help: String {
        self == .regular
            ? "Regular mode: edit with the mouse, play the on-screen piano or a MIDI keyboard"
            : "Keyboard mode: play notes and chords with the Mac keyboard"
    }
}

/// Settings kept between launches.
@MainActor
@Observable
final class Preferences {
    @ObservationIgnored let defaults: UserDefaults

    var hasCompletedOnboarding: Bool { didSet { defaults.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") } }
    var inputMode: InputMode { didSet { defaults.set(inputMode.rawValue, forKey: "inputMode") } }
    var grid: GridValue { didSet { defaults.set(grid.rawValue, forKey: "grid") } }
    /// Snap for notes recorded live; `.off` keeps the exact timing.
    var recordQuantize: GridValue { didSet { defaults.set(recordQuantize.rawValue, forKey: "recordQuantize") } }
    var countIn: Bool { didSet { defaults.set(countIn, forKey: "countIn") } }
    /// Click along while playing and recording. A count-in clicks either way.
    var metronome: Bool { didSet { defaults.set(metronome, forKey: "metronome") } }
    var showKeyLabels: Bool { didSet { defaults.set(showKeyLabels, forKey: "showKeyLabels") } }
    /// Number keys play seventh chords instead of triads.
    var seventhChords: Bool { didSet { defaults.set(seventhChords, forKey: "seventhChords") } }
    /// Chords sound this many octaves below the melody keys.
    var chordOctaveOffset: Int { didSet { defaults.set(chordOctaveOffset, forKey: "chordOctaveOffset") } }
    var newTrackInstrument: Instrument { didSet { defaults.set(newTrackInstrument.rawValue, forKey: "newTrackInstrument") } }
    var penShape: PenShape { didSet { defaults.set(penShape.rawValue, forKey: "penShape") } }
    var followPlayhead: Bool { didSet { defaults.set(followPlayhead, forKey: "followPlayhead") } }
    /// Draw the notes of the other tracks faintly behind the selected one. Off, because they look like leftovers of notes
    /// that were moved.
    var showOtherTracks: Bool { didSet { defaults.set(showOtherTracks, forKey: "showOtherTracks") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        hasCompletedOnboarding = defaults.bool(forKey: "hasCompletedOnboarding")
        inputMode = InputMode(rawValue: defaults.string(forKey: "inputMode") ?? "") ?? .regular
        grid = GridValue(rawValue: defaults.string(forKey: "grid") ?? "") ?? .sixteenth
        recordQuantize = GridValue(rawValue: defaults.string(forKey: "recordQuantize") ?? "") ?? .off
        countIn = defaults.object(forKey: "countIn") as? Bool ?? true
        metronome = defaults.bool(forKey: "metronome")
        showKeyLabels = defaults.object(forKey: "showKeyLabels") as? Bool ?? true
        seventhChords = defaults.bool(forKey: "seventhChords")
        chordOctaveOffset = defaults.object(forKey: "chordOctaveOffset") as? Int ?? 1
        newTrackInstrument = Instrument(rawValue: defaults.string(forKey: "newTrackInstrument") ?? "") ?? .grandPiano
        penShape = PenShape(rawValue: defaults.string(forKey: "penShape") ?? "") ?? .note
        followPlayhead = defaults.object(forKey: "followPlayhead") as? Bool ?? true
        showOtherTracks = defaults.bool(forKey: "showOtherTracks")
    }
}
