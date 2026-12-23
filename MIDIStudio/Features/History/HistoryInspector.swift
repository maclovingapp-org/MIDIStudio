import MIDIStudioCore
import SwiftUI

/// The song's versions, newest first, grouped by day.
struct HistoryInspector: View {
    @Environment(AppModel.self) private var model
    @State private var deleting: SongVersion?

    private var days: [(day: Date, versions: [SongVersion])] {
        Dictionary(grouping: model.history.versions.reversed()) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }
            .map { ($0.key, $0.value) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.history.isEmpty {
                ContentUnavailableView("No Versions Yet", systemImage: "clock.arrow.circlepath",
                                       description: Text("MIDI Studio keeps a version each time you save, and every few minutes while you work."))
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(days, id: \.day) { day, versions in
                            Text(Self.heading(for: day))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.top, 10)
                                .padding(.bottom, 2)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(versions) { VersionRow(version: $0, deleting: $deleting) }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            Button { model.namingVersion = .current } label: {
                Label("Name This Version…", systemImage: "bookmark").frame(maxWidth: .infinity)
            }
            .buttonStyle(PanelButtonStyle(height: 28))
            .help("Keep the song as it is now under a name (⌥⌘S)")
            .padding(12)
        }
        .frame(maxHeight: .infinity)
        .confirmationDialog("Delete this version?", isPresented: isDeleting, presenting: deleting) { version in
            Button("Delete", role: .destructive) { model.deleteVersion(version.id) }
        } message: { version in
            Text("“\(version.title)” from \(version.date.formatted(date: .abbreviated, time: .shortened)) will be removed. You can’t undo this.")
        }
    }

    private static func heading(for day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(date: .long, time: .omitted)
    }

    private var isDeleting: Binding<Bool> {
        Binding { deleting != nil } set: { if !$0 { deleting = nil } }
    }
}
