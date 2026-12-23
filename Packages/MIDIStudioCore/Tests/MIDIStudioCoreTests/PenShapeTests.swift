@testable import MIDIStudioCore
import Testing

struct PenShapeTests {
    @Test func chordsFitTheKey() {
        let c = MusicalKey.cMajor
        #expect(PenShape.note.pitches(from: 61, in: c) == [61])
        #expect(PenShape.chord.pitches(from: 60, in: c) == [60, 64, 67])
        #expect(PenShape.chord.pitches(from: 62, in: c) == [62, 65, 69])
        #expect(PenShape.seventh.pitches(from: 67, in: c) == [67, 71, 74, 77])
        #expect(PenShape.chord.pitches(from: 61, in: c) == [60, 64, 67])        // C♯ isn't in C major
        #expect(PenShape.chord.pitches(from: 125, in: c) == [125])
        for key in MusicalKey.all {
            for shape in [PenShape.chord, .seventh] {
                for pitch in 0...127 {
                    let pitches = shape.pitches(from: pitch, in: key)
                    #expect(!pitches.isEmpty && pitches.allSatisfy { (0...127).contains($0) && key.contains($0) }, "\(key) \(pitch)")
                }
            }
        }
    }

    private func draw(_ shape: PenShape = .note, _ pitch: Int = 60, at tick: Int, to dragged: Int? = nil, over notes: [Note] = [],
                      instrument: Instrument = .grandPiano) -> [[Int]] {
        let song = Song(tracks: [Track(name: "A", instrument: instrument, notes: notes)])
        return song.penNotes(shape, pitch: pitch, at: tick, draggedTo: dragged, length: 480, velocity: 90, grid: .sixteenth, in: song.tracks[0].id)
            .map { [$0.pitch, $0.start, $0.end] }
    }

    @Test func lengthFollowsTheDrag() {
        #expect(draw(at: 130) == [[60, 120, 600]])
        #expect(draw(at: 130, to: 200) == [[60, 120, 600]])
        #expect(draw(at: 130, to: 1000) == [[60, 120, 1080]])
        #expect(draw(.chord, at: 0, to: 1919) == [[60, 0, 1920], [64, 0, 1920], [67, 0, 1920]])
    }

    @Test func neverOverlapsTheSamePitch() {
        #expect(draw(at: 0, over: [Note(pitch: 60, start: 240, duration: 100)]) == [[60, 0, 240]])
        // E already sounds, so the chord leaves it alone.
        #expect(draw(.chord, at: 120, over: [Note(pitch: 64, start: 0, duration: 480)]) == [[60, 120, 600], [67, 120, 600]])
        // A note that ends inside the step clicked.
        #expect(draw(at: 200, over: [Note(pitch: 60, start: 0, duration: 150)]) == [[60, 150, 630]])
    }

    @Test func drumsGetSingleHits() { #expect(draw(.chord, 38, at: 0, instrument: .drumKit) == [[38, 0, 480]]) }
}
