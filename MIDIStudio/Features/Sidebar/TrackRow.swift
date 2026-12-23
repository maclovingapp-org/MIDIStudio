import MIDIStudioCore
import SwiftUI

/// A track: name, mute and solo, its notes in miniature, and volume.
struct TrackRow: View {
    @Environment(AppModel.self) private var model
    let track: Track
    let index: Int
    let songLength: Int
    let isAudible: Bool
    let isSelected: Bool
    let isOnlyTrack: Bool
    let isLast: Bool
    @State private var isHovered = false

    private var color: NSColor { Palette.color(of: track, at: index) }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                if model.renamingTrackID == track.id {
                    icon
                    TrackNameField(track: track)
                } else {
                    nameButton
                }
                HStack(spacing: 3) {
                    MixButton(title: "M", label: "Mute \(track.name)", onColor: Palette.mute, isOn: $model[muteOf: track.id])
                    MixButton(title: "S", label: "Solo \(track.name)", onColor: Palette.solo, isOn: $model[soloOf: track.id])
                }
            }
            TrackRegion(notes: track.notes, length: songLength, color: color, isSelected: isSelected, isAudible: isAudible)
                .frame(height: 32)
            HStack(spacing: 8) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(width: Metrics.rowIconColumn)
                    .accessibilityHidden(true)
                Fader(value: $model[volumeOf: track.id], range: 0...1, label: "Volume of \(track.name)", valueText: volume)
                    .help("Volume: \(volume)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(isSelected ? Palette.selectedTrack : Palette.content)
        .overlay(alignment: .bottom) { Hairline() }
        .overlay { if isHovered, !isSelected { Color.white.opacity(0.03).allowsHitTesting(false) } }
        .contentShape(.rect)
        .onTapGesture { model.selectTrack(track.id) }
        .trackingHover($isHovered)
        .contextMenu { menu }
        .accessibilityElement(children: .contain)
    }

    private var volume: String { track.volume.formatted(.percent.precision(.fractionLength(0))) }

    private var icon: some View {
        Image(systemName: track.instrument.symbol)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(Color(nsColor: color))
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
    }

    private var nameButton: some View {
        Button { model.selectTrack(track.id) } label: {
            HStack(spacing: 8) {
                icon
                Text(track.name)
                    .font(.body.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.startRenaming(track.id) })
        .help("\(track.name). Double-click to rename.")
        .accessibilityLabel("\(track.name), \(track.instrument.name), \(track.notes.count) notes")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Rename") { model.startRenaming(track.id) }
    }

    @ViewBuilder private var menu: some View {
        @Bindable var model = model
        Button("Rename…") { model.startRenaming(track.id) }
        TrackColorMenu(model: model, trackID: track.id)
        Picker("Instrument", selection: $model[instrumentOf: track.id]) {
            ForEach(Instrument.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.menu)
        Toggle("Mute", isOn: $model[muteOf: track.id])
        Toggle("Solo", isOn: $model[soloOf: track.id])
        Divider()
        Button("Move Up") { model.moveTrack(track.id, by: -1) }.disabled(index == 0)
        Button("Move Down") { model.moveTrack(track.id, by: 1) }.disabled(isLast)
        Button("Duplicate Track") { model.duplicateTrack(track.id) }
        Divider()
        Button("Delete Track", role: .destructive) { model.deleteTrack(track.id) }.disabled(isOnlyTrack)
    }
}
