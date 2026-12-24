import Foundation

public enum MIDIFileError: LocalizedError, Equatable {
    case notMIDI
    case truncated
    case noNotes
    case tooLong

    public var errorDescription: String? {
        switch self {
        case .notMIDI: "This file isn’t a Standard MIDI File."
        case .truncated: "This MIDI file is damaged or incomplete."
        case .noNotes: "This MIDI file has no notes."
        case .tooLong: "This MIDI file has notes days after its start. It’s probably damaged."
        }
    }
}

/// Options for writing a song as a Standard MIDI File.
public struct MIDIWriteOptions: Sendable {
    /// Adds a click track (MIDI channel 10, wood blocks) as the last track, from tick 0 to this many ticks.
    public var metronomeLength: Int?
    /// Moves every song event later by this many ticks (a count-in before recording).
    public var tickOffset: Int
    /// Puts the clicks before `tickOffset` (the count-in) on a track of their own, ahead of the click track, so
    /// playback can silence the metronome and keep the count-in.
    public var separateCountIn: Bool

    public init(metronomeLength: Int? = nil, tickOffset: Int = 0, separateCountIn: Bool = false) {
        self.metronomeLength = metronomeLength
        self.tickOffset = tickOffset
        self.separateCountIn = separateCountIn
    }

    /// How many click tracks the file gets after the song's tracks.
    public var clickTrackCount: Int {
        guard metronomeLength != nil else { return 0 }
        return separateCountIn && tickOffset > 0 ? 2 : 1
    }

    /// The metronome's wood-block notes on the General MIDI drum kit.
    public static let accentClick = 76
    public static let click = 77
}

/// Reads and writes Standard MIDI Files (format 0 and 1 in, format 1 out).
public enum MIDIFile {
    // MARK: Reading

