@preconcurrency import AVFoundation
import Foundation
@testable import MIDIStudioCore
import Testing

func sampleSong() -> Song {
    var song = Song(ticksPerQuarter: 480, tempo: 96, timeSignature: TimeSignature(3, 4), key: MusicalKey(tonic: 9, mode: .minor))
    song.tracks = [
        Track(name: "Melody", instrument: .synthLead, notes: [
            Note(pitch: 69, start: 0, duration: 480, velocity: 90),
            Note(pitch: 72, start: 480, duration: 240, velocity: 100),
            Note(pitch: 76, start: 720, duration: 720, velocity: 110)
        ], volume: 0.5),
        Track(name: "Chords", instrument: .strings, notes: [
            Note(pitch: 57, start: 0, duration: 1440), Note(pitch: 60, start: 0, duration: 1440), Note(pitch: 64, start: 0, duration: 1440)
        ]),
        Track(name: "Beat", instrument: .drumKit, notes: [Note(pitch: 36, start: 0, duration: 120), Note(pitch: 38, start: 480, duration: 120)])
    ]
    return song
}

struct MIDIFileTests {
    @Test func roundTripKeepsEverything() throws {
        let song = sampleSong()
        let read = try MIDIFile.read(MIDIFile.write(song))
        #expect(read.ticksPerQuarter == 480)
        #expect(abs(read.tempo - 96) < 0.01)
        #expect(read.timeSignature == TimeSignature(3, 4))
        #expect(read.key == MusicalKey(tonic: 9, mode: .minor))
        #expect(read.tracks.map(\.name) == ["Melody", "Chords", "Beat"])
        #expect(read.tracks.map(\.instrument) == [.synthLead, .strings, .drumKit])
        #expect(abs(read.tracks[0].volume - 0.5) < 0.01)
        for (a, b) in zip(read.tracks, song.tracks) {
            #expect(a.notes.map { [$0.pitch, $0.start, $0.duration, $0.velocity] }
                    == b.notes.sorted { ($0.start, $0.pitch) < ($1.start, $1.pitch) }.map { [$0.pitch, $0.start, $0.duration, $0.velocity] })
        }
    }

    @Test func formatZeroSplitsChannelsAndHandlesRunningStatus() throws {
        // Format 0, one track, 96 ticks per quarter. Channel 1 piano with running status, channel 10 drums,
        // note-on with velocity 0 as note-off.
        var track: [UInt8] = [
            0x00, 0xFF, 0x03, 0x04] + Array("Song".utf8) + [
            0x00, 0xC0, 0x00,
            0x00, 0x90, 60, 100,
            0x00, 64, 90,            // running status
            0x60, 60, 0,             // note-off by velocity 0, 96 ticks later
            0x00, 64, 0,
            0x00, 0x99, 36, 120,
            0x30, 0x89, 36, 0,
            0x00, 0xFF, 0x2F, 0x00]
        let header: [UInt8] = Array("MThd".utf8) + [0, 0, 0, 6, 0, 0, 0, 1, 0, 96]
        let chunk: [UInt8] = Array("MTrk".utf8) + [0, 0, 0, UInt8(track.count)]
        track = header + chunk + track
        let song = try MIDIFile.read(Data(track))
        #expect(song.ticksPerQuarter == 96)
        #expect(song.tracks.count == 2)
        #expect(song.tracks[0].notes.map(\.pitch) == [60, 64])
        #expect(song.tracks[0].notes.allSatisfy { $0.duration == 96 })
        #expect(song.tracks[0].name == "Song (Ch 1)")
        #expect(song.tracks[1].instrument == .drumKit)
        #expect(song.tracks[1].notes.first?.duration == 48)
    }

    @Test func rejectsOtherFiles() {
        #expect(throws: MIDIFileError.notMIDI) { try MIDIFile.read(Data("hello world, not midi".utf8)) }
        let empty = MIDIFile.write(Song(tracks: [Track(name: "Empty")]))
        #expect(throws: MIDIFileError.noNotes) { try MIDIFile.read(empty) }
    }

    @Test func variableLengthQuantities() {
        #expect(MIDIFile.variableLength(0) == [0x00])
        #expect(MIDIFile.variableLength(0x7F) == [0x7F])
        #expect(MIDIFile.variableLength(0x80) == [0x81, 0x00])
        #expect(MIDIFile.variableLength(0x3FFF) == [0xFF, 0x7F])
        #expect(MIDIFile.variableLength(0x0FFFFFFF) == [0xFF, 0xFF, 0xFF, 0x7F])
    }

    @Test func keySignatures() {
        #expect(MIDIFile.sharps(for: .cMajor) == 0)
        #expect(MIDIFile.sharps(for: MusicalKey(tonic: 7, mode: .major)) == 1)
        #expect(MIDIFile.sharps(for: MusicalKey(tonic: 5, mode: .major)) == -1)
        #expect(MIDIFile.sharps(for: MusicalKey(tonic: 4, mode: .minor)) == 1)
        #expect(MIDIFile.sharps(for: MusicalKey(tonic: 2, mode: .minor)) == -1)
        #expect(MIDIFile.sharps(for: MusicalKey(tonic: 6, mode: .major)) == -6)
        #expect(MIDIFile.sharps(for: MusicalKey(tonic: 11, mode: .major)) == 5)
    }

    @Test func metronomeAndOffset() throws {
        var song = sampleSong()
        song.tracks = [song.tracks[0]]
        let data = MIDIFile.write(song, options: MIDIWriteOptions(metronomeLength: song.ticksPerBar * 2, tickOffset: 480))
        let read = try MIDIFile.read(data)
        #expect(read.tracks.count == 2)
        #expect(read.tracks[0].notes.first?.start == 480)
        // 2 bars of 3/4: six clicks, the first of each bar accented.
        #expect(read.tracks[1].notes.map(\.pitch) == [76, 77, 77, 76, 77, 77])
    }

    @Test func countInGetsItsOwnClickTrack() throws {
        var song = sampleSong()
        song.tracks = [song.tracks[0]]
        let options = MIDIWriteOptions(metronomeLength: song.ticksPerBar * 2, tickOffset: song.ticksPerBar, separateCountIn: true)
        #expect(options.clickTrackCount == 2)
        let read = try MIDIFile.read(MIDIFile.write(song, options: options))
        #expect(read.tracks.count == 3)
        #expect(read.tracks[1].notes.map(\.pitch) == [76, 77, 77])
        #expect(read.tracks[2].notes.map(\.pitch) == [76, 77, 77])
        #expect(read.tracks[2].notes.first?.start == song.ticksPerBar)
        #expect(MIDIWriteOptions(metronomeLength: 960, separateCountIn: true).clickTrackCount == 1)
    }

    @Test func channelsSkipDrumChannel() {
        var song = Song.empty()
        for _ in 0..<12 { song.addTrack() }
        song.tracks.insert(Track(name: "Drums", instrument: .drumKit), at: 3)
        let channels = MIDIFile.channels(for: song)
        #expect(channels[3] == 9)
        #expect(channels.enumerated().filter { $0.offset != 3 }.allSatisfy { $0.element != 9 })
        #expect(channels[10] == 10)
    }
}

