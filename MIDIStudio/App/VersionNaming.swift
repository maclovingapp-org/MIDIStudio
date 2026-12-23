import MIDIStudioCore

/// What the version name window gives a name to.
enum VersionNaming: Identifiable {
    /// The song as it is now.
    case current
    case existing(SongVersion)

    var id: String {
        switch self {
        case .current: "current"
        case .existing(let version): version.id.uuidString
        }
    }
}
