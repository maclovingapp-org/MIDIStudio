import Compression
import Foundation

public enum SongFileError: LocalizedError, Equatable {
    case notASong
    case damaged
    case tooNew

    public var errorDescription: String? {
        switch self {
        case .notASong: "This isn’t a MIDI Studio song."
        case .damaged: "The file is damaged and can’t be opened."
        case .tooNew: "This song was saved by a newer version of MIDI Studio. Update the app to open it."
        }
    }
}

/// A .midistudio file: the song and its versions.
///
/// The file is the text "MIDISTUDIO", one byte for the format number, and LZFSE-compressed JSON. Tracks are stored once
/// in a shared list, so a version only adds the tracks that changed since another one. Notes are flat number lists.
public struct SongFile: Sendable {
    public static let fileExtension = "midistudio"
    public static let typeIdentifier = "com.macloving.midistudio.song"
    static let magic = Data("MIDISTUDIO".utf8)
    static let format: UInt8 = 1

    public var song: Song
    public var history: VersionHistory

    public init(song: Song, history: VersionHistory = VersionHistory()) {
        self.song = song
        self.history = history
    }

    // MARK: Writing

    public func data() throws -> Data {
        var pool = TrackPool()
        let contents = Contents(
            song: pool.store(song),
            versions: history.versions.map {
                StoredVersion(id: $0.id, date: $0.date.timeIntervalSince1970, kind: $0.kind.rawValue, name: $0.name, song: pool.store($0.song))
            },
            tracks: pool.tracks)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try encoder.encode(contents)
        return Self.magic + [Self.format] + (try (json as NSData).compressed(using: .lzfse) as Data)
    }

    // MARK: Reading

    public init(data: Data) throws {
        guard data.count > Self.magic.count + 1, data.prefix(Self.magic.count) == Self.magic else { throw SongFileError.notASong }
        guard data[data.startIndex + Self.magic.count] <= Self.format else { throw SongFileError.tooNew }
        let body = Data(data.dropFirst(Self.magic.count + 1))
        do {
            let json = try Self.unpacked(body)
            let contents = try JSONDecoder().decode(Contents.self, from: json)
            let tracks = try contents.tracks.map { try $0.track() }
            song = try contents.song.song(tracks)
            history = VersionHistory(versions: try contents.versions.map {
                SongVersion(id: $0.id, date: Self.date($0.date), kind: SongVersion.Kind(rawValue: $0.kind) ?? .automatic,
                            name: $0.name, song: try $0.song.song(tracks))
            })
        } catch {
            throw SongFileError.damaged
        }
    }

    /// The most text a song may hold. A damaged or hostile file of a few megabytes can unpack to far more than fits in
    /// memory.
    static let maximumSize = 1 << 30

    /// Unpacks LZFSE data, and stops as soon as it gets bigger than `limit`.
    static func unpacked(_ data: Data, limit: Int = maximumSize) throws -> Data {
        var position = data.startIndex
        let filter = try InputFilter(.decompress, using: .lzfse) { (count: Int) -> Data? in
            guard position < data.endIndex else { return nil }
            let end = min(position + count, data.endIndex)
            defer { position = end }
            return data[position..<end]
        }
        var result = Data()
        while let part = try filter.readData(ofLength: 1 << 20), !part.isEmpty {
            result.append(part)
            guard result.count <= limit else { throw SongFileError.damaged }
        }
        return result
    }

    /// Dates from the years 1 to 9999. The app counts in hours and days, which stops it on impossibly large numbers.
    private static func date(_ seconds: Double) -> Date {
        Date(timeIntervalSince1970: seconds.clamped(to: -62_135_596_800...253_402_300_799))
    }

    /// Far beyond any song, and small enough that no calculation with it overflows.
    private static let latestTick = 1 << 40

    // MARK: Stored form

    private struct Contents: Codable {
        var song: StoredSong
        var versions: [StoredVersion]
        var tracks: [StoredTrack]
    }

    private struct StoredVersion: Codable {
        var id: UUID
        var date: Double
        var kind: String
        var name: String?
        var song: StoredSong
    }

    private struct StoredSong: Codable {
        var ticksPerQuarter: Int
        var tempo: Double
        var beats: Int
        var beatUnit: Int
        var tonic: Int
        var mode: String
        /// Positions in the file's track list.
        var tracks: [Int]
        /// Positions in `tracks` that are muted or soloed.
        var muted: [Int]
        var solo: [Int]
        /// Missing when there are none, and in files from before 1.3.0, which ignores them in newer ones.
        var ranges: [StoredRange]?
        var comments: [StoredComment]?
        /// Missing without silence at the end, and in files from before 1.4.0.
        var end: Int?

        func song(_ pool: [Track]) throws -> Song {
            guard let mode = Mode(rawValue: mode), tempo.isFinite, (0...11).contains(tonic),
                  (24...32_767).contains(ticksPerQuarter) else { throw SongFileError.damaged }
            var chosen: [Track] = []
            for (position, index) in tracks.enumerated() {
                guard pool.indices.contains(index) else { throw SongFileError.damaged }
                var track = pool[index]
                track.isMuted = muted.contains(position)
                track.isSolo = solo.contains(position)
                chosen.append(track)
            }
            guard Set(chosen.map(\.id)).count == chosen.count else { throw SongFileError.damaged }
            var song = Song(ticksPerQuarter: ticksPerQuarter, tempo: tempo, timeSignature: TimeSignature(beats, beatUnit),
                            key: MusicalKey(tonic: tonic, mode: mode), tracks: chosen)
            song.minimumEnd = (end ?? 0).clamped(to: 0...latestTick)
            song.coloredRanges = (ranges ?? []).compactMap { $0.range(in: chosen) }
            song.comments = (comments ?? []).compactMap { $0.comment(in: chosen) }
            return song
        }
    }

