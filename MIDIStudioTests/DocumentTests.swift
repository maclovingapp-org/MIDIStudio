import AppKit
import Foundation
@testable import MIDI_Studio
import MIDIStudioCore
import Testing
import UniformTypeIdentifiers

@MainActor
struct DocumentTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "documents-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func fileTypeIsDeclared() throws {
        #expect(UTType.midiStudioSong.preferredFilenameExtension == "midistudio")
        #expect(UTType(filenameExtension: "midistudio") == .midiStudioSong)
        #expect(Bundle.main.bundleIdentifier == "com.macloving.midistudio")
        #expect(Bundle.main.url(forResource: "LAME License", withExtension: "txt") != nil)
        #expect(AppModel.canOpen(URL(filePath: "/a/Song.MIDISTUDIO")) && AppModel.canOpen(URL(filePath: "/a/b.mid")))
        #expect(!AppModel.canOpen(URL(filePath: "/a/b.wav")))
    }

    /// A MIDI file opens as a new song: saving never overwrites the MIDI file.
    @Test func midiFilesAreImported() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let midi = folder.appending(path: "Morning Walk.mid")
        let data = MIDIFile.write(demoSong())
        try data.write(to: midi)
        let model = makeModel()
        model.openFile(midi)
        #expect(model.title == "Morning Walk")
        #expect(model.fileURL == nil && !model.isDirty)
        #expect(model.song?.tracks.count == 3)

        let notes = try #require(model.song?.noteCount)
        model.selectAll()
        model.deleteSelectedNotes()
        #expect(model.history.versions.count == 1)          // the song as imported
        #expect(model.history.latest?.song.noteCount == notes)

        let url = folder.appending(path: "Morning Walk.midistudio")
        try model.write(to: url)
        #expect(model.fileURL == url && !model.isDirty)
        #expect(try Data(contentsOf: midi) == data)
        #expect(model.history.versions.map(\.kind) == [.automatic, .saved])

        // The file brings its versions back.
        let reopened = makeModel()
        reopened.openFile(url)
        #expect(reopened.title == "Morning Walk" && reopened.fileURL == url)
        #expect(reopened.history.versions.count == 2)
        reopened.restoreAll(from: try #require(reopened.history.versions.first))
        #expect(reopened.song?.noteCount == notes)
        #expect(reopened.isDirty)
    }

    @Test func damagedFilesShowAnAlert() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Broken.midistudio")
        try Data("MIDISTUDIO\u{1}nonsense".utf8).write(to: url)
        let model = makeModel(demoSong())
        model.openFile(url)
        #expect(model.alert?.message == SongFileError.damaged.errorDescription)
        #expect(model.song?.tracks.count == 3)               // the open song stays
    }

    @Test func automaticVersionsEveryFiveMinutes() {
        let model = makeModel(demoSong())
        let start = Date.now
        for second in stride(from: 0, to: 1500, by: 60) {
            model.perform("Edit", now: start.addingTimeInterval(Double(second))) { $0.tempo += 1 }
        }
        // The song before the first edit, then one every five minutes.
        #expect(model.history.versions.map { Int($0.date.timeIntervalSince(start).rounded()) } == [0, 300, 600, 900, 1200])
        #expect(model.history.versions.allSatisfy { $0.kind == .automatic })
        #expect(model.history.versions[0].song.tempo == 100)
    }

    @Test func emptyNewSongStartsWithoutVersions() {
        let model = makeModel()
        model.addNote(pitch: 60, at: 0)
        #expect(model.history.isEmpty)
    }

    @Test func restoringIsUndoableAndKeepsTheSongBefore() throws {
        let model = makeModel(demoSong())
        model.nameCurrentVersion("Before chorus")
        let version = try #require(model.history.latest)
        #expect(version.name == "Before chorus" && model.isDirty)
        let melody = try #require(model.song?.tracks[0].id)
        model.selectAll()
        model.transposeSelection(5)
        model.setTempo(140)
        let edited = try #require(model.song)

        model.restore(RestoreRequest(tracks: [melody]), from: version)
        #expect(model.song?.tracks[0].hasSameNotes(as: version.song.tracks[0]) == true)
        #expect(model.song?.tempo == 140)
        #expect(model.history.latest?.kind == .safety)
        #expect(model.history.latest?.song.hasSameMusic(as: edited) == true)
        #expect(model.undoName == "Restore Version")
        model.undo()
        #expect(model.song?.hasSameMusic(as: edited) == true)

        let count = model.history.versions.count
        model.restore(RestoreRequest(), from: version)        // nothing ticked: nothing happens
        #expect(model.history.versions.count == count)
        model.deleteVersion(version.id)
        #expect(model.history.versions.count == count - 1)
    }

    @Test func deletingATrackKeepsAVersion() throws {
        let model = makeModel(demoSong())
        model.deleteTrack(try #require(model.song?.tracks[1].id))
        #expect(model.song?.tracks.count == 2)
        #expect(model.history.latest?.song.tracks.count == 3)
        let comparison = try #require(model.song).comparison(with: try #require(model.history.latest).song)
        #expect(comparison.map(\.status) == [.same, .deleted, .same])
    }

    @Test func restoreChoices() throws {
        let version = SongVersion(kind: .saved, song: demoSong())
        var now = version.song
        now.tempo = 90
        now.tracks[0].notes.removeLast()
        let choices = RestoreChoices(version: version, current: now)
        #expect(choices.tracks == [now.tracks[0].id])         // changed tracks start ticked
        #expect(choices.changedSettings == [.tempo])
        #expect(choices.barCount == 8 && choices.lastBar == 8)
        #expect(choices.request.bars == nil)
        choices.limitsBars = true
        choices.firstBar = 3
        choices.lastBar = 2
        #expect(choices.firstBar == 2 && choices.request.bars == 1..<2)
        choices.firstBar = -4
        choices.lastBar = 900
        #expect(choices.request.bars == 0..<8)
        choices.addsNewTracks = true
        #expect(choices.request.placement == .newTrack)
        choices.scope = .parts
        choices[track: now.tracks[0].id] = false
        #expect(!choices.canRestore)
        choices[setting: .tempo] = true
        #expect(choices.canRestore)
    }

    @Test func recentSongs() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try #require(UserDefaults(suiteName: "recents-\(UUID().uuidString)"))
        let recents = RecentSongs(defaults: defaults, library: .standard())
        for n in 0..<12 {
            let url = folder.appending(path: "Song \(n).midistudio")
            try SongFile(song: demoSong()).data().write(to: url)
            recents.add(url, song: demoSong())
        }
        #expect(recents.songs.count == RecentSongs.maximum)
        #expect(recents.songs[0].name == "Song 11" && recents.songs[0].summary == "3 tracks · 100 BPM · A Minor")
        recents.add(folder.appending(path: "Song 5.midistudio"), song: demoSong())
        #expect(recents.songs[0].name == "Song 5" && recents.songs.count == RecentSongs.maximum)

        let later = RecentSongs(defaults: defaults, library: .standard())           // the next launch
        #expect(later.songs == recents.songs)
        let url = try #require(later.url(for: later.songs[0]))
        #expect(try SongFile(data: Data(contentsOf: url)).song.tracks.count == 3)
        try FileManager.default.removeItem(at: url)
        let model = AppModel(preferences: Preferences(defaults: defaults))
        model.openRecent(later.songs[0])
        #expect(model.alert?.title == "Couldn’t find “Song 5”")
        #expect(model.recents.songs.count == RecentSongs.maximum - 1)
    }

    @Test func positionText() {
        let song = demoSong()
        #expect(song.positionText(at: 0) == "1.1.1")
        #expect(song.positionText(at: 1920 + 480 + 250) == "2.2.3")
        #expect(song.timeText(at: 0) == "0:00.0")
        #expect(song.timeText(at: 480 * 110) == "1:06.0")
    }
}

