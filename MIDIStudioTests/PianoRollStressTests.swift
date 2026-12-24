import AppKit
@testable import MIDI_Studio
import MIDIStudioCore
import SwiftUI
import Testing

/// The editor with 50,000 notes on one track.
@MainActor @Suite(.serialized) struct PianoRollStressTests {
    private static let song: Song = {
        var song = Song()
        song.tracks = [Track(name: "Big", notes: (0..<50_000).map { Note(pitch: 36 + $0 * 7 % 48, start: $0 * 60, duration: 120, velocity: 30 + $0 % 90) })]
        return song
    }()

    /// CPU milliseconds of one run, printed as a `MEASURE` line.
    @discardableResult
    private func measure(_ name: String, times: Int, _ work: () -> Void) -> Double {
        let start = clock()
        for _ in 0..<times { work() }
        let each = Double(clock() - start) / Double(CLOCKS_PER_SEC) * 1000 / Double(times)
        print("MEASURE \(name): \(each) ms CPU")
        return each
    }

    @Test func drawing() throws {
        let model = makeModel(Self.song)
        let roll = PianoRollView(frame: NSRect(x: 0, y: 0, width: 1200, height: 700))
        roll.model = model
        roll.layoutSubtreeIfNeeded()
        roll.apply(try #require(PianoRollHost.state(of: model)))
        // The middle of the song.
        let visible = NSRect(x: roll.grid.frame.width / 2, y: 500, width: 1144, height: 600)
        let rep = try #require(roll.grid.bitmapImageRepForCachingDisplay(in: visible))
        measure("draw the visible notes", times: 20) { roll.grid.cacheDisplay(in: visible, to: rep) }
        roll.velocityLane.offsetX = visible.minX
        let lane = try #require(roll.velocityLane.bitmapImageRepForCachingDisplay(in: roll.velocityLane.bounds))
        measure("draw the velocity lane", times: 20) { roll.velocityLane.cacheDisplay(in: roll.velocityLane.bounds, to: lane) }

        var state = try #require(PianoRollHost.state(of: model))
        state.isPlaying = true
        var tick = 0
        measure("one playback frame", times: 60) {
            model.playhead = tick
            state = PianoRollHost.state(of: model)!
            state.isPlaying = true
            roll.apply(state)
            tick += 50_000
        }
    }

    @Test func editing() throws {
        let model = makeModel(Self.song)
        measure("add a note", times: 10) { model.addNote(pitch: 60, at: 1_500_000) }
        let preview = ImageRenderer(content: TrackPreview(notes: Self.song.tracks[0].notes, length: Self.song.end, color: .blue).frame(width: 220, height: 32))
        preview.scale = 2
        measure("draw the sidebar preview", times: 3) { _ = preview.cgImage }
    }

    /// The quick search finds every note a full look finds, also ones that began long before.
    @Test func finderMissesNothing() {
        var random = SystemRandomNumberGenerator()
        var finder = NoteFinder()
        for revision in 0..<60 {
            var notes = (0..<300).map { _ in
                Note(pitch: 60, start: .random(in: 0...20_000, using: &random), duration: .random(in: 1...(revision % 3 == 0 ? 15_000 : 200), using: &random))
            }
            if revision % 4 != 0 { notes.sort { $0.start < $1.start } }
            let track = Track(name: "Any", notes: notes)
            for _ in 0..<20 {
                let from = Int.random(in: -500...21_000, using: &random), to = from + Int.random(in: 0...3_000, using: &random)
                let found = finder.positions(in: from...to, of: track, revision: revision)
                #expect(notes.indices.allSatisfy { found.contains($0) || notes[$0].end < from || notes[$0].start > to })
            }
        }
    }

    /// Undo keeps at most about 200 MB of notes, and always the last step.
    @Test func undoHasALimit() {
        let model = makeModel(Self.song)
        for step in 0..<120 { model.addNote(pitch: 30 + step % 60, at: step * 480) }
        #expect(model.undoCount < 90 && model.undoCount > 70)
        let count = model.song!.noteCount
        model.undo()
        #expect(model.song!.noteCount == count - 1)
        // Small songs keep all 200 steps.
        let small = makeModel()
        for step in 0..<250 { small.addNote(pitch: 60, at: step * 480) }
        #expect(small.undoCount == 200)
    }

    /// A key held while undo selects another track, or on a keyboard that's unplugged, doesn't sound forever.
    @Test func heldNotesEnd() {
        let model = makeModel()
        model.addTrack(.strings)
        model.noteOn([60], source: .midi(channel: 60))
        model.undo()
        #expect(model.heldPitches.isEmpty)

        let input = MIDIInput(model: model)
        input.update(sources: [1, 2])
        model.noteOn([60], source: .midi(channel: 60))
        input.update(sources: [1, 2, 3])
        #expect(!model.heldPitches.isEmpty)
        input.update(sources: [1, 3])
        #expect(model.heldPitches.isEmpty)
    }
}
