import MIDIStudioCore
import SwiftUI

/// The ten track colors as a menu, for the sidebar and the Track menu.
struct TrackColorMenu: View {
    @Bindable var model: AppModel
    let trackID: Track.ID

    var body: some View {
        Picker("Color", selection: $model[colorOf: trackID]) {
            ForEach(TrackColor.allCases) { color in
                Label { Text(color.name) } icon: { Image(nsImage: Palette.swatch(color)) }.tag(color)
            }
        }
        .pickerStyle(.menu)
        .labelStyle(.titleAndIcon)      // Menus leave icons out by default
    }
}

/// The same ten colors for the selected notes, and the way back to their track's color.
struct NoteColorMenu: View {
    let model: AppModel

    var body: some View {
        Menu("Color") {
            Button("Track Color") { model.setNoteColor(nil) }
            Divider()
            ForEach(TrackColor.allCases) { color in
                Button { model.setNoteColor(color) } label: {
                    Label { Text(color.name) } icon: { Image(nsImage: Palette.swatch(color)) }.labelStyle(.titleAndIcon)
                }
            }
        }
    }
}

/// The ten colors as a row of circles.
struct ColorRow: View {
    let selection: TrackColor?
    let label: String
    let select: (TrackColor) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(TrackColor.allCases) { color in
                Button { select(color) } label: {
                    Circle()
                        .fill(Color(nsColor: Palette.color(color)))
                        .frame(width: 16, height: 16)
                        .padding(3)
                        .overlay { if selection == color { Circle().strokeBorder(.primary, lineWidth: 1.5) } }
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(color.name)
                .accessibilityLabel(color.name)
                .accessibilityAddTraits(selection == color ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
