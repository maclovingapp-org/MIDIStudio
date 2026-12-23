import SwiftUI

/// A row of the start screen's Recent Songs list.
struct RecentSongRow: View {
    @Environment(AppModel.self) private var model
    let song: RecentSong
    @State private var isHovered = false

    private var isKeptByApp: Bool { model.recents.isKeptByApp(song) }
    private var details: String {
        if isKeptByApp { return "In MIDI Studio · \(song.summary)" }
        return song.isMIDIFile ? "MIDI file · \(song.summary)" : song.summary
    }

    var body: some View {
        Button { model.workspace?.openRecent(song, from: model) } label: {
            HStack(spacing: 10) {
                Image(systemName: song.isMIDIFile ? "doc" : "music.note")
                    .font(.system(size: Metrics.rowSymbolSize))
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.name).lineLimit(1).truncationMode(.middle)
                    Text(details)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(song.date, format: .relative(presentation: .named))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(isHovered ? Palette.hover : .clear, in: .rect(cornerRadius: Metrics.rowRadius, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .trackingHover($isHovered)
        .help(isKeptByApp ? "Saved in MIDI Studio" : song.path)
        .contextMenu {
            if isKeptByApp {
                Button("Move to Trash") { model.trashSong(song) }
            } else {
                Button("Remove from Recent Songs") { model.recents.remove(song) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
