import CoreMIDI
import Foundation
@testable import MIDI_Studio
import MIDIStudioCore
import Testing

@MainActor
func makeModel(_ song: Song? = nil) -> AppModel {
    let defaults = UserDefaults(suiteName: "MIDIStudioTests-\(UUID().uuidString)")!
    let model = AppModel(preferences: Preferences(defaults: defaults))
    model.audio.engine.mainMixerNode.outputVolume = 0
    model.testOpen(song ?? Song.empty())
    return model
}

@MainActor
struct AppModelTests {
    @Test func addMoveUndoRedo() throws {
        let model = makeModel()
        model.addNote(pitch: 60, at: 130)
        let track = try #require(model.selectedTrack)
        #expect(track.notes.count == 1)
        #expect(track.notes[0].start == 120)      // snapped down to the 1/16 grid
        #expect(track.notes[0].duration == 120)
        #expect(model.isDirty)
        let id = track.notes[0].id
        #expect(model.selectedNotes == [id])

        model.moveNotes([id], byTicks: 480, semitones: 2)
        #expect(model.selectedTrack?.notes[0].pitch == 62)
        #expect(model.undoName == "Move Notes")
        model.undo()
        #expect(model.selectedTrack?.notes[0].pitch == 60)
        model.undo()
        #expect(model.selectedTrack?.notes.isEmpty == true)
        #expect(model.undoName == nil)
        model.redo()
        model.redo()
        #expect(model.selectedTrack?.notes[0].start == 600)
    }

    @Test func copyPasteDuplicateDelete() throws {
        let model = makeModel()
        model.addNote(pitch: 60, at: 0)
        model.selectAll()
        model.copySelection()
        model.playhead = 1920
        model.paste()
        #expect(model.selectedTrack?.notes.map(\.start) == [0, 1920])
        model.duplicateSelection()
        #expect(model.selectedTrack?.notes.map(\.start) == [0, 1920, 2040])
        model.selectAll()
        model.deleteSelectedNotes()
        #expect(model.selectedTrack?.notes.isEmpty == true)
        model.undo()
        #expect(model.selectedTrack?.notes.count == 3)
    }