    public static func read(_ data: Data) throws -> Song {
        var reader = ByteReader(bytes: [UInt8](data))
        guard reader.remaining >= 14, try reader.ascii(4) == "MThd" else { throw MIDIFileError.notMIDI }
        let headerLength = Int(try reader.uint32())
        guard headerLength >= 6 else { throw MIDIFileError.notMIDI }
        _ = try reader.uint16()   // format: 0 and 1 read the same way; 2 is read as if it were 1
        let trackCount = Int(try reader.uint16())
        let division = try reader.uint16()
        try reader.skip(headerLength - 6)

        var ticksPerQuarter: Int
        var tempo = 120.0
        let isTimeBased = division & 0x8000 != 0
        // Songs count at least 24 ticks per quarter note, so the times of a coarser file are multiplied.
        var scale = 1
        if isTimeBased {
            // SMPTE time: frames per second × ticks per frame. Treat it as 120 BPM so seconds stay right. 29 stands for
            // the 30 frames of NTSC video, which runs a little slower.
            let fps = -Int(Int8(bitPattern: UInt8(division >> 8)))
            let perSecond = max(1, (fps == 29 ? 30 : fps) * Int(division & 0xFF))
            if fps == 29 { tempo *= 29.97 / 30 }
            while perSecond * scale < 48 || !(perSecond * scale).isMultiple(of: 2) { scale += 1 }
            ticksPerQuarter = perSecond * scale / 2
        } else {
            ticksPerQuarter = max(1, Int(division))
            scale = (23 + ticksPerQuarter) / ticksPerQuarter
            ticksPerQuarter *= scale
        }

        var song = Song(ticksPerQuarter: ticksPerQuarter, tempo: tempo)
        // Time in seconds doesn't follow a tempo.
        var foundTempo = isTimeBased, foundTimeSignature = false, foundKey = false
        var parts: [PartKey: Part] = [:]
        var partOrder: [PartKey] = []

        for trackIndex in 0..<trackCount {
            guard reader.remaining >= 8 else { break }
            let chunkType = try reader.ascii(4)
            let length = Int(try reader.uint32())
            guard chunkType == "MTrk" else { try reader.skip(length); continue }
            guard length <= reader.remaining else { throw MIDIFileError.truncated }
            var track = ByteReader(bytes: Array(reader.bytes[reader.index..<(reader.index + length)]))
            try reader.skip(length)

            var tick = 0
            var runningStatus: UInt8 = 0
            var trackName: String?
            var programs: [Int: Int] = [:]
            var volumes: [Int: Int] = [:]
            var open: [Int: OpenNotes] = [:]   // key: channel << 8 | pitch
            var notesByChannel: [Int: [Note]] = [:]
            var channelOrder: [Int] = []

            func close(channel: Int, pitch: Int, at tick: Int) {
                guard let started = open[channel << 8 | pitch]?.popFirst() else { return }
                let note = Note(pitch: pitch, start: started.start, duration: max(1, tick - started.start),
                                velocity: started.velocity)
                if notesByChannel[channel] == nil { channelOrder.append(channel) }
                notesByChannel[channel, default: []].append(note)
            }

            while track.remaining > 0 {
                tick += try track.variableLength() * scale
                var status = try track.byte()
                if status < 0x80 {
                    // Running status: this byte is the first data byte.
                    guard runningStatus != 0 else { throw MIDIFileError.truncated }
                    track.index -= 1
                    status = runningStatus
                }
                switch status {
                case 0xFF:
                    let type = try track.byte()
                    let length = try track.variableLength()
                    let payload = try track.take(length)
                    switch type {
                    case 0x03 where trackName == nil:
                        // Older files use Latin-1, where "é" isn't valid UTF-8.
                        let name = (String(validating: payload, as: UTF8.self) ?? payload.map { String(UnicodeScalar($0)) }.joined())
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !name.isEmpty { trackName = name }
                    case 0x51 where !foundTempo && payload.count == 3:
                        let micros = Int(payload[0]) << 16 | Int(payload[1]) << 8 | Int(payload[2])
                        if micros > 0 { song.tempo = (60_000_000 / Double(micros)).clamped(to: Song.tempoRange) }
                        foundTempo = true
                    case 0x58 where !foundTimeSignature && payload.count >= 2:
                        song.timeSignature = TimeSignature(Int(payload[0]), 1 << Int(min(payload[1], 5)))
                        foundTimeSignature = true
                    case 0x59 where !foundKey && payload.count == 2:
                        let sharps = Int(Int8(bitPattern: payload[0]))
                        let minor = payload[1] == 1
                        let tonic = ((sharps * 7 + (minor ? 9 : 0)) % 12 + 12) % 12
                        song.key = MusicalKey(tonic: tonic, mode: minor ? .minor : .major)
                        foundKey = true
                    case 0x2F:
                        track.index = track.bytes.count
                    default: break
                    }
                case 0xF0, 0xF7:
                    try track.skip(try track.variableLength())
                case 0xF1...0xFE:
                    break   // system messages don't belong in files; ignore
                default:
                    runningStatus = status
                    let channel = Int(status & 0x0F)
                    switch status & 0xF0 {
                    case 0x80:
                        let pitch = Int(try track.byte()); _ = try track.byte()
                        close(channel: channel, pitch: pitch, at: tick)
                    case 0x90:
                        let pitch = Int(try track.byte()), velocity = Int(try track.byte())
                        if velocity == 0 {
                            close(channel: channel, pitch: pitch, at: tick)
                        } else {
                            open[channel << 8 | pitch, default: OpenNotes()].notes.append((tick, velocity))
                        }
                    case 0xA0, 0xE0:
                        try track.skip(2)
                    case 0xB0:
                        let controller = try track.byte(), value = Int(try track.byte())
                        if controller == 7, volumes[channel] == nil { volumes[channel] = value }
                    case 0xC0:
                        let program = Int(try track.byte())
                        if programs[channel] == nil { programs[channel] = program }
                    case 0xD0:
                        try track.skip(1)
                    default:
                        throw MIDIFileError.truncated
                    }
                }
            }
            // Close notes that never got a note-off at the end of the track.
            for key in open.keys.sorted() {
                while let start = open[key]?.first?.start {
                    close(channel: key >> 8, pitch: key & 0xFF, at: max(tick, start + ticksPerQuarter / 4))
                }
            }

            for channel in channelOrder {
                let key = PartKey(track: trackIndex, channel: channel)
                if parts[key] == nil { partOrder.append(key) }
                var part = parts[key] ?? Part(name: trackName, program: programs[channel], volume: volumes[channel])
                part.notes += notesByChannel[channel] ?? []
                part.splitsTrack = channelOrder.count > 1
                parts[key] = part
            }
        }

        song.tracks = partOrder.compactMap { key in
            guard let part = parts[key], !part.notes.isEmpty else { return nil }
            let instrument: Instrument = key.channel == 9 ? .drumKit : .closest(toProgram: part.program ?? 0)
            var name = part.name ?? instrument.name
            if part.splitsTrack, part.name != nil { name += " (Ch \(key.channel + 1))" }
            let notes = part.notes.sorted { ($0.start, $0.pitch) < ($1.start, $1.pitch) }
            return Track(name: name, instrument: instrument, notes: notes,
                         volume: part.volume.map { Double($0) / 127 } ?? 0.8)
        }
        guard !song.tracks.isEmpty else { throw MIDIFileError.noNotes }
        guard song.end <= Song.latestEnd else { throw MIDIFileError.tooLong }
        return song
    }

