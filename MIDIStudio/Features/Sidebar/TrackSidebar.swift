import MIDIStudioCore
import SwiftUI

/// The always-visible sidebar: the song's tracks, an Add Track button, and connected MIDI keyboards.
struct TrackSidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(MIDIInput.self) private var midi

    var body: some View {
        VStack(spacing: 0) {
            SidebarHeading(title: "Tracks")
                .padding(.horizontal, 4)
                .frame(height: RollBar.height)
                .background(Palette.panel)
                .overlay(alignment: .bottom) { Hairline() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let song = model.song {
                        ForEach(Array(song.tracks.enumerated()), id: \.element.id) { index, track in
                            TrackRow(track: track, index: index, songLength: song.end, isAudible: song.isAudible(track),
                                     isSelected: model.selectedTrackID == track.id,
                                     isOnlyTrack: song.tracks.count == 1, isLast: index == song.tracks.count - 1)
                        }
                    } else {
                        Text("The tracks of your song appear here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 10)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .background(Palette.content)
            footer
        }
        .background(Palette.panel)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.hasSong {
                Menu {
                    ForEach(Instrument.melodic) { instrument in
                        Button { model.addTrack(instrument) } label: { Label(instrument.name, systemImage: instrument.symbol) }
                    }
                    Divider()
                    Button { model.addTrack(.drumKit) } label: { Label(Instrument.drumKit.name, systemImage: Instrument.drumKit.symbol) }
                } label: {
                    Label("Add Track", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .menuIndicator(.hidden)
                .menuStyle(.button)
                .buttonStyle(PanelButtonStyle(height: 28))
                .buttonSizing(.flexible)
                .help("Add a track (⇧⌘N)")
            }
            HStack(spacing: 7) {
                // Lit while a keyboard is connected.
                Circle()
                    .fill(midi.sourceNames.isEmpty ? Palette.selection : Palette.play.mix(with: .white, by: 0.3))
                    .frame(width: 7, height: 7)
                Text(midi.sourceNames.isEmpty ? "No MIDI keyboard connected" : midi.sourceNames.joined(separator: ", "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 2)
            .accessibilityElement(children: .combine)
            .help("MIDI keyboards play the selected track in both modes")
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .padding(.top, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }
}
