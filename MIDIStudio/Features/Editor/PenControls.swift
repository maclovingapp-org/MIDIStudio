import MIDIStudioCore
import SwiftUI

/// The pen's button and, while it's on, what it draws. The compact version has a menu in place of the segments.
struct PenControls: View {
    @Environment(AppModel.self) private var model
    var isCompact = false

    var body: some View {
        @Bindable var preferences = model.preferences
        let isOn = model.isPenOn && !model.isPlacingComment
        HStack(spacing: 6) {
            Button("Pen", systemImage: "pencil") { model.togglePen() }
                .buttonStyle(RollBarButtonStyle(isOn: isOn))
                .help(isOn ? "Stop Drawing. Hold Shift and drag to select notes." : "Draw Notes and Chords")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            if isOn {
                let picker = Picker("Pen Draws", selection: $preferences.penShape) {
                    ForEach(PenShape.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                .help("Chords and sevenths are in the song’s key, from the note you click.")
                if isCompact { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
            }
        }
    }
}
