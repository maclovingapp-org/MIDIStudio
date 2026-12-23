import MIDIStudioCore
import SwiftUI

/// What to do with a stretch of time: color it, for the whole song or only the selected track, or cut it out.
struct RangeColorEditor: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        if let draft = model.editingRange, let song = model.song {
            VStack(alignment: .leading, spacing: 10) {
                Text(song.barsText(draft.range)).font(.headline)
                ColorRow(selection: draft.color, label: "Color of these bars") { model.setRangeColor($0) }
                Picker("Show for", selection: $model.editedRangeIsForTrack) {
                    Text("Whole Song").tag(false)
                    Text("This Track").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                HStack {
                    Button("Remove Color") { model.removeRange(draft.id) }
                        .disabled(draft.color == nil)
                    Spacer()
                    Button("Done") { model.finishColoring() }
                        .keyboardShortcut(.defaultAction)
                }
                Divider()
                Button("Delete This Time", systemImage: "trash", role: .destructive) { model.deleteTime(draft.range) }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(!model.canDeleteTime(draft.range))
                Text("Cuts it out of “\(model.selectedTrackName)” and closes the gap. Other tracks stay as they are.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
