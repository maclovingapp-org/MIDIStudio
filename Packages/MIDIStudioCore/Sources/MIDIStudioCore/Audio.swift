@preconcurrency import AVFoundation
import AudioToolbox
import Foundation

/// Apple's General MIDI sound bank, built into macOS. Nothing to download.
public enum SoundBank {
    public static let url = URL(fileURLWithPath: "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")

    public static var isAvailable: Bool { FileManager.default.isReadableFile(atPath: url.path) }

    public static func load(_ instrument: Instrument, into sampler: AVAudioUnitSampler) throws {
        try AudioSetup.locked {
            try sampler.loadSoundBankInstrument(
                at: url,
                program: UInt8(instrument.program),
                bankMSB: UInt8(instrument.isDrums ? kAUSampler_DefaultPercussionBankMSB : kAUSampler_DefaultMelodicBankMSB),
                bankLSB: UInt8(kAUSampler_DefaultBankLSB))
        }
    }
}

/// CoreAudio aborts when two engines initialize at the same moment (an export starting while playback starts, or
/// two exports) or one is torn down meanwhile. Everything that changes an engine takes this lock; rendering itself
/// runs in parallel.
enum AudioSetup {
    /// Recursive, because setting up an engine also loads sound banks.
    private static let lock = NSRecursiveLock()

    static func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}

// MARK: - Live playback

/// Plays a song through one sampler per track, and plays notes live from the keyboards. Runs on the main actor.
@MainActor
public final class PlaybackEngine {
    public let engine = AVAudioEngine()
    private var samplers: [Track.ID: (sampler: AVAudioUnitSampler, instrument: Instrument)] = [:]
    let metronome = AVAudioUnitSampler()
    private var sequencer: AVAudioSequencer?
    /// Song ticks before sequence ticks (the count-in).
    private var tickOffset = 0
    private var ticksPerQuarter = 480
    private var sequenceTrackIDs: [Track.ID] = []
    /// The sequencer track that holds the song's first track. AVAudioSequencer keeps the conductor track (time and key
    /// signatures) as a track of its own ahead of the song's tracks.
    private var firstSongTrack = 0
    /// The click track of the song that is playing (the count-in has its own track and always clicks).
    private var clickTrack: AVMusicTrack?
    private var sounding: [Track.ID: Set<Int>] = [:]

    public private(set) var isPlaying = false
    public private(set) var lastError: Error?

