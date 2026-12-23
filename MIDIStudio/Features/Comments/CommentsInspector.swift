import MIDIStudioCore
import SwiftUI

/// The song's comments, grouped by what they're about, with search and filters.
struct CommentsInspector: View {
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All Comments", track = "This Track", song = "Whole Song"
        var id: String { rawValue }
    }

    struct Group: Identifiable {
        let id: String
        let title: String
        let comments: [SongComment]
    }

    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var filter = Filter.all

    /// The whole song's comments first, then each track's: the ones about the whole track, then by time.
    static func groups(_ song: Song, filter: Filter, search: String, track: Track.ID?, showsDone: Bool) -> [Group] {
        let search = search.trimmingCharacters(in: .whitespaces)
        let shown = song.comments.filter {
            (showsDone || !$0.isDone) && (search.isEmpty || $0.text.localizedStandardContains(search))
                && (filter == .all || (filter == .song ? $0.trackID == nil : $0.trackID != nil && $0.trackID == track))
        }
        func sorted(_ comments: [SongComment]) -> [SongComment] {
            comments.sorted { ($0.area?.start ?? -1, $0.date) < ($1.area?.start ?? -1, $1.date) }
        }
        let groups = [Group(id: "song", title: "Whole Song", comments: sorted(shown.filter { $0.trackID == nil }))]
            + song.tracks.map { track in Group(id: track.id.uuidString, title: track.name, comments: sorted(shown.filter { $0.trackID == track.id })) }
        return groups.filter { !$0.comments.isEmpty }
    }

    var body: some View {
        @Bindable var model = model
        if let song = model.song {
            let groups = Self.groups(song, filter: filter, search: search, track: model.selectedTrackID, showsDone: model.showsDoneComments)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    TextField("Search comments", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .onExitCommand { search = "" }
                        .overlay(alignment: .trailing) {
                            if !search.isEmpty {
                                Button("Clear Search", systemImage: "xmark.circle.fill") { search = "" }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.secondary)
                                    .padding(.trailing, 6)
                            }
                        }
                    // The filled symbol says that some comments may be filtered out.
                    Menu("Filter", systemImage: filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                        Picker("Show", selection: $filter) { ForEach(Filter.allCases) { Text($0.rawValue).tag($0) } }
                            .pickerStyle(.inline)
                            .labelsHidden()
                        Divider()
                        Toggle("Show Done", isOn: $model.showsDoneComments)
                    }
                    .labelStyle(.iconOnly)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Choose which comments to show")
                }
                .padding(.horizontal, InspectorView.inset)
                .padding(.bottom, 6)
                if let draft = model.editingComment, draft.isNew, draft.isInSidebar {
                    CommentEditor()
                        .padding(10)
                        .background(Palette.hover.opacity(0.6), in: .rect(cornerRadius: Metrics.rowRadius, style: .continuous))
                        .padding(.horizontal, 8)
                }
                if groups.isEmpty {
                    EmptyComments(song: song, search: search).frame(maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(groups) { group in
                                Section {
                                    ForEach(group.comments) { CommentRow(comment: $0, song: song) }
                                } header: {
                                    Text(group.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .padding(.horizontal, 8)
                                        .padding(.top, 10)
                                        .padding(.bottom, 2)
                                        .accessibilityAddTraits(.isHeader)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                AddCommentMenu(model: model)
                    .padding(12)
            }
            .frame(maxHeight: .infinity)
        }
    }
}
