import AVFoundation
import CLame
import Foundation

/// Where rendered audio goes.
protocol AudioSink {
    func write(_ buffer: AVAudioPCMBuffer) throws
    func finish() throws
}

/// WAV, AIFF, FLAC and M4A, written by macOS.
final class SystemAudioSink: AudioSink {
    private let file: AVAudioFile

    init(url: URL, settings: [String: Any]) throws {
        file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
    }

    func write(_ buffer: AVAudioPCMBuffer) throws { try file.write(from: buffer) }
    func finish() { file.close() }
}

/// MP3 at 320 kbps, written with LAME.
final class MP3Sink: AudioSink {
    private let lame: OpaquePointer
    private let handle: FileHandle
    private var output = [UInt8](repeating: 0, count: 16_384)

    init(url: URL, sampleRate: Double) throws {
        guard let lame = lame_init() else { throw AudioRenderError.encoder }
        lame_set_num_channels(lame, 2)
        lame_set_in_samplerate(lame, Int32(sampleRate))
        lame_set_out_samplerate(lame, Int32(sampleRate))
        lame_set_brate(lame, 320)
        lame_set_quality(lame, 2)
        lame_set_bWriteVbrTag(lame, 1)
        guard lame_init_params(lame) >= 0 else {
            lame_close(lame)
            throw AudioRenderError.encoder
        }
        do {
            try Data().write(to: url)
            handle = try FileHandle(forUpdating: url)
        } catch {
            lame_close(lame)
            throw error
        }
        self.lame = lame
    }

    deinit {
        lame_close(lame)
        try? handle.close()
    }

    func write(_ buffer: AVAudioPCMBuffer) throws {
        guard let channels = buffer.floatChannelData else { throw AudioRenderError.encoder }
        let frames = Int(buffer.frameLength)
        let needed = frames * 5 / 4 + 7200
        if output.count < needed { output = [UInt8](repeating: 0, count: needed) }
        try append(lame_encode_buffer_ieee_float(lame, channels[0], channels[1], Int32(frames), &output, Int32(output.count)))
    }

    func finish() throws {
        try append(lame_encode_flush(lame, &output, Int32(output.count)))
        // The first frame holds the exact length, known only now, so players show the right time.
        let size = lame_get_lametag_frame(lame, &output, output.count)
        if size > 0, size <= output.count {
            try handle.seek(toOffset: 0)
            try handle.write(contentsOf: output[0..<size])
        }
        try handle.close()
    }

    private func append(_ count: Int32) throws {
        guard count >= 0 else { throw AudioRenderError.encoder }
        if count > 0 { try handle.write(contentsOf: output[0..<Int(count)]) }
    }
}