struct TheoryTests {
    @Test func cMajorChords() {
        let chords = MusicalKey.cMajor.chords(octave: 3)
        #expect(chords.map(\.name) == ["C", "Dm", "Em", "F", "G", "Am", "B°"])
        #expect(chords.map(\.numeral) == ["I", "ii", "iii", "IV", "V", "vi", "vii°"])
        #expect(chords[0].pitches == [48, 52, 55])
        #expect(chords[6].pitches == [59, 62, 65])
        let sevenths = MusicalKey.cMajor.chords(octave: 3, seventh: true)
        #expect(sevenths.map(\.name) == ["Cmaj7", "Dm7", "Em7", "Fmaj7", "G7", "Am7", "Bø7"])
    }

    @Test func minorAndFlatKeys() {
        let aMinor = MusicalKey(tonic: 9, mode: .minor).chords(octave: 3)
        #expect(aMinor.map(\.name) == ["Am", "B°", "C", "Dm", "Em", "F", "G"])
        #expect(aMinor[0].pitches == [57, 60, 64])
        let bFlat = MusicalKey(tonic: 10, mode: .major)
        #expect(bFlat.description == "B♭ Major")
        #expect(bFlat.chords(octave: 3).map(\.name) == ["B♭", "Cm", "Dm", "E♭", "F", "Gm", "A°"])
        #expect(MusicalKey.all.count == 24)
    }

