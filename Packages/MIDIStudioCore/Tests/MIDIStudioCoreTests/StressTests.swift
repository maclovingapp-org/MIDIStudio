import Foundation
@testable import MIDIStudioCore
import Testing

/// Large, malformed and hostile input.
@Suite(.serialized) struct StressTests {
    /// CPU seconds a piece of work takes, for `MEASURE` lines in the test log.
    @discardableResult
    private func measure<T>(_ name: String, _ work: () throws -> T) rethrows -> T {
        let start = clock()
        let result = try work()
        print("MEASURE \(name): \(Double(clock() - start) / Double(CLOCKS_PER_SEC)) s CPU")
        return result
    }

    static func bigSong(notes: Int = 50_000, tracks: Int = 1) -> Song {
        var random = SystemRandomNumberGenerator()
        var song = Song()
        song.tracks = (0..<tracks).map { t in
            Track(name: "Track \(t)", notes: (0..<notes / tracks).map {
                Note(pitch: Int.random(in: 30...90, using: &random), start: $0 * 60, duration: 120, velocity: 90)
            })
        }
        return song
    }

    private func file(division: UInt16 = 480, format: UInt8 = 1, tracks: [[UInt8]]) -> Data {
        var bytes = Array("MThd".utf8) + [0, 0, 0, 6, 0, format, 0, UInt8(tracks.count), UInt8(division >> 8), UInt8(division & 0xFF)]
        for track in tracks {
            let count = UInt32(track.count)
            bytes += Array("MTrk".utf8) + [UInt8(count >> 24), UInt8(count >> 16 & 0xFF), UInt8(count >> 8 & 0xFF), UInt8(count & 0xFF)] + track
        }
        return Data(bytes)
    }

    @Test(.timeLimit(.minutes(1))) func notesThatNeverEnd() throws {
        var track: [UInt8] = [0, 0x90, 60, 100]
        for _ in 1..<100_000 { track += [1, 60, 100] }
        let song = try measure("100,000 unfinished notes on one key") { try MIDIFile.read(file(tracks: [track])) }
        _ = try measure("200,000 unfinished notes on one key") { try MIDIFile.read(file(tracks: [track + track.dropFirst(4)])) }
        #expect(song.noteCount == 100_000)
    }

