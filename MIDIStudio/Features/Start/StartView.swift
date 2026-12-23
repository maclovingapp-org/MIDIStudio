import SwiftUI

/// Shown when no song is open: start a song, drop a file, or go on with a recent one.
struct StartView: View {
    @Environment(AppModel.self) private var model
    let isTargeted: Bool
    private static let width: CGFloat = 520

    var body: some View {
        VStack(spacing: 24) {
            Spacer(minLength: 0)
            dropArea
            if !model.recents.songs.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recent Songs")
                        .font(.headline)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(model.recents.songs) { RecentSongRow(song: $0) }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(maxHeight: CGFloat(min(model.recents.songs.count, 6)) * 46)
                }
                .frame(width: Self.width)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.content)
    }

    private var dropArea: some View {
        VStack(spacing: 14) {
            MiniPiano(isLit: isTargeted)
                .frame(height: 66)
                .background(Palette.seam)
                .clipShape(.rect(cornerRadius: 5, style: .continuous))
                .frame(width: 268)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text("Start a song")
                    .font(.title3.weight(.semibold))
                Text("Drop a MIDI file or a MIDI Studio song here, or begin with an empty track.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 10) {
                Button("Open…") { model.workspace?.chooseFiles(from: model) }
                    .buttonStyle(PanelButtonStyle(height: 30, radius: 7, padding: 18))
                Button("New Song") { model.workspace?.newSong(from: model) }
                    .buttonStyle(PanelButtonStyle(isProminent: true, height: 30, radius: 7, padding: 18))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(28)
        .frame(width: Self.width)
        .background(Palette.panel, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
    }
}