    @Test func tracksAndInstruments() throws {
        let model = makeModel()
        model.addTrack(.strings)
        #expect(model.song?.tracks.count == 2)
        #expect(model.selectedTrack?.instrument == .strings)
        #expect(model.selectedTrack?.name == "Strings")
        let id = try #require(model.selectedTrackID)
        model.setInstrument(.guitar, for: id)
        #expect(model.selectedTrack?.instrument == .guitar)
        model.renameTrack(id, to: "  Lead  ")
        #expect(model.selectedTrack?.name == "Lead")
        model.toggleMute(id)
        #expect(model.selectedTrack?.isMuted == true)
        #expect(model.undoName == "Rename Track")     // mute is not an edit
        model.deleteTrack(id)
        #expect(model.song?.tracks.count == 1)
        model.deleteTrack(try #require(model.selectedTrackID))
        #expect(model.song?.tracks.count == 1)         // the last track stays
    }

    @Test func coalescedSliderEdits() {
        let model = makeModel()
        for tempo in stride(from: 100.0, through: 140, by: 10) { model.setTempo(tempo) }
        #expect(model.song?.tempo == 140)
        model.undo()
        #expect(model.song?.tempo == 120)
    }

    @Test func computerKeyboardPlaysNotesAndChords() throws {
        let model = makeModel()
        model.preferences.inputMode = .computerKeyboard
        _ = model.computerKeyDown(.note(0), keyCode: 0, isRepeat: false, shift: false)   // A
        #expect(model.heldPitches.keys.sorted() == [60])
        _ = model.computerKeyDown(.chord(0), keyCode: 18, isRepeat: false, shift: false) // 1 = C major
        #expect(model.heldPitches.keys.sorted() == [48, 52, 55, 60])
        #expect(model.activeChords == [0])
        model.computerKeyUp(.note(0), keyCode: 0)
        model.computerKeyUp(.chord(0), keyCode: 18)
        #expect(model.heldPitches.isEmpty)
        _ = model.computerKeyDown(.octaveUp, keyCode: 7, isRepeat: false, shift: false)
        _ = model.computerKeyDown(.note(4), keyCode: 2, isRepeat: false, shift: false)  // D = E5
        #expect(model.heldPitches.keys.sorted() == [76])
        // Shift adds the seventh.
        _ = model.computerKeyDown(.chord(4), keyCode: 23, isRepeat: false, shift: true)
        #expect(model.heldPitches.keys.sorted() == [67, 71, 74, 76, 77])
        model.releaseAllNotes()
        #expect(model.heldPitches.isEmpty)
        _ = model.computerKeyDown(.velocityDown, keyCode: 8, isRepeat: false, shift: false)
        #expect(model.velocity == 80)
    }

    @Test func sharedPitchesStayHeldUntilLastRelease() {
        let model = makeModel()
        model.noteOn([60, 64, 67], source: .screenPiano)
        model.noteOn([60], source: .computerKey(0))
        model.noteOff(source: .screenPiano)
        #expect(model.heldPitches == [60: 1])
        model.noteOff(source: .computerKey(0))
        #expect(model.heldPitches.isEmpty)
    }

    @Test func recordingAddsNotesAsOneStep() async throws {
        let model = makeModel()
        model.preferences.countIn = false
        model.preferences.recordQuantize = .quarter
        model.record()
        #expect(model.isRecording)
        model.noteOn([62], source: .screenPiano)
        try await Task.sleep(for: .milliseconds(300))
        model.noteOff(source: .screenPiano)
        #expect(model.recordedNotes.count == 1)
        model.stop()
        #expect(!model.isRecording && !model.isPlaying)
        let notes = try #require(model.selectedTrack?.notes)
        #expect(notes.count == 1)
        #expect(notes[0].pitch == 62)
        #expect(notes[0].start % 480 == 0)
        #expect(model.undoName == "Record")
    }

    /// A Mac key goes through the same handler the app's key monitor uses, from key-down to a recorded note.
    @Test(arguments: [InputMode.regular, .computerKeyboard])
    func recordsFromTheMacKeyboard(mode: InputMode) async throws {
        let model = makeModel()
        model.preferences.inputMode = mode
        model.preferences.countIn = false
        model.preferences.recordQuantize = .off
        let keys = KeyboardInput(model: model)
        model.record()
        #expect(model.isRecording)
        #expect(keys.handleKeyDown(0, isRepeat: false, modifiers: []))      // A = C4
        #expect(keys.handleKeyDown(18, isRepeat: false, modifiers: []))     // 1 = the C major chord
        try await Task.sleep(for: .milliseconds(300))
        #expect(keys.handleKeyUp(0))
        #expect(keys.handleKeyUp(18))
        #expect(keys.handleKeyDown(49, isRepeat: false, modifiers: []))     // Space stops
        #expect(!model.isRecording && !model.isPlaying)
        let notes = try #require(model.selectedTrack?.notes)
        #expect(notes.map(\.pitch).sorted() == [48, 52, 55, 60])
        #expect(notes.allSatisfy { $0.duration > 0 })
        #expect(model.undoName == "Record")
    }

    @Test func regularModeLeavesLetterKeysAloneWhenNotRecording() {
        let model = makeModel()
        model.preferences.inputMode = .regular
        let keys = KeyboardInput(model: model)
        #expect(!keys.handleKeyDown(0, isRepeat: false, modifiers: []))
        #expect(model.heldPitches.isEmpty)
        // Command-key shortcuts always go to the menus.
        model.preferences.inputMode = .computerKeyboard
        #expect(!keys.handleKeyDown(0, isRepeat: false, modifiers: .command))
    }

    @Test func metronomeSwitchFollowsWhileRecording() {
        let model = makeModel()
        model.preferences.countIn = false
        model.preferences.metronome = false
        model.record()
        #expect(model.isRecording)
        #expect(!model.audio.isMetronomeOn)
        model.toggleMetronome()
        #expect(model.audio.isMetronomeOn)
        model.toggleMetronome()
        #expect(!model.audio.isMetronomeOn)
        model.stop()
        #expect(!model.audio.isMetronomeOn && !model.isPlaying)
    }

    @Test func midiDecoding() {
        #expect(MIDIInput.decode(word: 0x2091_3C64) == [.init(channel: 1, pitch: 60, velocity: 100)])
        #expect(MIDIInput.decode(word: 0x2080_3C40) == [.init(channel: 0, pitch: 60, velocity: 0)])
        #expect(MIDIInput.decode(word: 0x2090_3C00) == [.init(channel: 0, pitch: 60, velocity: 0)])
        #expect(MIDIInput.decode(word: 0x20B0_0740).isEmpty)
    }

    /// CoreMIDI calls these on its own threads. Up to 1.7.0 that stopped the app at the first note from a MIDI device.
    /// Calls the blocks directly: a real MIDI source would also reach the owner's open apps.
    @Test(.timeLimit(.minutes(1))) func midiArrivesOnAnotherThread() async {
        let messages = await withCheckedContinuation { done in
            let receive = MIDIInput.receiver { done.resume(returning: $0) }
            Thread.detachNewThread {
                var list = MIDIEventList()
                let packet = MIDIEventListInit(&list, ._1_0)
                let words: [UInt32] = [0x2091_3C64, 0x2081_3C00]
                _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, words.count, words)
                receive(&list, nil)
            }
        }
        #expect(messages == [.init(channel: 1, pitch: 60, velocity: 100), .init(channel: 1, pitch: 60, velocity: 0)])

        await withCheckedContinuation { done in
            let notify = MIDIInput.setupObserver { done.resume() }
            Thread.detachNewThread {
                var change = MIDINotification(messageID: .msgSetupChanged, messageSize: 8)
                notify(&change)
            }
        }
    }

