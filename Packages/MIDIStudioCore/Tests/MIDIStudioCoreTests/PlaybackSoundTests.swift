@preconcurrency import AVFoundation
import Foundation
@testable import MIDIStudioCore
import Testing

/// Renders playback offline and checks what each track actually sounds like.
@MainActor @Suite(.serialized) struct PlaybackSoundTests {
    private static let sampleRate = 44_100.0

    private func makeEngine() throws -> PlaybackEngine {
        let playback = PlaybackEngine(offline: true)
        try #require(playback.engine.isInManualRenderingMode)
        return playback
    }

    private func render(_ playback: PlaybackEngine, seconds: Double = 0.5) throws -> [Float] {
        let engine = playback.engine
        let chunk = try #require(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 1024))
        var samples: [Float] = []
        let total = Int(Self.sampleRate * seconds)
        while samples.count < total {
            guard try engine.renderOffline(AVAudioFrameCount(min(1024, total - samples.count)), to: chunk) == .success else { break }
            samples += UnsafeBufferPointer(start: chunk.floatChannelData![0], count: Int(chunk.frameLength))
        }
        return samples
    }

    /// Loudness and the share of each of the first six harmonics of C4: enough to tell a piano from a drum.
    private func fingerprint(_ samples: [Float]) -> (rms: Double, harmonics: [Double]) {
        let rms = (samples.reduce(0) { $0 + Double($1 * $1) } / Double(max(samples.count, 1))).squareRoot()
        let magnitudes = (1...6).map { harmonic -> Double in
            let frequency = 261.63 * Double(harmonic)
            var re = 0.0, im = 0.0
            for (i, sample) in samples.prefix(22_050).enumerated() {
                let angle = 2 * Double.pi * frequency * Double(i) / Self.sampleRate
                re += Double(sample) * cos(angle)
                im -= Double(sample) * sin(angle)
            }
            return (re * re + im * im).squareRoot()
        }
        let total = max(magnitudes.reduce(0, +), 1e-9)
        return (rms, magnitudes.map { $0 / total })
    }

    private func expectSameSound(_ played: [Float], _ live: [Float], _ comment: Comment) {
        let a = fingerprint(played), b = fingerprint(live)
        #expect(b.rms > 0.001, "the live note is silent")
        #expect(a.rms > b.rms * 0.5 && a.rms < b.rms * 2, comment)
        let distance = zip(a.harmonics, b.harmonics).map { abs($0 - $1) }.reduce(0, +)
        #expect(distance < 0.3, comment)
    }

    /// C4 on the track at `index`; every other track is empty.
    private func song(_ instruments: [Instrument], noteOn index: Int) -> Song {
        var song = Song.empty()
        song.tracks = instruments.enumerated().map { i, instrument in
            Track(name: "Track \(i + 1)", instrument: instrument,
                  notes: i == index ? [Note(pitch: 60, start: 0, duration: 960)] : [])
        }
        return song
    }

    @Test(arguments: [
        ([Instrument.grandPiano], 0),
        ([Instrument.grandPiano, .strings, .guitar], 0),
        ([Instrument.grandPiano, .strings, .guitar], 2),
        ([Instrument.electricPiano, .synthLead], 1),
    ])
    func playedNotesUseTheirTracksInstrument(instruments: [Instrument], index: Int) throws {
        let song = song(instruments, noteOn: index)

        let live = try makeEngine()
        live.sync(song)
        try live.start()
        live.noteOn(60, velocity: 100, track: song.tracks[index].id)
        let liveSound = try render(live)

        for metronome in [false, true] {
            let played = try makeEngine()
            played.metronome.volume = 0   // the click track, if any, stays out of the comparison
            try played.play(song, from: 0, metronome: metronome)
            #expect(played.routedTrackCount == song.tracks.count)
            expectSameSound(try render(played), liveSound, "\(instruments[index].name), track \(index + 1), metronome \(metronome)")
        }
    }

    /// The app prepares the instruments when a song opens. Its first note used to stay silent then, and after a restart.
    @Test func theFirstNoteSoundsOnEveryPlay() throws {
        let song = song([.grandPiano, .strings], noteOn: 1)
        let playback = try makeEngine()
        playback.sync(song)
        for _ in 0..<3 {
            try playback.play(song, from: 0, metronome: false)
            #expect(rms(try render(playback, seconds: 0.5)) > 0.001)
        }
        playback.stop()
        _ = try render(playback, seconds: 3)
        #expect(rms(try render(playback, seconds: 0.5)) < 0.0001)
    }

    @Test func nothingReachesTheMetronomeWhenItIsOff() throws {
        let song = song([.grandPiano, .strings], noteOn: 1)
        let playback = try makeEngine()
        try playback.play(song, from: 0, metronome: false)
        for track in song.tracks { playback.sampler(for: track.id)?.volume = 0 }
        #expect(fingerprint(try render(playback)).rms < 0.0001)
    }

    private func rms(_ samples: [Float]) -> Double { fingerprint(samples).rms }

    @Test func metronomeSwitchWorksWhilePlaying() throws {
        let song = song([.grandPiano], noteOn: -1)   // no notes: only clicks can sound
        let playback = try makeEngine()
        try playback.play(song, from: 0, metronome: false, length: song.ticksPerBar * 8)
        #expect(!playback.isMetronomeOn)
        #expect(rms(try render(playback, seconds: 1)) < 0.0001)
        playback.setMetronome(true)
        #expect(playback.isMetronomeOn)
        #expect(rms(try render(playback, seconds: 1)) > 0.001)
        playback.setMetronome(false)
        _ = try render(playback, seconds: 0.5)   // a click that already started rings out
        #expect(rms(try render(playback, seconds: 1)) < 0.0001)
    }

    @Test func countInClicksWhenTheMetronomeIsOff() throws {
        let song = song([.grandPiano], noteOn: -1)
        let playback = try makeEngine()
        try playback.play(song, from: 0, metronome: false, countIn: song.ticksPerBar, length: song.ticksPerBar * 8)
        let bar = song.seconds(forTicks: song.ticksPerBar)
        #expect(rms(try render(playback, seconds: bar)) > 0.001)
        _ = try render(playback, seconds: 0.5)
        #expect(rms(try render(playback, seconds: 1.5)) < 0.0001)
    }
}
