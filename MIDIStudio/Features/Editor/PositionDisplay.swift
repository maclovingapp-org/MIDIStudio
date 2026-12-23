import MIDIStudioCore
import SwiftUI

/// The display: the play position as bar, beat and sixteenth, and as time, then the song's tempo, time signature and
/// key. While recording it also says so. Only this view and the piano roll follow the playhead, so playback redraws
/// nothing else.
struct PositionDisplay: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let song = model.song {
            let position = song.positionText(at: model.playhead)
            HStack(spacing: 0) {
                Circle()
                    .fill(model.isRecording ? Palette.record : Palette.displayUnlit.opacity(0.6))
                    .frame(width: 7, height: 7)
                    .padding(.trailing, 10)
                if model.isCountingIn {
                    Text("Count-in").font(.system(size: 18, weight: .regular)).frame(width: 124)
                } else {
                    let parts = position.split(separator: ".").map(String.init)
                    HStack(spacing: 10) {
                        DisplayValue(text: parts[0], digits: 3, label: "BAR")
                        DisplayValue(text: parts[1], digits: 1, label: "BEAT")
                        DisplayValue(text: parts[2], digits: 1, label: "16TH")
                    }
                    .frame(width: 124)
                }
                DisplayValue(text: song.timeText(at: model.playhead), digits: 0, label: "TIME", size: 15)
                    .frame(width: 62)
                divider
                DisplayValue(text: song.tempo.formatted(.number.precision(.fractionLength(0...1))), digits: 0, label: "TEMPO", size: 15)
                    .frame(minWidth: 46)
                divider
                VStack(spacing: 2) {
                    Text(song.timeSignature.description)
                    Text(song.key.description)
                }
                .font(.system(size: 12, weight: .medium))
                .frame(minWidth: 52)
            }
            .foregroundStyle(Palette.displayText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(height: Metrics.displayHeight)
            .background(Palette.well, in: .rect(cornerRadius: Metrics.barRadius, style: .continuous))
            .help("Bar, beat and sixteenth, the time from the start, and the song’s tempo, time signature and key")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.isRecording ? "Recording, position" : "Position")
            .accessibilityValue("\(position), \(song.timeText(at: model.playhead)), \(song.tempoText), \(song.timeSignature), \(song.key)")
        }
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.10)).frame(width: 1, height: 26).padding(.horizontal, 8)
    }
}