    @Test func bigSongs() throws {
        let song = Self.bigSong()
        let data = measure("write 50,000 notes as MIDI") { MIDIFile.write(song) }
        let back = try measure("read 50,000 notes from MIDI") { try MIDIFile.read(data) }
        #expect(back.tracks[0].hasSameNotes(as: song.tracks[0]))
        var history = VersionHistory()
        var edited = song
        for i in 0..<20 {
            edited.tracks[0].notes[i].pitch = 20
            history.record(edited, kind: .saved, date: Date(timeIntervalSince1970: Double(i) * 60))
        }
        let file = SongFile(song: edited, history: history)
        let packed = try measure("pack 50,000 notes with 20 versions") { try file.data() }
        let opened = try measure("open 50,000 notes with 20 versions") { try SongFile(data: packed) }
        #expect(opened.song.tracks[0].hasSameNotes(as: edited.tracks[0]) && opened.history.versions.count == 20)
        measure("song end, 180 times (one second of playback)") { for _ in 0..<180 { #expect(song.end > 0) } }
        measure("sounding pitches, 60 times") { for i in 0..<60 { _ = song.soundingPitches(at: i * 50_000) } }
    }

    // MARK: Odd files

    /// Notes days later than any song, from times no program writes. They used to be saved in a song that couldn't be
    /// opened again.
    @Test func impossiblyLateNotesAreRefused() {
        var track: [UInt8] = []
        for _ in 0..<20 { track += [0xFF, 0xFF, 0xFF, 0x7F, 0xFF, 0x01, 0x00] }
        track += [0, 0x90, 60, 100, 10, 0x80, 60, 0]
        #expect(throws: MIDIFileError.tooLong) { try MIDIFile.read(file(tracks: [track])) }
    }

    /// A gap longer than a MIDI file can hold in one step.
    @Test func longGapsSurviveExport() throws {
        var song = Song()
        song.tracks = [Track(name: "Gap", notes: [Note(pitch: 60, start: 0, duration: 480), Note(pitch: 62, start: 0x3000_0000, duration: 480)])]
        #expect(try MIDIFile.read(MIDIFile.write(song)).tracks[0].hasSameNotes(as: song.tracks[0]))
    }

    /// Files that count less than 24 ticks per quarter note keep their speed.
    @Test(arguments: [1, 5, 23, 24, 25, 480]) func coarseFilesKeepTheirSpeed(division: UInt16) throws {
        let song = try MIDIFile.read(file(division: division, tracks: [[0, 0x90, 60, 100, UInt8(division % 128), 0x80, 60, 0]]))
        let expected = 0.5 * Double(division % 128) / Double(division)
        #expect(abs(song.seconds(forTicks: song.end) - expected) < 0.0001)
    }

    /// Files that count in video frames: a second is a second, whatever tempo they name.
    @Test(arguments: [(24, 24.0), (25, 25.0), (29, 29.97), (30, 30.0)]) func videoTimeKeepsItsSpeed(frames: Int, rate: Double) throws {
        for perFrame in [1, 3, 40] {
            let division = UInt16(UInt8(bitPattern: Int8(-frames))) << 8 | UInt16(perFrame)
            // 100 ticks, after a tempo of 60.
            let track: [UInt8] = [0, 0xFF, 0x51, 3, 0x0F, 0x42, 0x40, 0, 0x90, 60, 100, 100, 0x80, 60, 0]
            let song = try MIDIFile.read(file(division: division, tracks: [track]))
            #expect(abs(song.seconds(forTicks: song.end) - 100 / rate / Double(perFrame)) < 0.0001)
        }
    }

    @Test func namesInOldEncodings() throws {
        let song = try MIDIFile.read(file(tracks: [[0, 0xFF, 0x03, 4, 0x43, 0x61, 0x66, 0xE9, 0, 0x90, 60, 100, 10, 0x80, 60, 0]]))
        #expect(song.tracks[0].name == "Café")
    }

    @Test(.timeLimit(.minutes(1))) func damagedMIDIFilesNeverCrash() throws {
        var random = SystemRandomNumberGenerator()
        let good = [UInt8](MIDIFile.write(Self.bigSong(notes: 60, tracks: 3), options: MIDIWriteOptions(metronomeLength: 4800)))
        for round in 0..<4_000 {
            var bytes = good
            for _ in 0...(round % 12) { bytes[Int.random(in: 8..<bytes.count, using: &random)] = UInt8.random(in: 0...255, using: &random) }
            if round % 5 == 0 { bytes.removeLast(Int.random(in: 1..<bytes.count, using: &random)) }
            guard let song = try? MIDIFile.read(Data(bytes)) else { continue }
            // What can be read can also be exported, saved and opened again.
            #expect(try MIDIFile.read(MIDIFile.write(song)).noteCount == song.noteCount)
            #expect(try SongFile(data: SongFile(song: song).data()).song.hasSameMusic(as: song))
        }
        for _ in 0..<2_000 {
            let noise = (0..<200).map { _ in UInt8.random(in: 0...255, using: &random) }
            _ = try? MIDIFile.read(file(format: 2, tracks: [noise]))
        }
    }

    // MARK: Song files

    @Test func unpackingStopsAtTheLimit() throws {
        let packed = try (Data(count: 50_000_000) as NSData).compressed(using: .lzfse) as Data
        #expect(packed.count < 1_000_000)
        #expect(throws: SongFileError.damaged) { try SongFile.unpacked(packed, limit: 4_000_000) }
        #expect(try SongFile.unpacked(packed).count == 50_000_000)
    }

    /// Dates far outside the calendar used to stop the app at the next automatic version.
    @Test func impossibleDatesDoNotStopTheApp() throws {
        let history = VersionHistory(versions: [-1e300, 1e300].map {
            SongVersion(date: Date(timeIntervalSince1970: $0), kind: .automatic, song: Self.bigSong(notes: 1))
        })
        var read = try SongFile(data: SongFile(song: Self.bigSong(notes: 1), history: history).data()).history
        read.record(Self.bigSong(notes: 2), kind: .automatic)
        #expect(!read.isEmpty)
    }

    /// Making notes slower again and again stops before the song gets longer than a file can hold.
    @Test func slowerHasALimit() throws {
        var song = Song()
        song.tracks = [Track(name: "Slow", notes: [Note(pitch: 60, start: 0, duration: 480_000)])]
        let track = song.tracks[0]
        for _ in 0..<40 { song.changeSpeed(of: [track.notes[0].id], in: track.id, by: SpeedChange(.slower, percent: 400)) }
        #expect(song.end > 480_000 && song.end <= Song.latestEnd)
        #expect(try SongFile(data: SongFile(song: song).data()).song.hasSameMusic(as: song))
    }

    /// A song that never seems to end can't fill the memory with metronome clicks.
    @Test func clicksHaveALimit() {
        let options = MIDIWriteOptions(metronomeLength: 1 << 40)
        #expect(measure("clicks for an endless song") { MIDIFile.write(Self.bigSong(notes: 1), options: options) }.count < 20_000_000)
    }
}