    @Test func noteNames() {
        #expect(NoteName.name(for: 60) == "C4")
        #expect(NoteName.name(for: 61) == "C♯4")
        #expect(NoteName.name(for: 61, preferFlats: true) == "D♭4")
        #expect(NoteName.name(for: 21) == "A0")
        #expect(NoteName.name(for: 0) == "C-1")
        #expect(NoteName.isBlack(61) && !NoteName.isBlack(60))
    }
}

struct KeyboardTests {
    @Test func musicalTypingLayout() {
        #expect(KeyboardLayout.action(forKeyCode: 0) == .note(0))   // A = C
        #expect(KeyboardLayout.action(forKeyCode: 13) == .note(1))  // W = C♯
        #expect(KeyboardLayout.action(forKeyCode: 40) == .note(12)) // K = C an octave up
        #expect(KeyboardLayout.action(forKeyCode: 6) == .octaveDown)
        #expect(KeyboardLayout.action(forKeyCode: 7) == .octaveUp)
        #expect(KeyboardLayout.action(forKeyCode: 18) == .chord(0))
        #expect(KeyboardLayout.action(forKeyCode: 26) == .chord(6))
        #expect(KeyboardLayout.action(forKeyCode: 15) == nil)       // R is free
        #expect(KeyboardLayout.label(forNoteOffset: 9) == "H")
        // Every note offset 0...17 has exactly one key.
        for offset in 0...17 { #expect(KeyboardLayout.keys.filter { $0.action == .note(offset) }.count == 1) }
        #expect(Set(KeyboardLayout.keys.map(\.code)).count == KeyboardLayout.keys.count)
    }

    @Test func velocitySteps() {
        #expect(KeyboardLayout.velocity(after: 100, up: true) == 115)
        #expect(KeyboardLayout.velocity(after: 100, up: false) == 80)
        #expect(KeyboardLayout.velocity(after: 127, up: true) == 127)
        #expect(KeyboardLayout.velocity(after: 20, up: false) == 20)
        #expect(KeyboardLayout.velocity(after: 90, up: true) == 100)
    }
}

struct EditingTests {
    @Test func moveClampsToRange() {
        var song = sampleSong()
        let track = song.tracks[0]
        let ids = Set(track.notes.map(\.id))
        song.moveNotes(ids, in: track.id, byTicks: -10_000, semitones: 100)
        let notes = song.tracks[0].notes
        #expect(notes.map(\.start).min() == 0)
        #expect(notes.map(\.pitch).max() == 127)
        #expect(notes.map(\.pitch) == [120, 123, 127])
    }

    @Test func quantizeAndResize() {
        var song = Song.empty()
        let id = song.tracks[0].id
        let a = Note(pitch: 60, start: 130, duration: 200), b = Note(pitch: 62, start: 590, duration: 50)
        song.addNotes([a, b], to: id)
        song.quantize([a.id, b.id], in: id, to: .quarter)
        #expect(song.tracks[0].notes.map(\.start) == [0, 480])
        song.quantize([a.id], in: id, to: .eighth, lengths: true)
        #expect(song.notes([a.id], in: id).first?.duration == 240)
        song.resizeNotes([b.id], in: id, byTicks: -1000)
        #expect(song.notes([b.id], in: id).first?.duration == 1)
        var half = Song.empty()
        let c = Note(pitch: 60, start: 100, duration: 10)
        half.addNote(c, to: half.tracks[0].id)
        half.quantize([c.id], in: half.tracks[0].id, to: .quarter, strength: 0.5)
        #expect(half.tracks[0].notes[0].start == 50)
    }

