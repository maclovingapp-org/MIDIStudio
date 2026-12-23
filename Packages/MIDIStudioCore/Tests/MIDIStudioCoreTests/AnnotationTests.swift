import Foundation
@testable import MIDIStudioCore
import Testing

struct AnnotationTests {
    private func song() -> Song {
        Song(tracks: (0..<2).map { index in
            Track(name: "T\(index)", notes: (0..<4).map { Note(pitch: 60 + $0, start: $0 * 100, duration: 50) })
        })
    }

    @Test func rangesMakeRoom() {
        var song = song()
        let long = ColoredRange(start: 0, end: 1000, color: .green)
        song.place(long)
        song.place(ColoredRange(start: 400, end: 600, color: .pink))
        #expect(song.coloredRanges.map { [$0.start, $0.end] } == [[0, 400], [400, 600], [600, 1000]])
        #expect(song.coloredRanges.map(\.color) == [.green, .pink, .green])
        #expect(Set(song.coloredRanges.map(\.id)).count == 3)

        // Another track's range doesn't push the whole song's away, and shows on top only for that track.
        let own = ColoredRange(start: 0, end: 1000, color: .teal, trackID: song.tracks[0].id)
        song.place(own)
        #expect(song.coloredRanges.count == 4)
        #expect(song.coloredRanges(showing: song.tracks[0].id).last == own)
        #expect(song.coloredRanges(showing: song.tracks[1].id).count == 3)

        // Placing the same range again replaces it, also when it moves to the whole song.
        var moved = own
        moved.trackID = nil
        song.place(moved)
        #expect(song.coloredRanges == [moved])
    }

    @Test func commentsFollowTheirNotes() {
        var song = song()
        let track = song.tracks[0]
        let ids = Set(track.notes.prefix(2).map(\.id))
        song.comments = [SongComment(text: "Too loud", trackID: track.id, noteIDs: ids), SongComment(text: "Song")]
        song.updateAnnotations()
        #expect(song.comments[0].area == NoteArea(start: 0, end: 150, low: 60, high: 61))
        song.moveNotes(ids, in: track.id, byTicks: 200, semitones: 5)
        song.updateAnnotations()
        let moved = NoteArea(start: 200, end: 350, low: 65, high: 66)
        #expect(song.comments[0].area == moved)
        song.deleteNotes(ids, in: track.id)
        song.updateAnnotations()
        #expect(song.comments[0].area == moved)         // still where the notes were
        song.removeTrack(track.id)
        #expect(song.comments.map(\.text) == ["Song"])
    }

    @Test func saving() throws {
        var song = song()
        let track = song.tracks[1]
        song.setNoteColor(.pink, for: [track.notes[2].id], in: track.id)
        song.place(ColoredRange(start: 100, end: 300, color: .teal, trackID: track.id))
        song.place(ColoredRange(start: 0, end: 50, color: .red))
        song.comments = [
            SongComment(text: "Chord", date: Date(timeIntervalSince1970: 5), isDone: true, trackID: track.id, noteIDs: [track.notes[3].id]),
            SongComment(text: "Box", date: Date(timeIntervalSince1970: 6), trackID: track.id, area: NoteArea(start: 10, end: 90, low: 70, high: 50)),
            SongComment(text: "ট্র্যাক", date: Date(timeIntervalSince1970: 7), trackID: track.id), SongComment(text: "All", date: Date(timeIntervalSince1970: 8))]
        song.updateAnnotations()
        let read = try SongFile(data: SongFile(song: song).data()).song
        #expect(read.tracks[1].notes.map(\.color) == [nil, nil, .pink, nil])
        #expect(read.tracks[0].notes.allSatisfy { $0.color == nil })
        #expect(read.coloredRanges.map(\.trackID) == [nil, track.id] && read.coloredRanges.map(\.color) == [.red, .teal])
        #expect(read.comments[0].noteIDs == [read.tracks[1].notes[3].id] && read.comments[0].isDone)
        #expect(read.comments.map(\.area) == song.comments.map(\.area))
        #expect(read.comments.map(\.text) == song.comments.map(\.text) && read.comments.map(\.trackID) == song.comments.map(\.trackID))
        #expect(read.comments.map(\.date) == song.comments.map(\.date))
        #expect(read.hasSameMusic(as: song))
    }

    @Test func restoringKeepsTodaysComments() {
        var old = song()
        let track = old.tracks[0], other = old.tracks[1]
        old.setNoteColor(.green, for: [track.notes[0].id], in: track.id)
        old.comments = [SongComment(text: "Gone since", trackID: track.id), SongComment(text: "Second", trackID: other.id, noteIDs: [other.notes[1].id])]
        old.updateAnnotations()
        var now = old
        now.removeTrack(other.id)
        now.comments = [SongComment(text: "New", trackID: track.id, noteIDs: [track.notes[0].id])]
        now.coloredRanges = [ColoredRange(start: 0, end: 10, color: .red)]
        now.updateAnnotations()

        for restored in [now.restoringAll(from: old), now.restoring(RestoreRequest(tracks: [track.id, other.id]), from: old)] {
            // Today's comment stays, and the deleted track brings its own back. Both point at the restored notes.
            #expect(restored.comments.map(\.text) == ["New", "Second"])
            #expect(restored.comments[0].noteIDs == [restored.tracks[0].notes[0].id])
            #expect(restored.comments[1].noteIDs == [restored.tracks[1].notes[1].id])
            #expect(restored.coloredRanges == now.coloredRanges)
            #expect(restored.tracks[0].notes[0].color == .green)
        }
    }

    @Test func copiesKeepColorsAndVersionsStayCurrent() {
        var song = song()
        let track = song.tracks[0].id
        var history = VersionHistory()
        history.record(song, kind: .saved)
        song.setNoteColor(.brown, for: [song.tracks[0].notes[0].id], in: track)
        history.record(song, kind: .saved)
        #expect(history.versions.count == 1 && history.versions[0].song.tracks[0].notes[0].color == .brown)
        #expect(Song.pasted(song.tracks[0].notes, at: 900)[0].color == .brown)
        let copy = song.duplicateTrack(track)
        #expect(song.tracks[1].id == copy && song.tracks[1].notes[0].color == .brown)
    }
}
