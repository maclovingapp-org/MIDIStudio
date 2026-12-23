import MIDIStudioCore
import SwiftUI

/// Tempo, time signature, key, the grid and recording.
struct SongInspector: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var prefs = model.preferences
        InspectorSection(title: "Song") {
            InspectorRow(label: "Tempo") {
                TextField("Tempo", value: $model.songTempo, format: .number.precision(.fractionLength(0...1)))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 56)
                Stepper("Tempo", value: $model.songTempo, in: Song.tempoRange, step: 1)
                    .labelsHidden()
                Text("BPM").foregroundStyle(.secondary)
            }
            InspectorRow(label: "Time signature") {
                Picker("Time signature", selection: $model.songTimeSignature) {
                    ForEach(TimeSignature.presets, id: \.self) { Text($0.description).tag($0) }
                    if !TimeSignature.presets.contains(model.songTimeSignature) {
                        Text(model.songTimeSignature.description).tag(model.songTimeSignature)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            InspectorRow(label: "Key") {
                Picker("Key", selection: $model.songKey) {
                    Section("Major") {
                        ForEach(MusicalKey.all.filter { $0.mode == .major }, id: \.self) { Text($0.description).tag($0) }
                    }
                    Section("Minor") {
                        ForEach(MusicalKey.all.filter { $0.mode == .minor }, id: \.self) { Text($0.description).tag($0) }
                    }
                }
                .labelsHidden()
                .fixedSize()
                .help("The chord buttons and keys 1 to 7 play the chords of this key")
            }
            if let song = model.song {
                InspectorRow(label: "Length") {
                    Text("\(song.barCount) \(song.barCount == 1 ? "bar" : "bars") · \(song.timeText(at: song.end))")
                        .monospacedDigit()
                }
            }
        }
        InspectorSection(title: "Recording") {
            Toggle("Count in one bar", isOn: $prefs.countIn)
            Toggle("Metronome", isOn: $prefs.metronome)
            InspectorRow(label: "Quantize") {
                Picker("Quantize recorded notes", selection: $prefs.recordQuantize) {
                    ForEach(GridValue.allCases) { Text($0.name).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .help("Snap notes you record to this grid when recording stops")
            }
            InspectorNote("Records into the selected track while the song plays.")
        }
    }
}