    @Test func pasteMakesNewNotes() {
        let notes = [Note(pitch: 60, start: 960, duration: 10), Note(pitch: 64, start: 1200, duration: 10)]
        let pasted = Song.pasted(notes, at: 100)
        #expect(pasted.map(\.start) == [100, 340])
        #expect(Set(pasted.map(\.id)).isDisjoint(with: notes.map(\.id)))
    }

    @Test func tracksAndAudibility() {
        var song = Song.empty()
        let second = song.addTrack()
        #expect(song.tracks.map(\.name) == ["Piano", "Piano 2"])
        let copy = song.duplicateTrack(second)
        #expect(song.tracks.count == 3 && song.tracks[2].id == copy)
        song.tracks[1].isSolo = true
        #expect(song.isAudible(song.tracks[1]) && !song.isAudible(song.tracks[0]))
        song.tracks[1].isSolo = false
        song.tracks[0].isMuted = true
        #expect(!song.isAudible(song.tracks[0]) && song.isAudible(song.tracks[2]))
        song.removeTrack(second)
        #expect(song.tracks.count == 2)
    }

    @Test func gridAndTime() {
        let song = Song(tempo: 120, timeSignature: TimeSignature(6, 8))
        #expect(song.ticksPerBeat == 240)
        #expect(song.ticksPerBar == 1440)
        #expect(GridValue.eighthTriplet.ticks(in: song) == 160)
        #expect(song.snap(130, to: .quarter) == 0)
        #expect(song.snap(250, to: .quarter) == 480)
        #expect(song.snapDown(479, to: .quarter) == 0)
        #expect(song.seconds(forTicks: 960) == 1)
        #expect(song.ticks(forSeconds: 0.5) == 480)
        #expect(Instrument.closest(toProgram: 33) == .guitar)
        #expect(Instrument.closest(toProgram: 41) == .strings)
        #expect(Instrument.closest(toProgram: 5) == .electricPiano)
    }
}

struct AudioTests {
    @Test func soundBankIsBuiltIn() { #expect(SoundBank.isAvailable) }

    @Test(arguments: AudioFormat.allCases) func rendersAudibleFile(format: AudioFormat) throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "midi-edit-test.\(format.fileExtension)")
        var reports = 0
        try AudioRenderer.render(sampleSong(), to: url, format: format) { _ in reports += 1; return true }
        #expect(reports > 10)
        let file = try AVAudioFile(forReading: url)
        // 1440 ticks at 96 BPM = 1.875 s, plus the 2.5 s tail.
        let seconds = Double(file.length) / file.fileFormat.sampleRate
        #expect(abs(seconds - 4.375) < 0.1)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        let peak = samples.map(abs).max() ?? 0
        #expect(peak > 0.05)
        #expect(peak <= 1.0)
    }

    @Test func mutedSongCannotRender() {
        var song = sampleSong()
        for i in song.tracks.indices { song.tracks[i].isMuted = true }
        let url = FileManager.default.temporaryDirectory.appending(path: "muted.wav")
        #expect(throws: AudioRenderError.self) { try AudioRenderer.render(song, to: url, format: .wav) }
    }

    @Test func cancelStopsRendering() {
        let url = FileManager.default.temporaryDirectory.appending(path: "cancel.wav")
        #expect(throws: AudioRenderError.self) { try AudioRenderer.render(sampleSong(), to: url, format: .wav) { $0 < 0.3 } }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @MainActor @Test func playbackRoutesEveryTrack() throws {
        let engine = PlaybackEngine()
        let song = sampleSong()
        engine.engine.mainMixerNode.outputVolume = 0   // silent during tests
        try engine.play(song, from: 0, metronome: true, countIn: song.ticksPerBar)
        #expect(engine.routedTrackCount == song.tracks.count)
        let tick = try #require(engine.currentTick)
        #expect(tick <= -song.ticksPerBar + 100)
        engine.stop()
        #expect(engine.currentTick == nil)
    }
}
