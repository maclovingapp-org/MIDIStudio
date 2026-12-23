import MIDIStudioCore
import Observation

/// What's ticked in the restore window.
@MainActor
@Observable
final class RestoreChoices {
    enum Scope: Hashable { case everything, parts }

    let version: SongVersion
    let comparison: [TrackComparison]
    let barCount: Int
    /// Settings that differ from the song now.
    let changedSettings: [RestoreRequest.Setting]

    var scope = Scope.everything
    var tracks: Set<Track.ID>
    var settings: Set<RestoreRequest.Setting> = []
    var limitsBars = false
    /// Bars counted from 1, both included.
    var firstBar = 1 {
        didSet {
            let bar = firstBar.clamped(to: 1...barCount)
            if bar != firstBar { firstBar = bar }
            if lastBar < bar { lastBar = bar }
        }
    }
    var lastBar: Int {
        didSet {
            let bar = lastBar.clamped(to: 1...barCount)
            if bar != lastBar { lastBar = bar }
            if firstBar > bar { firstBar = bar }
        }
    }
    var addsNewTracks = false

    init(version: SongVersion, current: Song) {
        self.version = version
        comparison = current.comparison(with: version.song)
        barCount = version.song.barCount
        lastBar = version.song.barCount
        tracks = Set(comparison.filter { $0.status != .same }.map(\.id))
        changedSettings = RestoreRequest.Setting.allCases.filter {
            switch $0 {
            case .tempo: current.tempo != version.song.tempo
            case .timeSignature: current.timeSignature != version.song.timeSignature
            case .key: current.key != version.song.key
            }
        }
    }

    var request: RestoreRequest {
        RestoreRequest(tracks: tracks, bars: limitsBars ? (firstBar - 1)..<lastBar : nil, settings: settings,
                       placement: addsNewTracks ? .newTrack : .replace)
    }

    var canRestore: Bool { scope == .everything || !request.isEmpty }

    subscript(track id: Track.ID) -> Bool {
        get { tracks.contains(id) }
        set { if newValue { tracks.insert(id) } else { tracks.remove(id) } }
    }

    subscript(setting setting: RestoreRequest.Setting) -> Bool {
        get { settings.contains(setting) }
        set { if newValue { settings.insert(setting) } else { settings.remove(setting) } }
    }
}