    /// Ranges and comments point to tracks and notes by position. One that makes no sense is left out, so a reminder
    /// never keeps a song from opening.
    private struct StoredRange: Codable {
        var start: Int
        var end: Int
        var color: String
        var track: Int?

        init(_ range: ColoredRange, in tracks: [Track]) {
            start = range.start
            end = range.end
            color = range.color.rawValue
            track = range.trackID.flatMap { id in tracks.firstIndex { $0.id == id } }
        }

        func range(in tracks: [Track]) -> ColoredRange? {
            guard let color = TrackColor(rawValue: color), start >= 0, start < end, end <= latestTick,
                  track.map(tracks.indices.contains) ?? true else { return nil }
            return ColoredRange(start: start, end: end, color: color, trackID: track.map { tracks[$0].id })
        }
    }

    private struct StoredComment: Codable {
        var id: UUID
        var text: String
        var date: Double
        var done: Bool
        var track: Int?
        var notes: [Int]?
        /// Start, end, lowest and highest pitch.
        var area: [Int]?

        init(_ comment: SongComment, in tracks: [Track]) {
            id = comment.id
            text = comment.text
            date = comment.date.timeIntervalSince1970
            done = comment.isDone
            track = comment.trackID.flatMap { id in tracks.firstIndex { $0.id == id } }
            if let track, !comment.noteIDs.isEmpty {
                notes = tracks[track].notes.indices.filter { comment.noteIDs.contains(tracks[track].notes[$0].id) }
            }
            area = comment.area.map { [$0.start, $0.end, $0.low, $0.high] }
        }

        func comment(in tracks: [Track]) -> SongComment? {
            guard date.isFinite, track.map(tracks.indices.contains) ?? true else { return nil }
            let own = track.map { tracks[$0] }
            let chosen = Set((notes ?? []).compactMap { index in own.flatMap { $0.notes.indices.contains(index) ? $0.notes[index].id : nil } })
            var box: NoteArea?
            if let area {
                guard area.count == 4, area.allSatisfy({ (0...latestTick).contains($0) }) else { return nil }
                box = NoteArea(start: area[0], end: area[1], low: area[2], high: area[3])
            }
            return SongComment(id: id, text: text, date: SongFile.date(date), isDone: done, trackID: own?.id,
                               noteIDs: chosen, area: box)
        }
    }

    private struct StoredTrack: Codable, Hashable {
        var id: UUID
        var name: String
        var instrument: String
        var volume: Double
        /// Pitch, start, duration and velocity of each note, one after the other.
        var notes: [Int]
        /// Missing in files from 1.1.0, which ignores it in newer ones.
        var color: String?
        /// Positions of the notes with a color of their own, by color. Missing when there are none.
        var noteColors: [String: [Int]]?

        init(_ track: Track) {
            id = track.id
            name = track.name
            instrument = track.instrument.rawValue
            volume = track.volume
            color = track.color?.rawValue
            var numbers: [Int] = []
            numbers.reserveCapacity(track.notes.count * 4)
            for note in track.notes {
                numbers.append(note.pitch)
                numbers.append(note.start)
                numbers.append(note.duration)
                numbers.append(note.velocity)
            }
            notes = numbers
            let colored = Dictionary(grouping: track.notes.indices.filter { track.notes[$0].color != nil }) { track.notes[$0].color!.rawValue }
            noteColors = colored.isEmpty ? nil : colored
        }

        func track() throws -> Track {
            guard notes.count.isMultiple(of: 4), volume.isFinite, notes.allSatisfy({ (0...latestTick).contains($0) })
            else { throw SongFileError.damaged }
            var list = stride(from: 0, to: notes.count, by: 4).map {
                Note(pitch: notes[$0], start: notes[$0 + 1], duration: notes[$0 + 2], velocity: notes[$0 + 3])
            }
            for (name, positions) in noteColors ?? [:] {
                for position in positions where list.indices.contains(position) { list[position].color = TrackColor(rawValue: name) }
            }
            return Track(id: id, name: name, instrument: Instrument(rawValue: instrument) ?? .grandPiano,
                         notes: list, volume: volume, color: color.flatMap(TrackColor.init))
        }
    }

    private struct TrackPool {
        var tracks: [StoredTrack] = []
        private var positions: [StoredTrack: Int] = [:]

        mutating func store(_ song: Song) -> StoredSong {
            let indices = song.tracks.map { track in
                let stored = StoredTrack(track)
                if let position = positions[stored] { return position }
                tracks.append(stored)
                positions[stored] = tracks.count - 1
                return tracks.count - 1
            }
            let ranges = song.coloredRanges.map { StoredRange($0, in: song.tracks) }
            let comments = song.comments.map { StoredComment($0, in: song.tracks) }
            return StoredSong(ticksPerQuarter: song.ticksPerQuarter, tempo: song.tempo, beats: song.timeSignature.beats,
                              beatUnit: song.timeSignature.unit, tonic: song.key.tonic, mode: song.key.mode.rawValue, tracks: indices,
                              muted: song.tracks.indices.filter { song.tracks[$0].isMuted },
                              solo: song.tracks.indices.filter { song.tracks[$0].isSolo },
                              ranges: ranges.isEmpty ? nil : ranges, comments: comments.isEmpty ? nil : comments,
                              end: song.minimumEnd > 0 ? song.minimumEnd : nil)
        }
    }
}