    /// Notes of one key that haven't ended yet, oldest first.
    private struct OpenNotes {
        var notes: [(start: Int, velocity: Int)] = []
        private var next = 0
        var first: (start: Int, velocity: Int)? { next < notes.count ? notes[next] : nil }

        mutating func popFirst() -> (start: Int, velocity: Int)? {
            guard let first else { return nil }
            next += 1
            if next == notes.count { notes.removeAll(keepingCapacity: true); next = 0 }
            return first
        }
    }

    private struct PartKey: Hashable { var track: Int; var channel: Int }
    private struct Part {
        var name: String?
        var program: Int?
        var volume: Int?
        var notes: [Note] = []
        var splitsTrack = false
    }

    // MARK: Writing

    /// MIDI channel (0-based) for each track: drums on channel 10, the rest in order, skipping 10.
    public static func channels(for song: Song) -> [Int] {
        var next = 0
        return song.tracks.map { track in
            if track.instrument.isDrums { return 9 }
            let channel = next == 9 ? 10 : next
            next = channel + 1 >= 16 ? 0 : channel + 1
            return channel
        }
    }

    public static func write(_ song: Song, options: MIDIWriteOptions = MIDIWriteOptions()) -> Data {
        var file = [UInt8]()
        file += Array("MThd".utf8)
        file += uint32(6)
        file += uint16(1)
        file += uint16(UInt16(1 + song.tracks.count + options.clickTrackCount))
        file += uint16(UInt16(min(song.ticksPerQuarter, 0x7FFF)))

        // Conductor track: tempo, time signature, key.
        var conductor: [Event] = []
        let micros = Int((60_000_000 / song.tempo).rounded())
        conductor.append(Event(tick: 0, order: 0, bytes: [0xFF, 0x51, 0x03, UInt8(micros >> 16 & 0xFF),
                                                           UInt8(micros >> 8 & 0xFF), UInt8(micros & 0xFF)]))
        let unitPower = UInt8(song.timeSignature.unit.trailingZeroBitCount)
        conductor.append(Event(tick: 0, order: 0, bytes: [0xFF, 0x58, 0x04, UInt8(song.timeSignature.beats), unitPower, 24, 8]))
        conductor.append(Event(tick: 0, order: 0, bytes: [0xFF, 0x59, 0x02, UInt8(bitPattern: Int8(sharps(for: song.key))),
                                                           song.key.mode == .minor ? 1 : 0]))
        let end = song.minimumEnd > 0 ? song.minimumEnd + options.tickOffset : 0
        file += chunk(conductor, lasting: end)

        let channels = channels(for: song)
        for (index, track) in song.tracks.enumerated() {
            let channel = UInt8(channels[index])
            var events: [Event] = []
            events.reserveCapacity(track.notes.count * 2 + 3)
            events.append(Event(tick: 0, order: 0, bytes: [0xFF, 0x03] + variableLength(track.name.utf8.count) + Array(track.name.utf8)))
            if !track.instrument.isDrums {
                events.append(Event(tick: 0, order: 1, bytes: [0xC0 | channel, UInt8(track.instrument.program)]))
            }
            events.append(Event(tick: 0, order: 1, bytes: [0xB0 | channel, 7, UInt8((track.volume * 127).rounded())]))
            for note in track.notes {
                let start = note.start + options.tickOffset
                events.append(Event(tick: start, order: 3, note: (0x90 | channel, UInt8(note.pitch), UInt8(note.velocity))))
                events.append(Event(tick: start + note.duration, order: 2, note: (0x80 | channel, UInt8(note.pitch), 0)))
            }
            file += chunk(events, lasting: end)
        }

        if let length = options.metronomeLength {
            func name(_ text: String) -> Event {
                Event(tick: 0, order: 0, bytes: [0xFF, 0x03] + variableLength(text.utf8.count) + Array(text.utf8))
            }
            var countIn: [Event] = [name("Count-in")]
            var clicks: [Event] = [name("Metronome")]
            let separate = options.clickTrackCount == 2
            let beat = song.ticksPerBeat, perBar = song.timeSignature.beats
            var tick = 0, count = 0
            while tick < length, count < maximumClicks {
                let accent = count % perBar == 0
                let pitch = UInt8(accent ? MIDIWriteOptions.accentClick : MIDIWriteOptions.click)
                let on = Event(tick: tick, order: 3, note: (0x99, pitch, accent ? 120 : 85))
                let off = Event(tick: tick + max(1, song.ticksPerQuarter / 8), order: 2, note: (0x89, pitch, 0))
                if separate && tick < options.tickOffset { countIn += [on, off] } else { clicks += [on, off] }
                tick += beat
                count += 1
            }
            if separate { file += chunk(countIn) }
            file += chunk(clicks)
        }
        return Data(file)
    }

