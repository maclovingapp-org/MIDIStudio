import Foundation
@testable import MIDIStudioCore
import Testing

private func twoTrackSong() -> Song {
    Song(tempo: 96.5, timeSignature: TimeSignature(3, 4), key: MusicalKey(tonic: 9, mode: .minor), tracks: [
        Track(name: "Melody", instrument: .synthLead, notes: (0..<12).map { Note(pitch: 60 + $0, start: $0 * 480, duration: 240, velocity: 70 + $0) },
              isMuted: true, volume: 0.5),
        Track(name: "Bass", instrument: .guitar, notes: (0..<4).map { Note(pitch: 40, start: $0 * 1440, duration: 1440) })
    ])
}

struct SongFileTests {
    @Test func roundTripKeepsSongAndHistory() throws {
        let song = twoTrackSong()
        var history = VersionHistory()
        var older = song
        older.tempo = 80
        history.record(older, kind: .automatic, date: Date(timeIntervalSince1970: 1000.25))
        history.record(song, kind: .saved, name: "Before chorus", date: Date(timeIntervalSince1970: 2000))
        let read = try SongFile(data: SongFile(song: song, history: history).data())
        #expect(read.song.hasSameMusic(as: song))
        #expect(read.song.tracks.map(\.isMuted) == [true, false])
        #expect(read.history.versions.count == 2)
        #expect(read.history.versions.map(\.id) == history.versions.map(\.id))
        #expect(read.history.versions.map(\.date) == history.versions.map(\.date))
        #expect(read.history.versions.map(\.kind) == [.automatic, .saved])
        #expect(read.history.latest?.name == "Before chorus")
        #expect(read.history.versions[0].song.tempo == 80)
        #expect(read.history.versions[0].song.tracks[0].hasSameMusic(as: song.tracks[0]))
    }

    @Test func unchangedTracksAreStoredOnce() throws {
        var song = twoTrackSong()
        song.tracks[0].notes = (0..<3000).map { Note(pitch: 30 + ($0 * 7) % 60, start: $0 * 113, duration: 50 + ($0 * 31) % 400, velocity: 1 + ($0 * 13) % 127) }
        let alone = try SongFile(song: song).data().count
        var history = VersionHistory()
        for tempo in 0..<50 {
            var version = song
            version.tempo = 60 + Double(tempo)
            history.record(version, kind: .saved)
        }
        #expect(history.versions.count == 50)
        #expect(try SongFile(song: song, history: history).data().count < alone * 2)
    }

    @Test func badFilesAreRefused() throws {
        #expect(throws: SongFileError.notASong) { try SongFile(data: Data("MThd".utf8)) }
        #expect(throws: SongFileError.notASong) { try SongFile(data: Data()) }
        let good = try SongFile(song: twoTrackSong()).data()
        #expect(throws: SongFileError.damaged) { try SongFile(data: good.prefix(good.count / 2)) }
        var future = good
        future[10] = 99
        #expect(throws: SongFileError.tooNew) { try SongFile(data: future) }
        // Random damage never crashes.
        for seed in 0..<200 {
            var data = good
            data[11 + (seed * 7919) % (data.count - 11)] ^= UInt8(1 + seed % 255)
            _ = try? SongFile(data: data)
        }
    }
}

struct VersionHistoryTests {
    @Test func unchangedSongMakesNoCopy() {
        let song = twoTrackSong()
        var history = VersionHistory()
        let first = history.record(song, kind: .automatic)
        var muted = song
        muted.tracks[1].isMuted = true
        #expect(history.record(muted, kind: .saved) == first)       // same music: the automatic one becomes the save
        #expect(history.versions.count == 1 && history.latest?.kind == .saved)
        history.record(song, kind: .saved, name: "  Idea  ")
        #expect(history.versions.count == 1 && history.latest?.name == "Idea")
        history.record(song, kind: .saved, name: "Other")           // a second name doesn't overwrite the first
        #expect(history.versions.map(\.name) == ["Idea", "Other"])
        history.rename(first, to: " ")
        #expect(history.versions.map(\.name) == [nil, "Other"])
        history.remove(first)
        #expect(history.versions.count == 1)
    }