    /// `offline` never opens the Mac's audio device: the sound is only made when somebody renders it (tests).
    public init(offline: Bool = false) {
        AudioSetup.locked {
            if offline, let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) {
                do { try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1024) } catch { lastError = error }
            }
            engine.attach(metronome)
            engine.connect(metronome, to: engine.mainMixerNode, format: nil)
        }
        metronome.volume = 0.7
        do {
            try SoundBank.load(.drumKit, into: metronome)
        } catch { lastError = error }
    }

    /// Starts the audio engine if it isn't running.
    public func start() throws {
        if !engine.isRunning {
            try AudioSetup.locked {
                engine.prepare()
                try engine.start()
            }
        }
    }

    /// Makes one sampler per track with the track's instrument and volume, and drops samplers of removed tracks.
    public func sync(_ song: Song) {
        let ids = Set(song.tracks.map(\.id))
        for (id, entry) in samplers where !ids.contains(id) {
            AudioSetup.locked {
                entry.sampler.reset()
                engine.disconnectNodeOutput(entry.sampler)
                engine.detach(entry.sampler)
            }
            samplers[id] = nil
        }
        for track in song.tracks {
            let sampler: AVAudioUnitSampler
            if let entry = samplers[track.id] {
                sampler = entry.sampler
                if entry.instrument != track.instrument {
                    loadInstrument(track.instrument, into: sampler)
                    samplers[track.id] = (sampler, track.instrument)
                }
            } else {
                sampler = AVAudioUnitSampler()
                AudioSetup.locked {
                    engine.attach(sampler)
                    engine.connect(sampler, to: engine.mainMixerNode, format: nil)
                }
                loadInstrument(track.instrument, into: sampler)
                samplers[track.id] = (sampler, track.instrument)
            }
            sampler.volume = Float(track.volume)
        }
        updateMutes(song)
    }

    /// The sampler that plays a track (for tests).
    func sampler(for track: Track.ID) -> AVAudioUnitSampler? { samplers[track]?.sampler }

    private func loadInstrument(_ instrument: Instrument, into sampler: AVAudioUnitSampler) {
        do { try SoundBank.load(instrument, into: sampler) } catch { lastError = error }
    }

    /// Applies mute and solo to a song that is playing.
    public func updateMutes(_ song: Song) {
        guard let sequencer else { return }
        let tracks = sequencer.tracks
        for (index, id) in sequenceTrackIDs.enumerated() where firstSongTrack + index < tracks.count {
            guard let track = song.tracks.first(where: { $0.id == id }) else { continue }
            tracks[firstSongTrack + index].isMuted = !song.isAudible(track)
        }
    }

    /// Plays the song from `tick`, with the metronome on or off (``setMetronome(_:)`` changes it while playing).
    /// With a count-in, the sequence starts `countIn` ticks earlier and clicks through it either way.
    public func play(_ song: Song, from tick: Int, metronome: Bool, countIn: Int = 0, length: Int? = nil) throws {
        stopSequencer(fading: false)
        sync(song)
        let wasRunning = engine.isRunning
        try start()
        ticksPerQuarter = song.ticksPerQuarter
        tickOffset = countIn
        let end = (length ?? max(song.end, tick + song.ticksPerBar)) + countIn + song.ticksPerBar
        let options = MIDIWriteOptions(metronomeLength: end, tickOffset: countIn, separateCountIn: true)
        let data = MIDIFile.write(song, options: options)
        let sequencer = AVAudioSequencer(audioEngine: engine)
        try sequencer.load(from: data, options: [])
        sequenceTrackIDs = song.tracks.map(\.id)
        // Match tracks from the end: the song's tracks, then the click tracks, come last. Anything before them (the
        // conductor track) has no notes. Matching from the start sent every track to the next track's sampler and
        // the last one to the metronome's drum kit.
        let tracks = sequencer.tracks
        firstSongTrack = tracks.count - song.tracks.count - options.clickTrackCount
        guard firstSongTrack >= 0 else { throw PlaybackError.tracksMissing }
        for (position, sequenceTrack) in tracks.enumerated() {
            let index = position - firstSongTrack
            if index < 0 { continue }
            if index < song.tracks.count {
                sequenceTrack.destinationAudioUnit = samplers[song.tracks[index].id]?.sampler
                sequenceTrack.isMuted = !song.isAudible(song.tracks[index])
            } else {
                sequenceTrack.destinationAudioUnit = self.metronome
            }
        }
        clickTrack = tracks.last
        clickTrack?.isMuted = !metronome
        self.sequencer = sequencer
        waitForNotesOff(wasRunning: wasRunning)
        sequencer.currentPositionInBeats = Double(tick) / Double(song.ticksPerQuarter)
        try AudioSetup.locked {
            sequencer.prepareToPlay()
            try sequencer.start()
        }
        isPlaying = true
    }

    /// Where playback is, in song ticks (negative during a count-in).
    public var currentTick: Int? {
        guard isPlaying, let sequencer else { return nil }
        return Int(sequencer.currentPositionInBeats * Double(ticksPerQuarter)) - tickOffset
    }

    public func stop() {
        stopSequencer(fading: true)
        allNotesOff()
    }

    /// Lets the audio hardware go while another song plays. The next note or playback starts it again.
    public func rest() {
        guard engine.isRunning else { return }
        AudioSetup.locked { engine.pause() }
    }

    /// Stops everything for good, before the song's window goes away.
    public func shutDown() {
        stop()
        AudioSetup.locked { engine.stop() }
    }

    /// Turns the clicks on or off while the song plays. The count-in keeps clicking.
    public func setMetronome(_ on: Bool) {
        guard let clickTrack, clickTrack.isMuted == on else { return }
        clickTrack.isMuted = !on
        // A click already sounding finishes on its own: they are short.
    }

    /// Whether the metronome clicks right now (for tests).
    public var isMetronomeOn: Bool { clickTrack.map { !$0.isMuted } ?? false }

    /// `fading` lets the notes ring out, else they end at once.
    private func stopSequencer(fading: Bool) {
        sequencer?.stop()
        sequencer = nil
        clickTrack = nil
        isPlaying = false
        guard fading, engine.isRunning, !engine.isInManualRenderingMode else {
            for entry in samplers.values { entry.sampler.reset() }
            return
        }
        // All Notes Off on every channel: the sequence plays each track on its own MIDI channel.
        for entry in samplers.values {
            for channel in 0..<16 { entry.sampler.sendController(123, withValue: 0, onChannel: UInt8(channel)) }
        }
        notesOffSent = .now
    }

    /// When All Notes Off was last sent. The samplers act on it with the next stretch of sound they make.
    private var notesOffSent: ContinuousClock.Instant?

    /// Starting before the samplers acted on All Notes Off would silence the notes at the very start, as going back to
    /// the start of a playing song did. An engine that was paused meanwhile acts on it once it runs again.
    private func waitForNotesOff(wasRunning: Bool) {
        guard let sent = notesOffSent else { return }
        notesOffSent = nil
        let ready = (wasRunning ? sent : .now) + .milliseconds(60)
        let left = ContinuousClock.now.duration(to: ready)
        if left > .zero { Thread.sleep(forTimeInterval: left / .seconds(1)) }
    }

    // MARK: Live notes

    public func noteOn(_ pitch: Int, velocity: Int, track: Track.ID) {
        guard let sampler = samplers[track]?.sampler else { return }
        try? start()
        sampler.startNote(UInt8(pitch.clamped(to: 0...127)), withVelocity: UInt8(velocity.clamped(to: 1...127)), onChannel: 0)
        sounding[track, default: []].insert(pitch)
    }

    public func noteOff(_ pitch: Int, track: Track.ID) {
        samplers[track]?.sampler.stopNote(UInt8(pitch.clamped(to: 0...127)), onChannel: 0)
        sounding[track]?.remove(pitch)
    }

    public func allNotesOff() {
        for (track, pitches) in sounding {
            for pitch in pitches { samplers[track]?.sampler.stopNote(UInt8(pitch), onChannel: 0) }
        }
        sounding = [:]
    }

    /// Plays one metronome click now (used by tests and the count-in preview).
    public func click(accent: Bool) {
        try? start()
        let pitch = UInt8(accent ? MIDIWriteOptions.accentClick : MIDIWriteOptions.click)
        metronome.startNote(pitch, withVelocity: accent ? 120 : 85, onChannel: 9)
    }

    /// The number of song tracks whose notes go to that track's own sampler during playback (for tests).
    public var routedTrackCount: Int {
        guard let sequencer else { return 0 }
        let tracks = sequencer.tracks
        return sequenceTrackIDs.enumerated().filter { index, id in
            let position = firstSongTrack + index
            guard position < tracks.count, let sampler = samplers[id]?.sampler else { return false }
            return tracks[position].destinationAudioUnit === sampler
        }.count
    }
}

