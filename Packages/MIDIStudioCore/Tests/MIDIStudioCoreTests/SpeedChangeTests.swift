import Foundation
@testable import MIDIStudioCore
import Testing

struct SpeedChangeTests {
    /// A held low note, a chord, a run, and a note after it.
    private func song() -> Song {
        Song(tracks: [Track(name: "A", notes: [
            Note(pitch: 40, start: 0, duration: 1000),
            Note(pitch: 60, start: 1000, duration: 400), Note(pitch: 64, start: 1000, duration: 400),
            Note(pitch: 60, start: 1400, duration: 200), Note(pitch: 62, start: 1600, duration: 400),
            Note(pitch: 62, start: 2000, duration: 100),
        ]), Track(name: "B", notes: [Note(pitch: 50, start: 2000, duration: 100)])])
    }

    private func times(_ song: Song, _ track: Int = 0) -> [[Int]] { song.tracks[track].notes.map { [$0.pitch, $0.start, $0.end] } }
    private func overlaps(_ song: Song) -> Bool {
        Dictionary(grouping: song.tracks[0].notes, by: \.pitch).values.contains { notes in
            let sorted = notes.sorted { $0.start < $1.start }
            return zip(sorted, sorted.dropFirst()).contains { $0.end > $1.start }
        }
    }

    @Test func slowerMakesRoom() {
        var song = song()
        let track = song.tracks[0]
        // The first chord note and the last of the run: everything between them changes too.
        song.changeSpeed(of: [track.notes[1].id, track.notes[4].id], in: track.id, by: SpeedChange(.slower, percent: 25))
        #expect(times(song) == [[40, 0, 1000], [60, 1000, 1500], [64, 1000, 1500], [60, 1500, 1750], [62, 1750, 2250], [62, 2250, 2350]])
        #expect(times(song, 1) == [[50, 2000, 2100]])       // Other tracks stay
        #expect(Set(song.tracks[0].notes.map(\.id)) == Set(track.notes.map(\.id)))
    }

    @Test func fasterLeavesAGap() {
        var song = song()
        let track = song.tracks[0]
        song.changeSpeed(of: Set(track.notes[1...4].map(\.id)), in: track.id, by: SpeedChange(.faster, percent: 50))
        #expect(times(song) == [[40, 0, 1000], [60, 1000, 1200], [64, 1000, 1200], [60, 1200, 1300], [62, 1300, 1500], [62, 2000, 2100]])
    }

    @Test func heldNotesAreCutWhereTheirPitchStartsAgain() {
        var song = Song(tracks: [Track(name: "A", notes: [
            Note(pitch: 60, start: 0, duration: 1500), Note(pitch: 64, start: 1000, duration: 500), Note(pitch: 60, start: 1500, duration: 500),
        ])])
        let track = song.tracks[0]
        song.changeSpeed(of: Set(track.notes[1...].map(\.id)), in: track.id, by: SpeedChange(.faster, percent: 50))
        #expect(times(song) == [[60, 0, 1250], [64, 1000, 1250], [60, 1250, 1500]])
    }

    /// Random tracks without overlaps stay without them, at any percentage.
    @Test func neverOverlaps() {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            var notes: [Note] = []
            for pitch in 60...64 {
                var at = Int.random(in: 0...300, using: &random)
                for _ in 0..<8 {
                    let length = Int.random(in: 40...600, using: &random)
                    notes.append(Note(pitch: pitch, start: at, duration: length))
                    at += length + Int.random(in: 0...200, using: &random)
                }
            }
            var song = Song(tracks: [Track(name: "A", notes: notes)])
            let before = song.tracks[0]
            let ids = Set(before.notes.shuffled().prefix(5).map(\.id))
            let change = Bool.random() ? SpeedChange(.slower, percent: .random(in: 1...400)) : SpeedChange(.faster, percent: .random(in: 1...90))
            song.changeSpeed(of: ids, in: before.id, by: change)
            #expect(!overlaps(song), "\(change)")
            #expect(song.tracks[0].notes.count == before.notes.count && song.tracks[0].notes.allSatisfy { $0.duration >= 1 })
        }
    }

    @Test func colorsAndCommentsMoveAlong() {
        var song = song()
        let track = song.tracks[0]
        song.coloredRanges = [ColoredRange(start: 1000, end: 2000, color: .green, trackID: track.id),
                              ColoredRange(start: 2000, end: 2100, color: .pink, trackID: track.id),
                              ColoredRange(start: 1000, end: 2000, color: .red)]
        song.comments = [SongComment(text: "Later", trackID: track.id, area: NoteArea(start: 2000, end: 2100, low: 60, high: 64))]
        song.changeSpeed(of: Set(track.notes[1...4].map(\.id)), in: track.id, by: SpeedChange(.slower, percent: 50))
        #expect(song.coloredRanges.map { [$0.start, $0.end] } == [[1000, 2500], [2500, 2600], [1000, 2000]])
        #expect(song.comments[0].area?.start == 2500 && song.comments[0].area?.end == 2600)
    }

    @Test func percentagesStayInRange() {
        #expect(SpeedChange(.faster, percent: 100).factor > 0.09)
        #expect(SpeedChange(.slower, percent: 900).factor == 5)
    }
}
