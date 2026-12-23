import Foundation
@testable import MIDIStudioCore
import Testing

struct TimeEditingTests {
    private let bar = 1920

    private func song() -> Song {
        Song(tracks: [Track(name: "A", notes: [
            Note(pitch: 60, start: 0, duration: 1920), Note(pitch: 62, start: 1920, duration: 3840), Note(pitch: 64, start: 5760, duration: 1920),
        ]), Track(name: "B", notes: [Note(pitch: 50, start: 1920, duration: 480)])])
    }
    private func times(_ song: Song, _ track: Int = 0) -> [[Int]] { song.tracks[track].notes.map { [$0.pitch, $0.start, $0.end] } }

    @Test func secondsBecomeFullBars() {
        #expect(song().bars(closestTo: 60) == 30)       // 120 BPM, 4/4
        var other = song()
        other.tempo = 97
        #expect(other.bars(closestTo: 60) == 24)        // 24.25
        #expect(other.bars(closestTo: 0.1) == 1)
    }

    @Test func addingBeforeMovesOnlyTheTrack() {
        var song = song()
        let a = song.tracks[0].id
        song.coloredRanges = [ColoredRange(start: 0, end: bar, color: .green, trackID: a), ColoredRange(start: 0, end: bar, color: .red)]
        song.addBars(2, .before, of: a)
        #expect(times(song).map { $0[1] } == [3840, 5760, 9600])
        #expect(times(song, 1) == [[50, 1920, 2400]])
        #expect(song.coloredRanges.map(\.start) == [3840, 0] && song.minimumEnd == 0)
    }

    @Test func silenceAfterIsPartOfTheSong() throws {
        var song = song()
        let a = song.tracks[0].id
        song.addBars(4, .after, of: a)
        #expect(song.end == 8 * bar && song.barCount == 8 && times(song) == times(self.song()))
        song.addBars(1, .after, of: a)
        #expect(song.end == 9 * bar)
        #expect(!song.hasSameMusic(as: self.song()))

        // It's saved, and every track of a MIDI file lasts that long.
        #expect(try SongFile(data: SongFile(song: song).data()).song.end == 9 * bar)
        let data = MIDIFile.write(song)
        #expect(data.count > MIDIFile.write(self.song()).count)

        // Cutting the silence away again.
        song.deleteTime((4 * bar)..<(20 * bar), in: a)
        #expect(song.end == 4 * bar)
    }

    @Test func deletingClosesTheGap() {
        var song = song()
        // Bar 3: the middle of the long note.
        song.deleteTime((2 * bar)..<(3 * bar), in: song.tracks[0].id)
        #expect(times(song) == [[60, 0, 1920], [62, 1920, 3840], [64, 3840, 5760]])
        #expect(times(song, 1) == [[50, 1920, 2400]])
        // All of bar 1, and a 10-tick sliver of the next note's start.
        song.deleteTime(0..<(bar + 10), in: song.tracks[0].id)
        #expect(times(song) == [[62, 0, 1910], [64, 1910, 3830]])
        song.deleteTime(0..<1900, in: song.tracks[0].id)
        #expect(times(song) == [[64, 10, 1930]])
    }

    @Test func commentsSurvive() {
        var song = song()
        let a = song.tracks[0].id, last = song.tracks[0].notes[2].id
        song.comments = [SongComment(text: "In it", trackID: a, area: NoteArea(start: bar, end: 2 * bar, low: 60, high: 62)),
                         SongComment(text: "Later", trackID: a, noteIDs: [last], area: NoteArea(start: 3 * bar, end: 4 * bar, low: 64, high: 64))]
        song.coloredRanges = [ColoredRange(start: bar, end: 2 * bar, color: .pink, trackID: a)]
        song.deleteTime(bar..<(2 * bar), in: a)
        #expect(song.comments.map { $0.area?.start } == [bar, 2 * bar] && song.coloredRanges.isEmpty)
    }

    @Test func randomCutsKeepTracksSound() {
        for _ in 0..<300 {
            var at = 0
            let notes = (0..<20).map { _ in
                defer { at += Int.random(in: 600...900) }
                return Note(pitch: 60, start: at, duration: Int.random(in: 60...600))
            }
            var song = Song(tracks: [Track(name: "A", notes: notes)])
            let start = Int.random(in: 0...15_000), range = start..<(start + Int.random(in: 1...6000))
            let end = song.end
            song.deleteTime(range, in: song.tracks[0].id)
            let left = song.tracks[0].notes
            #expect(zip(left, left.dropFirst()).allSatisfy { $0.end <= $1.start } && left.allSatisfy { $0.start >= 0 })
            #expect(song.end <= end)
        }
    }
}
