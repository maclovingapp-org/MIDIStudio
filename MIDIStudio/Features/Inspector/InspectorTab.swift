/// The sections of the right sidebar.
enum InspectorTab: String, CaseIterable, Identifiable {
    case song, track, history, comments

    var id: String { rawValue }

    var title: String {
        switch self {
        case .song: "Song"
        case .track: "Track"
        case .history: "History"
        case .comments: "Comments"
        }
    }
}
