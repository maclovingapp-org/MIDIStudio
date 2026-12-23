import Foundation
import MIDIStudioCore

/// MIDI files dropped on an open song, waiting for the person to say what to do with them.
struct MIDIDrop: Identifiable {
    struct File {
        let url: URL
        let song: Song
        var name: String { url.deletingPathExtension().lastPathComponent }
    }

    let id = UUID()
    var files: [File]
    /// Dropped files that couldn't be read.
    var unreadable: [String] = []

    var title: String {
        files.count == 1 ? "What do you want to do with “\(files[0].name)”?" : "What do you want to do with these \(files.count) MIDI files?"
    }
    var newTitle: String { files.count == 1 ? "New Project" : "New Projects" }

    func message(tempo: Double) -> String {
        let tracks = files.reduce(0) { $0 + $1.song.tracks.count }
        let bpm = tempo.formatted(.number.precision(.fractionLength(0...2)))
        let layers = tracks == 1 ? "a new track" : "\(tracks) new tracks"
        var text = files.count == 1
            ? "Add it to this project as \(layers), from bar 1 at \(bpm) BPM, or open it as a new project in its own window."
            : "Add them to this project as \(layers), from bar 1 at \(bpm) BPM, or open each one as a new project in its own window."
        if !unreadable.isEmpty { text += " \(unreadable.formatted(.list(type: .and))) couldn’t be read." }
        return text
    }
}

extension AppModel {
    /// Files dropped on the window. MIDI files on an open song ask first; everything else opens in its own window.
    @discardableResult
    func receive(_ urls: [URL]) -> Bool {
        let urls = urls.filter(Self.canOpen)
        guard !urls.isEmpty else { return false }
        guard hasSong else {
            workspace?.open(urls, from: self)
            return true
        }
        workspace?.open(urls.filter(Self.isSong), from: self)
        let midi = urls.filter { !Self.isSong($0) }
        guard !midi.isEmpty else { return true }
        var drop = MIDIDrop(files: [])
        for url in midi {
            do {
                drop.files.append(MIDIDrop.File(url: url, song: try Self.readMIDI(url)))
            } catch {
                drop.unreadable.append("“\(url.lastPathComponent)”")
                if midi.count == 1 {
                    alert = AppAlert(title: "Couldn’t open “\(url.lastPathComponent)”", message: error.localizedDescription)
                    return true
                }
            }
        }
        if drop.files.isEmpty {
            alert = AppAlert(title: "Couldn’t open the MIDI files", message: "\(drop.unreadable.formatted(.list(type: .and))) couldn’t be read.")
        } else {
            midiDrop = drop
        }
        return true
    }

    func openAsNewProjects(_ drop: MIDIDrop) { workspace?.open(drop.files.map(\.url), from: self) }

    /// Adds the files' tracks below the song's own, as one step to undo.
    func addToSong(_ drop: MIDIDrop) {
        var added: [Track.ID] = []
        perform(drop.files.count == 1 ? "Add MIDI File" : "Add MIDI Files") { song in
            for file in drop.files { added += song.addTracks(of: file.song, fileName: file.name) }
        }
        if let first = added.first { selectTrack(first) }
    }
}
