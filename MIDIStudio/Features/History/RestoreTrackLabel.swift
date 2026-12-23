import MIDIStudioCore
import SwiftUI

/// A version's track: its name, its notes in miniature, and whether it differs from the song now.
struct RestoreTrackLabel: View {
    let item: TrackComparison
    let length: Int
    let color: NSColor

    private var status: String {
        switch item.status {
        case .same: "No changes"
        case .changed: "Changed"
        case .deleted: "Deleted since"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.track.name).lineLimit(1)
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 130, alignment: .leading)
            TrackRegion(notes: item.track.notes, length: length, color: color)
                .frame(height: 32)
            Text("\(item.track.notes.count) notes")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.leading, 4)
        .accessibilityElement(children: .combine)
    }
}