@MainActor
struct AutosaveTests {
    private func library() -> SongLibrary {
        SongLibrary(folder: FileManager.default.temporaryDirectory.appending(path: "autosave-\(UUID().uuidString)", directoryHint: .isDirectory))
    }

    private func model(_ library: SongLibrary, defaults: UserDefaults? = nil) -> AppModel {
        let defaults = defaults ?? UserDefaults(suiteName: "autosave-\(UUID().uuidString)")!
        let model = AppModel(preferences: Preferences(defaults: defaults), library: library)
        model.audio.engine.mainMixerNode.outputVolume = 0
        return model
    }

    /// A new song saves itself in the app's folder after the delay, with no question asked.
    @Test func newSongsSaveThemselves() async throws {
        let library = library()
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let model = model(library)
        model.newSong()
        #expect(library.songs().isEmpty)                       // nothing to save yet
        model.addNote(pitch: 60, at: 0)
        for _ in 0..<100 where model.isDirty { try await Task.sleep(for: .milliseconds(100)) }
        #expect(!model.isDirty && model.needsFolder && model.title == "Untitled")
        let url = try #require(library.songs().first)
        #expect(try SongFile(data: Data(contentsOf: url)).song.noteCount == 1)

        // The next song doesn't write over it.
        model.newSong()
        model.addNote(pitch: 62, at: 0)
        model.closeSong()
        #expect(model.song == nil && library.songs().count == 2)
        #expect(model.recents.songs.map(\.name) == ["Untitled 2", "Untitled"])
        model.recents.clear()                                  // app-kept songs stay reachable
        #expect(model.recents.songs.count == 2)
    }