    /// Number of sharps (positive) or flats (negative) in a key signature.
    static func sharps(for key: MusicalKey) -> Int {
        let candidates = (-7...7).filter { ((($0 * 7) + (key.mode == .minor ? 9 : 0)) % 12 + 12) % 12 == key.tonic }
        if key.prefersFlats { return candidates.filter { $0 <= 0 }.max() ?? candidates[0] }
        return candidates.min { abs($0) < abs($1) } ?? 0
    }

    /// Days of clicks. A damaged song that never seems to end can't fill the memory with them.
    private static let maximumClicks = 1_000_000

    private struct Event {
        var tick: Int
        /// Sort order within one tick: meta, then setup, then note-offs, then note-ons.
        var order: Int
        /// A note-on or note-off. Songs have many, and an array for each one would be slow.
        var note: (UInt8, UInt8, UInt8) = (0, 0, 0)
        /// Any other event.
        var bytes: [UInt8] = []
        /// Where it was added, to keep that order within one tick.
        var position = 0
    }

    /// A track chunk that ends after its last event, or at `end` when that's later.
    private static func chunk(_ events: [Event], lasting end: Int = 0) -> [UInt8] {
        var sorted = events
        for i in sorted.indices { sorted[i].position = i }
        sorted.sort { ($0.tick, $0.order, $0.position) < ($1.tick, $1.order, $1.position) }
        var body = [UInt8]()
        body.reserveCapacity(sorted.count * 5 + 64)
        var last = 0
        for event in sorted {
            appendDelta(event.tick - last, to: &body)
            if event.bytes.isEmpty {
                body.append(event.note.0)
                body.append(event.note.1)
                body.append(event.note.2)
            } else {
                body += event.bytes
            }
            last = event.tick
        }
        appendDelta(end - last, to: &body)
        body += [0xFF, 0x2F, 0x00]
        return Array("MTrk".utf8) + uint32(UInt32(body.count)) + body
    }

    /// The time since the last event. A MIDI file can't hold a longer one than four bytes, so empty texts split it up.
    private static func appendDelta(_ delta: Int, to body: inout [UInt8]) {
        let longest = 0x0FFF_FFFF
        var delta = max(0, delta)
        while delta > longest {
            body += variableLength(longest) + [0xFF, 0x01, 0x00]
            delta -= longest
        }
        if delta < 0x80 { body.append(UInt8(delta)) } else { body += variableLength(delta) }
    }

    static func variableLength(_ value: Int) -> [UInt8] {
        var value = max(0, value)
        var bytes = [UInt8(value & 0x7F)]
        value >>= 7
        while value > 0 {
            bytes.insert(UInt8(value & 0x7F) | 0x80, at: 0)
            value >>= 7
        }
        return bytes
    }

    private static func uint32(_ value: UInt32) -> [UInt8] {
        [UInt8(value >> 24 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)]
    }

    private static func uint16(_ value: UInt16) -> [UInt8] { [UInt8(value >> 8), UInt8(value & 0xFF)] }
}

private struct ByteReader {
    let bytes: [UInt8]
    var index = 0

    var remaining: Int { bytes.count - index }

    mutating func byte() throws -> UInt8 {
        guard index < bytes.count else { throw MIDIFileError.truncated }
        defer { index += 1 }
        return bytes[index]
    }

    mutating func take(_ count: Int) throws -> [UInt8] {
        guard count >= 0, count <= remaining else { throw MIDIFileError.truncated }
        defer { index += count }
        return Array(bytes[index..<(index + count)])
    }

    mutating func skip(_ count: Int) throws {
        guard count >= 0, count <= remaining else { throw MIDIFileError.truncated }
        index += count
    }

    mutating func ascii(_ count: Int) throws -> String { String(decoding: try take(count), as: UTF8.self) }

    mutating func uint32() throws -> UInt32 {
        try take(4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    mutating func uint16() throws -> UInt16 {
        try take(2).reduce(0) { $0 << 8 | UInt16($1) }
    }

    mutating func variableLength() throws -> Int {
        var value = 0
        for _ in 0..<4 {
            let byte = try byte()
            value = value << 7 | Int(byte & 0x7F)
            if byte & 0x80 == 0 { return value }
        }
        throw MIDIFileError.truncated
    }
}
