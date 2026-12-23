import MIDIStudioCore
import SwiftUI

/// The selected track, and tools for its notes.
struct TrackInspector: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let track = model.selectedTrack {
            // A new identity per track, so a name being typed is kept for the right one.
            TrackSettings(track: track).id(track.id)
            NoteTools(track: track)
        } else {
            InspectorNote("Select a track to see its settings.")
        }
    }
}

private struct TrackSettings: View {
    @Environment(AppModel.self) private var model
    let track: Track
    @State private var name = ""
    @FocusState private var isEditingName: Bool

    /// An empty name goes back to the old one.
    private func commitName() {
        model.renameTrack(track.id, to: name)
        if let current = model.song?.tracks.first(where: { $0.id == track.id }) { name = current.name }
    }

    var body: some View {
        @Bindable var model = model
        InspectorSection(title: "Track") {
            TextField("Track name", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isEditingName)
                .onSubmit(commitName)
                .onChange(of: isEditingName) { if !isEditingName { commitName() } }
                .onChange(of: track.name, initial: true) { name = track.name }
                .onDisappear { model.renameTrack(track.id, to: name) }
            ColorRow(selection: model[colorOf: track.id], label: "Track color") { model.setColor($0, for: track.id) }
            InspectorRow(label: "Instrument") {
                Picker("Instrument", selection: $model[instrumentOf: track.id]) {
                    ForEach(Instrument.melodic) { Label($0.name, systemImage: $0.symbol).tag($0) }
                    Divider()
                    Label(Instrument.drumKit.name, systemImage: Instrument.drumKit.symbol).tag(Instrument.drumKit)
                }
                .labelsHidden()
                .fixedSize()
            }
            InspectorRow(label: "Volume") {
                Fader(value: $model[volumeOf: track.id], range: 0...1, label: "Volume",
                      valueText: track.volume.formatted(.percent.precision(.fractionLength(0))))
                Text(track.volume, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
            HStack(spacing: 8) {
                Toggle("Mute", isOn: $model[muteOf: track.id]).toggleStyle(PanelToggleStyle(onColor: Palette.mute))
                Toggle("Solo", isOn: $model[soloOf: track.id]).toggleStyle(PanelToggleStyle(onColor: Palette.solo))
            }
        }
    }
}

private struct NoteTools: View {
    @Environment(AppModel.self) private var model
    let track: Track

    var body: some View {
        @Bindable var model = model
        @Bindable var prefs = model.preferences
        let selected = model.song?.notes(model.selectedNotes, in: track.id) ?? []
        InspectorSection(title: "Notes") {
            InspectorNote(describe(selected))
            InspectorRow(label: "Grid") {
                Picker("Grid", selection: $prefs.grid) {
                    ForEach(GridValue.allCases) { Text($0.name).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                .help("New, moved and resized notes snap to this grid")
            }
            if !selected.isEmpty {
                InspectorRow(label: "Velocity") {
                    Fader(value: $model.selectedVelocity, range: 1...127, label: "Velocity", valueText: Int(model.selectedVelocity).formatted())
                    Text(Int(model.selectedVelocity), format: .number)
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                InspectorRow(label: "Color") {
                    Button("Use Track Color") { model.setNoteColor(nil) }
                        .disabled(selected.allSatisfy { $0.color == nil })
                }
                ColorRow(selection: model.selectedNoteColor, label: "Note color") { model.setNoteColor($0) }
            }
            Text("Transpose")
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            HStack(spacing: 6) {
                transposeButton("−12", -12, "Down an octave")
                transposeButton("−1", -1, "Down a semitone")
                transposeButton("+1", 1, "Up a semitone")
                transposeButton("+12", 12, "Up an octave")
            }
            HStack(spacing: 6) {
                Button { model.quantizeSelection() } label: { Text("Quantize").frame(maxWidth: .infinity) }
                    .help("Snap note starts to the grid (1/16 when the grid is off)")
                Button { model.deleteSelectedNotes() } label: { Text("Delete").frame(maxWidth: .infinity) }
                    .disabled(selected.isEmpty)
            }
            .padding(.top, 4)
        }
        .buttonStyle(PanelButtonStyle(padding: 4))
    }

    private func transposeButton(_ title: String, _ semitones: Int, _ help: String) -> some View {
        Button { model.transposeSelection(semitones) } label: { Text(title).monospacedDigit().frame(maxWidth: .infinity) }
            .help(help)
            .accessibilityLabel("Transpose \(help.lowercased())")
    }

    private func describe(_ notes: [Note]) -> String {
        guard let song = model.song, let note = notes.first else {
            return "\(track.notes.count) notes, none selected. The tools below change the whole track."
        }
        guard notes.count == 1 else { return "\(notes.count) notes selected" }
        let bar = note.start / song.ticksPerBar + 1
        let beat = note.start % song.ticksPerBar / song.ticksPerBeat + 1
        return "\(NoteName.name(for: note.pitch, preferFlats: song.key.prefersFlats)) at bar \(bar), beat \(beat)"
    }
}