    /// The playhead sits at its time under any scroll position, hides when scrolled away, and lets clicks through.
    @Test func playheadPosition() throws {
        let model = makeModel(demoSong())
        let song = try #require(model.song)
        func state(_ tick: Int) -> RollState {
            RollState(song: song, revision: 1, selectedTrackIndex: 0, selectedNotes: [], grid: .sixteenth, zoom: 1, playhead: tick,
                      isPlaying: false, followPlayhead: false, showsOtherTracks: false, recordedNotes: [], heldPitches: [], length: model.editorLength)
        }
        let roll = PianoRollView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        roll.layoutSubtreeIfNeeded()
        roll.apply(state(song.ticksPerQuarter * 2))
        roll.scrollView.contentView.scroll(to: NSPoint(x: 100, y: 0))
        roll.apply(state(song.ticksPerQuarter * 2 + 1))
        roll.apply(state(song.ticksPerQuarter * 2))
        #expect(!roll.playhead.isHidden && abs(roll.playhead.frame.midX - (56 + 192 - 100)) < 0.01)
        #expect(roll.playhead.frame.height == 500)
        #expect(roll.playhead.hitTest(NSPoint(x: roll.playhead.frame.midX, y: 10)) == nil)
        roll.apply(state(0))
        #expect(roll.playhead.isHidden)
    }

    /// The left keys light up for what's heard at the playhead, in track colors, and only while the song plays.
    @Test func keysShowWhatIsPlaying() throws {
        let model = makeModel(demoSong())
        var state = try #require(PianoRollHost.state(of: model))
        state.playhead = 0
        let roll = PianoRollView(frame: NSRect(x: 0, y: 0, width: 800, height: 900))
        roll.layoutSubtreeIfNeeded()
        roll.apply(state)
        #expect(roll.keys.playing.isEmpty)
        state.isPlaying = true
        roll.apply(state)
        let blue = Palette.color(.blue), orange = Palette.color(.orange), green = Palette.color(.green)
        #expect(roll.keys.playing == [69: blue, 57: orange, 60: orange, 64: orange, 45: green])
        state.song.tracks[1].isMuted = true
        roll.apply(state)
        #expect(roll.keys.playing == [69: blue, 45: green])
        state.isPlaying = false
        roll.apply(state)
        #expect(roll.keys.playing.isEmpty)
    }

    /// The side keys play what's drawn: black keys where they are black, and the white key beside them to the right.
    @Test func sideKeysMatchTheirDrawing() throws {
        let model = makeModel(demoSong())
        let keys = KeysView(frame: NSRect(x: 0, y: 0, width: RollMetrics.keysWidth, height: 400))
        let state = try #require(PianoRollHost.state(of: model))
        keys.state = state
        keys.offsetY = RollMetrics.y(72, state)
        let cSharp = RollMetrics.y(61, state) - keys.offsetY, row = state.rowHeight
        #expect(keys.pitch(at: NSPoint(x: 10, y: cSharp + row / 2)) == 61)
        #expect(keys.pitch(at: NSPoint(x: 50, y: cSharp + 1)) == 62)
        #expect(keys.pitch(at: NSPoint(x: 50, y: cSharp + row - 1)) == 60)
        #expect(keys.pitch(at: NSPoint(x: 50, y: cSharp + row + 2)) == 60)
    }

    /// Only the selected track's notes are drawn, unless the View menu's option is on; muted tracks never are.
    @Test func otherTracksAreHidden() throws {
        func image(_ show: Bool, muted: Bool = false, alone: Bool = false) throws -> Data {
            var song = demoSong()
            song.assignTrackColors()
            if muted { song.tracks[1].isMuted = true; song.tracks[2].isMuted = true }
            if alone { song.tracks.removeLast(2) }
            let model = makeModel(song)
            #expect(!model.preferences.showOtherTracks)
            model.preferences.showOtherTracks = show
            let grid = NoteGridView(frame: NSRect(x: 0, y: 0, width: 800, height: RollMetrics.rowHeight * 128))
            grid.state = PianoRollHost.state(of: model)
            let rep = try #require(grid.bitmapImageRepForCachingDisplay(in: grid.bounds))
            grid.cacheDisplay(in: grid.bounds, to: rep)
            return try #require(rep.tiffRepresentation)
        }
        let alone = try image(false, alone: true)
        #expect(try image(false) == alone)
        #expect(try image(true) != alone)
        #expect(try image(true, muted: true) == alone)
    }

    @Test func rollGeometry() throws {
        let model = makeModel()
        let state = try #require(PianoRollHost.state(of: model))
        #expect(RollMetrics.x(480, state) == 96)
        #expect(RollMetrics.tick(96, state) == 480)
        #expect(RollMetrics.pitch(RollMetrics.y(60, state) + 1, state) == 60)
        #expect(RollMetrics.drawnStep(state) == 120)
        model.zoom = 0.125
        let zoomed = try #require(PianoRollHost.state(of: model))
        #expect(RollMetrics.x(RollMetrics.drawnStep(zoomed), zoomed) >= 10)
    }
}