public enum PlaybackError: LocalizedError {
    case tracksMissing

    public var errorDescription: String? {
        switch self {
        case .tracksMissing: "The song couldn’t be prepared for playback."
        }
    }
}

// MARK: - Audio export

public enum AudioRenderError: LocalizedError {
    case nothingToRender
    case cancelled
    case encoder
    case engine

    public var errorDescription: String? {
        switch self {
        case .nothingToRender: "There are no notes to export. Unmute a track or add notes first."
        case .cancelled: "The export was cancelled."
        case .encoder: "The audio couldn’t be encoded."
        case .engine: "macOS stopped making the audio before the end of the song. Try again."
        }
    }
}

/// Renders a song to an audio file faster than real time, with the same instruments as playback.
public enum AudioRenderer {
    /// `progress` gets 0...1 and returns false to cancel. Muted tracks are left out; soloed tracks play alone.
    /// A file that's already at `url` is only replaced once the new one is complete.
    public static func render(_ song: Song, to url: URL, format: AudioFormat, sampleRate: Double = 44_100,
                              progress: (Double) -> Bool = { _ in true }) throws {
        let staging = try stagingFolder(for: url)
        defer { try? FileManager.default.removeItem(at: staging) }
        let file = staging.appending(path: "export." + format.fileExtension)
        try write(song, to: file, format: format, sampleRate: sampleRate, progress: progress)
        try place(file, at: url)
    }