    /// Switching songs saves the last edits, and files in a folder are saved in place.
    @Test func savesInPlaceAndFollowsMoves() throws {
        let library = library()
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let model = model(library)
        model.testOpen(demoSong())
        model.setTempo(90)
        #expect(model.autosaveNow())
        let kept = try #require(model.fileURL)
        #expect(library.contains(kept))

        // Choosing a folder moves the song out of the app's folder.
        let folder = library.folder.appending(path: "Mine", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "Song.midistudio")
        try model.write(to: url)
        #expect(!FileManager.default.fileExists(atPath: kept.path) && !model.needsFolder)
        #expect(model.recents.songs.map(\.name) == ["Song"])

        model.setTempo(95)
        model.newSong()
        #expect(try SongFile(data: Data(contentsOf: url)).song.tempo == 95)

        // Renamed in Finder: autosave follows the file.
        model.openFile(url)
        let renamed = folder.appending(path: "Renamed.midistudio")
        try FileManager.default.moveItem(at: url, to: renamed)
        model.setTempo(96)
        #expect(model.autosaveNow() && model.title == "Renamed" && model.alert == nil)
        #expect(try SongFile(data: Data(contentsOf: renamed)).song.tempo == 96)
        #expect(!FileManager.default.fileExists(atPath: url.path))

        // Deleted: the song is kept by the app, and the person is told.
        try FileManager.default.removeItem(at: renamed)
        model.setTempo(97)
        #expect(model.autosaveNow() && model.needsFolder && model.alert != nil)
        #expect(try SongFile(data: Data(contentsOf: #require(model.fileURL))).song.tempo == 97)
        #expect(!FileManager.default.fileExists(atPath: renamed.path))
    }

    /// Autosave writes over the file, so the song as it was opened is kept as a version.
    @Test func theOpenedSongIsKeptAsAVersion() throws {
        let library = library()
        defer { try? FileManager.default.removeItem(at: library.folder) }
        let url = try library.newFile(named: "a/b:c")
        #expect(url.lastPathComponent == "a-b-c.midistudio")
        var history = VersionHistory()
        history.record(Song.empty(), kind: .saved, date: .now.addingTimeInterval(-60))
        try SongFile(song: demoSong(), history: history).data().write(to: url)
        let model = model(library)
        model.openFile(url)
        model.setTempo(150)
        #expect(model.history.versions.count == 2 && model.history.latest?.song.tempo == 100)
        model.autosaveNow()
        let saved = try SongFile(data: Data(contentsOf: url))
        #expect(saved.song.tempo == 150 && saved.history.latest?.song.tempo == 100)
    }

    /// Lost settings don't lose songs: the list is rebuilt from the folder.
    @Test func listsTheAppsFolder() throws {
        let library = library()
        defer { try? FileManager.default.removeItem(at: library.folder) }
        try SongFile(song: demoSong()).data().write(to: library.newFile(named: "Kept"))
        let model = model(library)
        let recent = try #require(model.recents.songs.first)
        #expect(recent.name == "Kept" && recent.summary == "3 tracks · 100 BPM · A Minor")
        model.openRecent(recent)
        #expect(model.title == "Kept" && model.needsFolder)
        model.trashSong(recent)                                // not while it's open
        #expect(library.songs().count == 1)
    }

    @Test func renamingAndColors() throws {
        let model = makeModel(demoSong())
        var tracks: [Track] { model.song!.tracks }
        #expect(tracks.map(\.color) == [.blue, .orange, .green])
        let id = tracks[0].id
        model.startRenaming(tracks[1].id)
        #expect(model.renamingTrackID == tracks[1].id && model.selectedTrackID == tracks[1].id)
        model.renameTrack(tracks[1].id, to: " Pads ")
        #expect(tracks[1].name == "Pads")

        model[colorOf: id] = .yellow
        #expect(tracks[0].color == .yellow && model.undoName == "Change Color")
        model.moveTrack(id, by: 1)
        #expect(tracks.map(\.color) == [.orange, .yellow, .green])      // colors move with their tracks
        model.duplicateTrack(id)
        #expect(Set(tracks.compactMap(\.color)).count == 4)             // a copy gets its own color
        model.undo(); model.undo(); model.undo()
        #expect(tracks[0].color == .blue)

        for _ in 0..<8 { model.addTrack(.grandPiano) }
        #expect(Set(tracks.prefix(10).compactMap(\.color)).count == 10)
        #expect(tracks.allSatisfy { $0.color != nil })
    }

    /// Every color reads well: the dark note names on it, and the color itself on the grid.
    @Test func trackColorsAreLegible() throws {
        func luminance(_ color: NSColor) -> Double {
            let c = color.usingColorSpace(.sRGB)!
            func l(_ v: CGFloat) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * l(c.redComponent) + 0.7152 * l(c.greenComponent) + 0.0722 * l(c.blueComponent)
        }
        func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
        #expect(TrackColor.allCases.count == 10)
        for color in TrackColor.allCases {
            let light = luminance(Palette.color(color))
            #expect(contrast(light, 0.01) >= 4.5, "names on \(color)")
            for row in [Palette.gridRow, .init(srgbRed: 0.185, green: 0.185, blue: 0.185, alpha: 1)] {
                #expect(contrast(light, luminance(row)) >= 3.5, "\(color) on the grid")
            }
        }
    }
}
