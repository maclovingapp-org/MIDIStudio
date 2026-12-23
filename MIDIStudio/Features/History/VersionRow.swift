import MIDIStudioCore
import SwiftUI

/// A version: click it to see what it holds and restore it.
struct VersionRow: View {
    @Environment(AppModel.self) private var model
    let version: SongVersion
    @Binding var deleting: SongVersion?
    @State private var isHovered = false

    var body: some View {
        Button { model.restoringVersion = version } label: {
            HStack(spacing: 8) {
                Image(systemName: version.symbol)
                    .foregroundStyle(version.name == nil ? Color.secondary : Color.accentColor)
                    .frame(width: 18)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(version.title)
                        .fontWeight(version.name == nil ? .regular : .semibold)
                        .lineLimit(1)
                    Text(version.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(version.date, format: .dateTime.hour().minute())
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(isHovered ? Palette.hover : .clear, in: .rect(cornerRadius: Metrics.rowRadius, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .trackingHover($isHovered)
        .help("Restore all or part of this version")
        .contextMenu {
            Button("Restore…") { model.restoringVersion = version }
            Button(version.name == nil ? "Name…" : "Rename…") { model.namingVersion = .existing(version) }
            Divider()
            Button("Delete…", role: .destructive) { deleting = version }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the restore window")
        .accessibilityAction(named: "Name") { model.namingVersion = .existing(version) }
        .accessibilityAction(named: "Delete") { deleting = version }
    }
}
