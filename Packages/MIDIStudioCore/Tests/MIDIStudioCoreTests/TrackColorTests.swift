import Foundation
import MIDIStudioCore
import Testing

struct TrackColorTests {
    private func song(_ colors: [TrackColor?]) -> Song {
        var song = Song()
        song.tracks = colors.map { Track(name: "T", notes: [Note(pitch: 60, start: 0, duration: 10, velocity: 90)], color: $0) }
        return song
    }

    @Test func assigning() {
        var song = song([nil, .blue, nil, .orange, nil])
        song.assignTrackColors()
        let colors = song.tracks.compactMap(\.color)
        #expect(colors.count == 5 && Set(colors).count == 5)
        #expect(colors[1] == .blue && colors[3] == .orange)
        var many = self.song(Array(repeating: nil, count: 23))
        many.assignTrackColors()
        #expect(many.tracks.allSatisfy { $0.color != nil })
    }

    @Test func savingAndRestoring() throws {
        let old = song([.red, nil])
        let read = try SongFile(data: SongFile(song: old).data()).song
        #expect(read.tracks.map(\.color) == [.red, nil])

        // A color isn't music: versions compare equal, and restoring keeps the color of today.
        var now = old
        now.tracks[0].color = .teal
        #expect(now.hasSameMusic(as: old))
        now.tracks[0].notes = []
        #expect(now.restoringAll(from: old).tracks[0].color == .teal)
        let part = now.restoring(RestoreRequest(tracks: [old.tracks[0].id]), from: old)
        #expect(part.tracks[0].color == .teal && part.tracks[0].notes.count == 1)
    }

    @Test func soundingPitches() {
        var song = song([nil, nil])
        song.tracks[1].notes.append(Note(pitch: 64, start: 10, duration: 5, velocity: 90))
        #expect(song.soundingPitches(at: 0) == [60: 0])
        #expect(song.soundingPitches(at: 0, preferring: 1) == [60: 1])
        #expect(song.soundingPitches(at: 10) == [64: 1])        // a note ends where the next can start
        #expect(song.soundingPitches(at: 15).isEmpty && song.soundingPitches(at: -5).isEmpty)
        song.tracks[0].isSolo = true
        #expect(song.soundingPitches(at: 10).isEmpty)
    }
}