    /// A new folder for unfinished files, on the same disk as `url` where possible.
    private static func stagingFolder(for url: URL) throws -> URL {
        if let folder = try? FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true) {
            return folder
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Moves a finished file to its place, over the one that's there.
    private static func place(_ file: URL, at url: URL) throws {
        let files = FileManager.default
        guard files.fileExists(atPath: url.path(percentEncoded: false)) else { return try files.moveItem(at: file, to: url) }
        if (try? files.replaceItemAt(url, withItemAt: file)) == nil {
            try files.removeItem(at: url)
            try files.moveItem(at: file, to: url)
        }
    }

    /// `lastTick` makes the file last at least until then, so separate track files line up.
    private static func write(_ song: Song, to url: URL, format: AudioFormat, sampleRate: Double = 44_100,
                              lastTick: Int? = nil, progress: (Double) -> Bool) throws {
        let tracks = song.tracks.filter { song.isAudible($0) && !$0.notes.isEmpty }
        guard !tracks.isEmpty else { throw AudioRenderError.nothingToRender }

        let block: AVAudioFrameCount = 128
        guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            throw AudioRenderError.nothingToRender
        }
        let engine = AVAudioEngine()
        var samplers: [AVAudioUnitSampler] = []
        defer { AudioSetup.locked { engine.stop() } }
        try AudioSetup.locked {
            try engine.enableManualRenderingMode(.offline, format: renderFormat, maximumFrameCount: 4096)
            for track in tracks {
                let sampler = AVAudioUnitSampler()
                engine.attach(sampler)
                engine.connect(sampler, to: engine.mainMixerNode, format: nil)
                sampler.volume = Float(track.volume)
                samplers.append(sampler)
            }
            engine.mainMixerNode.outputVolume = 0.9
            try engine.start()
        }
        for (sampler, track) in zip(samplers, tracks) { try SoundBank.load(track.instrument, into: sampler) }

        // Every note-on and note-off as a frame position. Note-offs sort before note-ons at the same frame.
        struct Event { var frame: AVAudioFramePosition; var on: Bool; var sampler: Int; var pitch: UInt8; var velocity: UInt8 }
        func frame(_ tick: Int) -> AVAudioFramePosition { AVAudioFramePosition((song.seconds(forTicks: tick) * sampleRate).rounded()) }
        var events: [Event] = []
        for (index, track) in tracks.enumerated() {
            for note in track.notes {
                events.append(Event(frame: frame(note.start), on: true, sampler: index, pitch: UInt8(note.pitch), velocity: UInt8(note.velocity)))
                events.append(Event(frame: frame(note.end), on: false, sampler: index, pitch: UInt8(note.pitch), velocity: 0))
            }
        }
        events.sort { ($0.frame, $0.on ? 1 : 0) < ($1.frame, $1.on ? 1 : 0) }
        let tail = AVAudioFramePosition(2.5 * sampleRate)
        let totalFrames = max(events.last?.frame ?? 0, frame(lastTick ?? 0), frame(song.minimumEnd)) + tail

        let sink: any AudioSink = if let settings = format.fileSettings(sampleRate: sampleRate) {
            try SystemAudioSink(url: url, settings: settings)
        } else {
            try MP3Sink(url: url, sampleRate: sampleRate)
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: block) else {
            throw AudioRenderError.nothingToRender
        }

        var next = 0
        var position: AVAudioFramePosition = 0
        var lastReport = 0.0
        var retries = 0
        while position < totalFrames {
            while next < events.count, events[next].frame < position + AVAudioFramePosition(block) {
                let event = events[next]
                if event.on {
                    samplers[event.sampler].startNote(event.pitch, withVelocity: event.velocity, onChannel: 0)
                } else {
                    samplers[event.sampler].stopNote(event.pitch, onChannel: 0)
                }
                next += 1
            }
            let frames = AVAudioFrameCount(min(AVAudioFramePosition(block), totalFrames - position))
            let status = try engine.renderOffline(frames, to: buffer)
            guard status == .success else {
                // The engine can be busy for a moment. Anything else would leave a file that ends too early.
                guard status == .cannotDoInCurrentContext, retries < 500 else { throw AudioRenderError.engine }
                retries += 1
                Thread.sleep(forTimeInterval: 0.002)
                continue
            }
            retries = 0
            try sink.write(buffer)
            position += AVAudioFramePosition(frames)
            let fraction = Double(position) / Double(totalFrames)
            if fraction - lastReport >= 0.01 || position >= totalFrames {
                lastReport = fraction
                if !progress(fraction) { throw AudioRenderError.cancelled }
            }
        }
        try sink.finish()
    }

    /// Renders every audible track to its own file in `folder`, all equally long. Returns the files.
    @discardableResult
    public static func renderTracks(_ song: Song, to folder: URL, format: AudioFormat,
                                    progress: (Double) -> Bool = { _ in true }) throws -> [URL] {
        let tracks = song.tracks.filter { song.isAudible($0) && !$0.notes.isEmpty }
        guard !tracks.isEmpty else { throw AudioRenderError.nothingToRender }
        let lastTick = tracks.map(\.end).max()
        let isNewFolder = !FileManager.default.fileExists(atPath: folder.path(percentEncoded: false))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            let staging = try stagingFolder(for: folder)
            defer { try? FileManager.default.removeItem(at: staging) }
            let names = tracks.enumerated().map { fileName(for: $1, number: $0 + 1) + "." + format.fileExtension }
            for (index, track) in tracks.enumerated() {
                var solo = song
                solo.tracks = [track]
                try write(solo, to: staging.appending(path: names[index]), format: format, lastTick: lastTick) {
                    progress((Double(index) + $0) / Double(tracks.count))
                }
            }
            return try names.map { name in
                let url = folder.appending(path: name)
                try place(staging.appending(path: name), at: url)
                return url
            }
        } catch {
            if isNewFolder { try? FileManager.default.removeItem(at: folder) }
            throw error
        }
    }

    /// "01 Melody", without characters a file name can’t have.
    static func fileName(for track: Track, number: Int) -> String {
        let name = track.name.components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters))
            .joined(separator: "-").trimmingCharacters(in: .whitespaces).prefix(80)
        let digits = number < 10 ? "0\(number)" : "\(number)"
        return name.isEmpty ? digits : "\(digits) \(name)"
    }
}
