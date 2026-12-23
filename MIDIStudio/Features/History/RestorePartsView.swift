import MIDIStudioCore
import SwiftUI

/// The tracks, bars and song settings to bring back.
struct RestorePartsView: View {
    @Environment(AppModel.self) private var model
    @Bindable var choices: RestoreChoices

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tracks").font(.headline)
                ForEach(choices.comparison) { item in
                    Toggle(isOn: $choices[track: item.id]) {
                        RestoreTrackLabel(item: item, length: choices.version.song.end, color: color(of: item))
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Toggle("Only bars", isOn: $choices.limitsBars)
                    Group {
                        TextField("First bar", value: $choices.firstBar, format: .number).frame(width: 44)
                        Text("to")
                        TextField("Last bar", value: $choices.lastBar, format: .number).frame(width: 44)
                    }
                    .disabled(!choices.limitsBars)
                    .multilineTextAlignment(.center)
                    Text("of \(choices.barCount)").foregroundStyle(.secondary)
                }
                .textFieldStyle(.roundedBorder)
                Toggle("Add as new tracks next to the current ones", isOn: $choices.addsNewTracks)
            }
            .disabled(choices.tracks.isEmpty)
            if !choices.changedSettings.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Song settings").font(.headline)
                    ForEach(choices.changedSettings) { setting in
                        Toggle(isOn: $choices[setting: setting]) { Text(describe(setting)) }
                    }
                }
            }
        }
        .toggleStyle(.checkbox)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The track's colour in the song now, so it's easy to recognise.
    private func color(of item: TrackComparison) -> NSColor {
        if let song = model.song, let index = song.trackIndex(item.id) { return Palette.color(of: song.tracks[index], at: index) }
        return Palette.color(of: item.track, at: choices.comparison.firstIndex(of: item) ?? 0)
    }

    private func describe(_ setting: RestoreRequest.Setting) -> String {
        guard let now = model.song else { return "" }
        let old = choices.version.song
        return switch setting {
        case .tempo: "Tempo: \(old.tempoText) (now \(now.tempoText))"
        case .timeSignature: "Time signature: \(old.timeSignature) (now \(now.timeSignature))"
        case .key: "Key: \(old.key) (now \(now.key))"
        }
    }
}
