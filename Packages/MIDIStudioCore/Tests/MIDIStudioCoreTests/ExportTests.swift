import AVFoundation
@testable import MIDIStudioCore
import Testing

struct ExportTests {
    private func song() -> Song {
        Song(tracks: [
            Track(name: "Keys / Left", notes: [Note(pitch: 60, start: 0, duration: 480)]),
            Track(name: "Pad", instrument: .strings, notes: [Note(pitch: 64, start: 960, duration: 960)]),
            Track(name: "Silent", notes: [Note(pitch: 64, start: 0, duration: 9600)], isMuted: true),
            Track(name: "Empty")
        ])
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Every format opens again, lasts as long as the song, and has sound in it.
    @Test(arguments: AudioFormat.allCases)
    func formatsReadBack(format: AudioFormat) throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "song.\(format.fileExtension)")
        try AudioRenderer.render(song(), to: url, format: format)
        let file = try AVAudioFile(forReading: url)
        let seconds = Double(file.length) / file.processingFormat.sampleRate
        #expect(abs(seconds - 4.5) < 0.1, "\(format): \(seconds)")   // 2 s of notes and 2.5 s of tail
        let expected: AudioFormatID = switch format {
        case .wav, .aiff: kAudioFormatLinearPCM
        case .flac: kAudioFormatFLAC
        case .m4a: kAudioFormatMPEG4AAC
        case .mp3: kAudioFormatMPEGLayer3
        }
        #expect(file.fileFormat.streamDescription.pointee.mFormatID == expected)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 22_050))
        try file.read(into: buffer, frameCount: 22_050)
        let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        #expect(samples.map(abs).max()! > 0.01)
    }

    /// Silence added after the song is in the exported audio, also in a file per track.
    @Test func silenceAtTheEnd() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var song = song()
        song.tracks.remove(at: 2)       // The long muted one
        song.addBars(3, .after, of: song.tracks[0].id)
        let url = folder.appending(path: "song.wav")
        try AudioRenderer.render(song, to: url, format: .wav)
        let files = try AudioRenderer.renderTracks(song, to: folder.appending(path: "Tracks"), format: .wav)
        for url in [url] + files {
            let file = try AVAudioFile(forReading: url)
            #expect(abs(Double(file.length) / file.processingFormat.sampleRate - 10.5) < 0.1)     // 2 + 6 + 2.5 s
        }
    }

    @Test func tracksAsSeparateFiles() throws {
        let folder = try folder().appending(path: "Song Tracks")
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        var last = 0.0
        let files = try AudioRenderer.renderTracks(song(), to: folder, format: .wav) { last = $0; return true }
        #expect(files.map(\.lastPathComponent) == ["01 Keys - Left.wav", "02 Pad.wav"])
        #expect(try Set(files.map { try AVAudioFile(forReading: $0).length }).count == 1)
        #expect(last == 1)
    }

    @Test func cancellingLeavesNoFiles() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(throws: AudioRenderError.self) {
            try AudioRenderer.renderTracks(song(), to: folder, format: .mp3) { $0 < 0.7 }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
        // A folder made for the export goes too.
        let new = folder.appending(path: "Tracks")
        #expect(throws: AudioRenderError.self) { try AudioRenderer.renderTracks(song(), to: new, format: .wav) { $0 < 0.7 } }
        #expect(!FileManager.default.fileExists(atPath: new.path))
    }

    /// Exporting over a file keeps it until the new one is complete.
    @Test func cancellingKeepsTheOldFile() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "song.wav")
        let old = Data("the file from last week".utf8)
        try old.write(to: url)
        #expect(throws: AudioRenderError.self) { try AudioRenderer.render(song(), to: url, format: .wav) { $0 < 0.5 } }
        #expect(try Data(contentsOf: url) == old)
        try AudioRenderer.render(song(), to: url, format: .wav)
        #expect(try AVAudioFile(forReading: url).length > 44_100)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["song.wav"])
    }
}

extension ExportTests {
    /// Exports starting and finishing at the same time as each other used to abort inside CoreAudio.
    @Test func exportsCanOverlap() async throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let song = song()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for n in 0..<16 {
                group.addTask { try AudioRenderer.render(song, to: folder.appending(path: "\(n).wav"), format: .wav) }
            }
            try await group.waitForAll()
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 16)
    }
}
