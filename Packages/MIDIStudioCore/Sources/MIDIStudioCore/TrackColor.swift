/// The ten colors a track can have, in the order new tracks get them.
public enum TrackColor: String, CaseIterable, Identifiable, Codable, Sendable {
    case blue, orange, green, pink, purple, yellow, teal, red, brown, gray

    public var id: String { rawValue }
    public var name: String { rawValue.capitalized }
}

public extension Song {
    /// Gives every track without a color one: the color of its place in the list when that's free, or else the first
    /// free one. From then on a track keeps its color when tracks move.
    mutating func assignTrackColors() {
        let all = TrackColor.allCases
        for index in tracks.indices where tracks[index].color == nil {
            let used = Set(tracks.compactMap(\.color))
            let own = all[index % all.count]
            tracks[index].color = used.contains(own) ? all.first { !used.contains($0) } ?? own : own
        }
    }
}
