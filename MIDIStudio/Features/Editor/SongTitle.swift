import SwiftUI

/// The song's name, next to the traffic lights.
struct SongTitle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "music.note")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(model.title)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
        }
        .help(model.needsFolder ? "\(model.title). Saved in MIDI Studio. Choose File › Save… to put it in a folder."
            : "\(model.title). Saved automatically in \(model.fileURL?.path(percentEncoded: false) ?? "")")
    }
}
