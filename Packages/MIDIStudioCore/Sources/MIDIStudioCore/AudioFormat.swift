import AVFoundation

/// The audio files a song can be exported as.
public enum AudioFormat: String, CaseIterable, Codable, Sendable, Identifiable {
    case wav
    case aiff
    case flac
    case m4a
    case mp3

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .wav: "WAV"
        case .aiff: "AIFF"
        case .flac: "FLAC"
        case .m4a: "M4A (AAC)"
        case .mp3: "MP3"
        }
    }

    public var fileExtension: String { rawValue }

    /// Settings for `AVAudioFile`, or nil for MP3, which macOS can’t write.
    func fileSettings(sampleRate: Double) -> [String: Any]? {
        var settings: [String: Any] = [AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2]
        switch self {
        case .wav, .aiff:
            settings[AVFormatIDKey] = kAudioFormatLinearPCM
            settings[AVLinearPCMBitDepthKey] = 24
            settings[AVLinearPCMIsFloatKey] = false
            settings[AVLinearPCMIsBigEndianKey] = self == .aiff
        case .flac:
            settings[AVFormatIDKey] = kAudioFormatFLAC
            settings[AVEncoderBitDepthHintKey] = 24
        case .m4a:
            settings[AVFormatIDKey] = kAudioFormatMPEG4AAC
            settings[AVEncoderBitRateKey] = 256_000
        case .mp3:
            return nil
        }
        return settings
    }
}