    @Test func automaticVersionsThinOutAndNamedOnesStay() {
        var history = VersionHistory()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        func song(_ n: Int) -> Song { Song(tempo: 20 + Double(n) / 10, tracks: [Track(name: "T")]) }
        history.record(song(0), kind: .automatic, name: "Keep me", date: start)
        for n in 1...600 { history.record(song(n), kind: .automatic, date: start.addingTimeInterval(Double(n) * 300)) }   // 50 hours
        #expect(history.versions.first?.name == "Keep me")
        #expect(history.versions.count < 45)
        #expect(history.latest?.song.tempo == song(600).tempo)
        let now = start.addingTimeInterval(600 * 300)
        #expect(history.versions.filter { now.timeIntervalSince($0.date) <= 3600 }.count >= 12)
        for n in 1...250 { history.record(song(1000 + n), kind: .saved, date: now.addingTimeInterval(Double(n))) }
        #expect(history.versions.filter { $0.kind == .saved }.count == VersionHistory.maximumSavedVersions)
        #expect(history.versions.contains { $0.name == "Keep me" })
    }
}

struct SongRestoreTests {
    /// The version, and the song after every track changed, one was deleted and one was added.
    private func edited() -> (version: Song, now: Song) {
        let version = twoTrackSong()
        var now = version
        now.tempo = 140
        now.timeSignature = .common
        now.key = .cMajor
        now.tracks[0].notes = [Note(pitch: 100, start: 0, duration: 10), Note(pitch: 101, start: 1500, duration: 10)]
        now.tracks[0].name = "Lead"
        now.tracks[0].isSolo = true
        now.tracks.remove(at: 1)
        now.tracks.append(Track(name: "Pad", instrument: .strings))
        return (version, now)
    }

    @Test func comparison() {
        let (version, now) = edited()
        #expect(now.comparison(with: version).map(\.status) == [.changed, .deleted])
        #expect(version.comparison(with: version).map(\.status) == [.same, .same])
    }

    @Test func wholeSong() {
        let (version, now) = edited()
        let restored = now.restoringAll(from: version)
        #expect(restored.hasSameMusic(as: version))
        #expect(restored.tracks.map(\.isSolo) == [true, false])
        #expect(restored.tracks.map(\.isMuted) == [true, false])   // as they are now
    }

    @Test func settingsAlone() {
        let (version, now) = edited()
        let restored = now.restoring(RestoreRequest(settings: [.tempo, .key]), from: version)
        #expect(restored.tempo == 96.5 && restored.key == version.key)
        #expect(restored.timeSignature == .common)
        #expect(restored.tracks == now.tracks)
    }

    @Test func oneTrackReplacedAndADeletedOneBack() {
        let (version, now) = edited()
        let restored = now.restoring(RestoreRequest(tracks: Set(version.tracks.map(\.id))), from: version)
        #expect(restored.tracks.map(\.name) == ["Melody", "Bass", "Pad"])
        #expect(restored.tracks[0].hasSameMusic(as: version.tracks[0]))
        #expect(restored.tracks[1].hasSameMusic(as: version.tracks[1]))
        #expect(restored.tempo == 140)
    }

    @Test func barsInOneTrack() {
        let (version, now) = edited()
        // Bar 2 in 3/4 is ticks 1440 to 2880: three of the old notes, and the new note at 1500 goes.
        let restored = now.restoring(RestoreRequest(tracks: [version.tracks[0].id], bars: 1..<2), from: version)
        #expect(restored.tracks[0].name == "Lead")
        #expect(restored.tracks[0].notes.map(\.start) == [0, 1440, 1920, 2400])
        #expect(restored.tracks[0].notes.map(\.pitch) == [100, 63, 64, 65])
        #expect(restored.tracks.count == 2)
    }

    @Test func asNewTrackNextToTheCurrentOne() {
        let (version, now) = edited()
        let request = RestoreRequest(tracks: Set(version.tracks.map(\.id)), placement: .newTrack)
        let restored = now.restoring(request, from: version)
        #expect(restored.tracks.map(\.name) == ["Lead", "Melody (Restored)", "Pad", "Bass (Restored)"])
        #expect(restored.tracks[0] == now.tracks[0])
        #expect(Set(restored.tracks.map(\.id)).count == 4)
        let again = restored.restoring(request, from: version)
        #expect(again.tracks.map(\.name).contains("Melody (Restored) 2"))
    }

    @Test func noteIdentitiesStayUnique() {
        let version = twoTrackSong()
        var now = version
        now.tracks[0].notes[0].start = 10_000     // moved out of the restored bars, so it stays
        let restored = now.restoring(RestoreRequest(tracks: [version.tracks[0].id], bars: 0..<1), from: version)
        #expect(Set(restored.tracks[0].notes.map(\.id)).count == restored.tracks[0].notes.count)
        #expect(restored.tracks[0].notes.count == 13)
    }

    @Test func barCount() {
        #expect(twoTrackSong().barCount == 4)
        #expect(Song.empty().barCount == 1)
    }
}
