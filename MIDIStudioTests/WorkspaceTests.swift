import AppKit
@testable import MIDI_Studio
import MIDIStudioCore
import Testing

/// Song windows as the app makes them, without putting them on the screen.
@MainActor
func makeWorkspace(defaults: UserDefaults? = nil, library: SongLibrary = .standard()) -> Workspace {
    let defaults = defaults ?? UserDefaults(suiteName: "workspace-\(UUID().uuidString)")!
    return Workspace(preferences: Preferences(defaults: defaults), library: library, showsWindows: false)
}

@MainActor
struct WorkspaceTests {
    private let folder: URL = {
        let url = FileManager.default.temporaryDirectory.appending(path: "workspace-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private func songFile(_ name: String, tempo: Double = 120) throws -> URL {
        var song = demoSong()
        song.tempo = tempo
        let url = folder.appending(path: name + ".midistudio")
        try SongFile(song: song).data().write(to: url)
        return url
    }

    private func midiFile(_ name: String, _ song: Song = demoSong()) throws -> URL {
        let url = folder.appending(path: name + ".mid")
        try MIDIFile.write(song).write(to: url)
        return url
    }

    private func closeAll(_ workspace: Workspace) { workspace.windows.forEach { $0.window.close() } }

    @Test func eachSongHasItsOwnWindow() throws {
        let workspace = makeWorkspace()
        defer { closeAll(workspace) }
        workspace.restoreSession()
        #expect(workspace.windows.count == 1 && !workspace.current.hasSong)     // the start screen

        workspace.newSong()                                                     // uses that window
        #expect(workspace.windows.count == 1 && workspace.current.hasSong)
        let first = workspace.current
        first.addNote(pitch: 60, at: 0)

        workspace.open([try songFile("One"), try midiFile("Two")])
        #expect(workspace.windows.count == 3)
        #expect(workspace.models.map(\.title) == ["Untitled", "One", "Two"])
        #expect(workspace.current.title == "Two")
        #expect(first.song?.noteCount == 1)

        // A song that's open already comes to the front instead of opening twice.
        workspace.open([folder.appending(path: "One.midistudio")])
        #expect(workspace.windows.count == 3 && workspace.current.title == "One")

        // Edits, undo and selection stay in their own window.
        workspace.current.addTrack()
        #expect(workspace.current.undoName == "Add Track" && workspace.models[2].undoName == nil)
        for window in workspace.windows { window.window.layoutIfNeeded() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        #expect(workspace.windows.map(\.window.title) == ["Untitled", "One", "Two"])
    }

    @Test func closingAWindowSavesItsSong() throws {
        let workspace = makeWorkspace()
        defer { closeAll(workspace) }
        let one = try songFile("One")
        workspace.open([one, try songFile("Two")])
        let first = try #require(workspace.windows.first)
        first.model.addTrack()
        #expect(first.windowShouldClose(first.window))
        first.window.close()
        #expect(workspace.models.map(\.title) == ["Two"] && workspace.current.title == "Two")
        #expect(try SongFile(data: Data(contentsOf: one)).song.tracks.count == 4)

        workspace.windows[0].window.close()
        #expect(workspace.windows.isEmpty && !workspace.current.hasSong)
        workspace.newSong()                                                     // the menus still work
        #expect(workspace.windows.count == 1)
    }

    @Test func unreadableFileOpensNoWindow() throws {
        let workspace = makeWorkspace()
        defer { closeAll(workspace) }
        workspace.newSong()
        let bad = folder.appending(path: "Bad.mid")
        try Data("no".utf8).write(to: bad)
        workspace.open([bad])
        #expect(workspace.windows.count == 1)
        #expect(workspace.current.alert?.title == "Couldn’t open “Bad.mid”")
    }

    @Test func onlyOneSongPlays() throws {
        let workspace = makeWorkspace()
        defer { closeAll(workspace) }
        workspace.open([try songFile("One"), try songFile("Two")])
        let one = workspace.models[0], two = workspace.models[1]
        for model in [one, two] { model.audio.engine.mainMixerNode.outputVolume = 0 }
        one.play()
        #expect(one.isPlaying)
        two.play()
        #expect(two.isPlaying && !one.isPlaying)
        one.play()
        #expect(one.isPlaying && !two.isPlaying && one.audio.routedTrackCount == 3)
        // Recording gets the MIDI keyboard, whichever window is in front.
        workspace.preferences.countIn = false
        one.stop()
        one.record()
        workspace.show(two)
        #expect(workspace.liveModel === one)
        one.stop()
        #expect(workspace.liveModel === two)
    }

    @Test func notesCopyBetweenWindows() throws {
        let workspace = makeWorkspace()
        defer { closeAll(workspace) }
        var other = Song(ticksPerQuarter: 960)
        other.tracks = [Track(name: "Fine", instrument: .strings, notes: [Note(pitch: 64, start: 960, duration: 960, velocity: 90)])]
        workspace.open([try midiFile("Fine", other), try songFile("One")])
        let fine = workspace.models[0], one = workspace.models[1]
        #expect(fine.song?.ticksPerQuarter == 960)
        fine.selectAll()
        fine.copySelection()
        one.paste()
        let pasted = try #require(one.selectedTrack?.notes.first { one.selectedNotes.contains($0.id) })
        #expect(pasted.pitch == 64 && pasted.duration == 480)
    }

    @Test func droppedMIDIAsks() throws {
        let workspace = makeWorkspace()
        defer { closeAll(workspace) }
        // On the start screen there's nothing to ask.
        workspace.show(workspace.current)
        let model = workspace.current
        #expect(model.receive([try songFile("One", tempo: 90)]))
        #expect(model.title == "One" && model.midiDrop == nil)

        var bass = Song(ticksPerQuarter: 960, tempo: 150)
        bass.tracks = [Track(name: Instrument.guitar.name, instrument: .guitar, notes: [Note(pitch: 40, start: 3840, duration: 960, velocity: 90)])]
        #expect(model.receive([try midiFile("Bass", bass), try midiFile("Band")]))
        #expect(workspace.windows.count == 1)                                   // nothing happens before the answer
        let drop = try #require(model.midiDrop)
        #expect(drop.files.map(\.name) == ["Bass", "Band"])
        #expect(drop.message(tempo: 90).contains("Add them to this project as 4 new tracks, from bar 1 at 90 BPM"))

        model.addToSong(drop)
        let song = try #require(model.song)
        #expect(song.tracks.map(\.name) == ["Melody", "Chords", "Bass", "Bass 2", "Melody 2", "Chords 2", "Bass 3"])
        #expect(song.tempo == 90)
        #expect(song.tracks[3].notes[0].start == 1920 && song.tracks[3].notes[0].duration == 480)   // still bar 2
        #expect(Set(song.tracks.compactMap(\.color)).count == 7)
        #expect(model.selectedTrack?.name == "Bass 2" && model.undoName == "Add MIDI Files")
        model.undo()
        #expect(model.song?.tracks.count == 3)

        model.openAsNewProjects(drop)
        #expect(workspace.models.map(\.title) == ["One", "Bass", "Band"])
        #expect(workspace.models[1].song?.tempo == 150 && model.song?.tracks.count == 3)

        // A song dropped on another one opens in its own window, without a question.
        model.midiDrop = nil
        model.receive([try songFile("Two")])
        #expect(workspace.windows.count == 4 && model.midiDrop == nil)
        #expect(!model.receive([folder.appending(path: "picture.png")]))
    }

    @Test func openSongsComeBack() throws {
        let defaults = UserDefaults(suiteName: "workspace-\(UUID().uuidString)")!
        let library = SongLibrary(folder: folder.appending(path: "Songs", directoryHint: .isDirectory))
        let workspace = makeWorkspace(defaults: defaults, library: library)
        workspace.newSong()                                  // changed, kept by the app
        workspace.current.addNote(pitch: 60, at: 0)
        workspace.open([try songFile("One"), try midiFile("Two"), try songFile("Gone")])
        workspace.newSong()                                  // never changed
        let visible = try #require(NSScreen.main).visibleFrame
        let frame = NSRect(x: visible.minX + 60, y: visible.minY + 60, width: 1100, height: 700)
        workspace.windows[1].window.setFrame(frame, display: false)
        let saved = workspace.windows[1].window.frame
        #expect(workspace.prepareToQuit())
        closeAll(workspace)                                  // closing while quitting forgets nothing
        try FileManager.default.removeItem(at: folder.appending(path: "Gone.midistudio"))

        let next = makeWorkspace(defaults: defaults, library: library)
        next.restoreSession()
        #expect(Set(next.models.map(\.title)) == ["Untitled", "One", "Two"] && next.windows.count == 4)
        #expect(next.models.contains { $0.fileURL != nil && $0.needsFolder && $0.song?.noteCount == 1 })
        #expect(next.windows.first { $0.model.title == "One" }?.window.frame == saved)
        #expect(next.current.alert?.title == "Couldn’t find “Gone”")

        // Windows closed by hand don't come back.
        closeAll(next)
        let last = makeWorkspace(defaults: defaults, library: library)
        last.restoreSession()
        #expect(last.windows.count == 1 && !last.current.hasSong)
        closeAll(last)
    }

    @Test func newWindowsDontCoverEachOther() {
        let screen = NSRect(x: 0, y: 0, width: 1920, height: 1050)
        let front = NSRect(x: 100, y: 200, width: 1200, height: 700)
        #expect(Workspace.newFrame(beside: [front], front: front, on: screen) == front.offsetBy(dx: 26, dy: -26))
        let tiled = Workspace.newFrame(beside: [screen], front: screen, on: screen)
        #expect(screen.contains(tiled) && tiled.width == 1320)
        #expect(Workspace.newFrame(beside: [screen, tiled], front: screen, on: screen) != tiled)
    }

    /// What macOS calls when files are opened from Finder or the Dock icon is clicked, through SwiftUI's own delegate.
    @Test func filesFromFinder() throws {
        let workspace = try #require(AppDelegate.running).workspace              // set when the app finished launching
        defer { closeAll(workspace) }
        closeAll(workspace)      // macOS may have sent the reopen event already, when test runs start side by side
        let system = try #require(NSApp.delegate)
        #expect(system.applicationShouldHandleReopen?(NSApp, hasVisibleWindows: false) == false)
        #expect(workspace.windows.count == 1 && !workspace.current.hasSong)
        system.application?(NSApp, open: [try songFile("One"), try midiFile("Two")])
        #expect(workspace.models.map(\.title) == ["One", "Two"] && workspace.current.title == "Two")
        #expect(system.applicationShouldTerminateAfterLastWindowClosed?(NSApp) == true)
    }

    /// The app has no SwiftUI window scene, so check that its menus are all there.
    @Test func menus() throws {
        let menu = try #require(NSApp.mainMenu)
        func titles(_ name: String) -> [String] {
            guard let submenu = menu.item(withTitle: name)?.submenu else { return [] }
            submenu.update()
            submenu.delegate?.menuNeedsUpdate?(submenu)
            return submenu.items.map(\.title).filter { !$0.isEmpty }
        }
        #expect(Set(["File", "Edit", "Notes", "Track", "Transport", "View", "Window", "Help"]).isSubset(of: menu.items.map(\.title)))
        #expect(Set(["New Song", "Open…", "Close Window", "Close Song"]).isSubset(of: titles("File")))
    }
}
