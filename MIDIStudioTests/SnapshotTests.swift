import AppKit
@testable import MaclovingOnboarding
@testable import MIDI_Studio
import MIDIStudioCore
import SwiftUI
import Testing

/// A short song for screenshots: melody, chords and bass in A minor.
func demoSong() -> Song {
    var song = Song(tempo: 100, key: MusicalKey(tonic: 9, mode: .minor))
    let q = song.ticksPerQuarter
    let melody: [(Int, Int, Int)] = [(69, 0, 1), (72, 1, 1), (76, 2, 2), (74, 4, 1), (72, 5, 1), (71, 6, 2), (72, 8, 1),
                                     (74, 9, 1), (76, 10, 1), (79, 11, 1), (77, 12, 2), (76, 14, 2), (74, 16, 3), (72, 19, 1),
                                     (71, 20, 2), (69, 22, 2), (72, 24, 1), (76, 25, 1), (81, 26, 2), (79, 28, 4)]
    let chords: [[Int]] = [[57, 60, 64], [53, 57, 60], [55, 59, 62], [52, 55, 59], [57, 60, 64], [53, 57, 60], [55, 59, 62], [57, 60, 64]]
    song.tracks = [
        Track(name: "Melody", instrument: .synthLead,
              notes: melody.map { Note(pitch: $0.0, start: $0.1 * q, duration: $0.2 * q - 20, velocity: 70 + ($0.1 * 7) % 50) }),
        Track(name: "Chords", instrument: .electricPiano,
              notes: chords.enumerated().flatMap { bar, chord in chord.map { Note(pitch: $0, start: bar * 4 * q, duration: 4 * q - 30, velocity: 80) } }),
        Track(name: "Bass", instrument: .guitar,
              notes: chords.enumerated().flatMap { bar, chord in [0, 2].map { Note(pitch: chord[0] - 12, start: (bar * 4 + $0) * q, duration: 2 * q - 30, velocity: 95) } })
    ]
    return song
}

@MainActor
struct SnapshotTests {
    static let directory: URL = {
        let dir = FileManager.default.temporaryDirectory.appending(path: "snapshots", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private func render<V: View>(_ view: V, size: NSSize, name: String) throws {
        // The app is always dark, whatever the Mac is set to.
        for (label, appearance) in [("dark", NSAppearance.Name.darkAqua)] {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: appearance)
            let host = NSHostingView(rootView: view)
            host.frame = NSRect(origin: .zero, size: size)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            host.layoutSubtreeIfNeeded()
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            try #require(rep.representation(using: .png, properties: [:]))
                .write(to: Self.directory.appending(path: "\(name)-\(label).png"))
            window.isReleasedWhenClosed = false
            window.close()
        }
    }

    @Test func editorWindow() throws {
        let model = makeModel(demoSong())
        model.selectedNotes = Set(model.selectedTrack!.notes.prefix(3).map(\.id))
        model.playhead = 1680
        model.preferences.inputMode = .computerKeyboard
        model.noteOn([69], source: .screenPiano)
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "editor")
        model.releaseAllNotes()
        model.preferences.inputMode = .regular
        model.showsInspector = false
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1040, height: 620), name: "editor-minimum")
    }

    /// The demo song a while later: versions from two days, and changes since.
    private func modelWithHistory() -> AppModel {
        let day = Calendar.current.startOfDay(for: .now).addingTimeInterval(15 * 3600)
        var song = demoSong()
        var history = VersionHistory()
        song.tempo = 92
        history.record(song, kind: .saved, date: day.addingTimeInterval(-90_000))
        song.tracks[1].notes.removeLast(3)
        history.record(song, kind: .saved, name: "Before chorus", date: day.addingTimeInterval(-86_000))
        song.tracks[2].volume = 0.6
        history.record(song, kind: .automatic, date: day.addingTimeInterval(-1900))
        song.tempo = 100
        history.record(song, kind: .safety, date: day.addingTimeInterval(-900))
        song.tracks[0].notes.removeLast(4)
        history.record(song, kind: .saved, date: day)
        let model = makeModel()
        song.tracks.removeLast()
        model.testOpen(song, history: history)
        return model
    }

    @Test func history() throws {
        let model = modelWithHistory()
        model.inspectorTab = .history
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "history")
        let version = try #require(model.history.versions.first { $0.name != nil })
        for scope in [RestoreChoices.Scope.everything, .parts] {
            try render(RestoreSheet(version: version, current: try #require(model.song), scope: scope).environment(model)
                .background(Color(nsColor: .windowBackgroundColor)).frame(maxHeight: .infinity, alignment: .top),
                       size: NSSize(width: 480, height: scope == .parts ? 560 : 230), name: "restore-\(scope)")
        }
        try render(VersionNameSheet(naming: .current).environment(model).background(Color(nsColor: .windowBackgroundColor)),
                   size: NSSize(width: 360, height: 190), name: "version-name")
        model.testOpen(demoSong())
        try render(InspectorView().environment(model).padding(14).background(Palette.panel),
                   size: NSSize(width: 312, height: 560), name: "history-empty")
    }

    @Test func trackInspector() throws {
        let model = makeModel(demoSong())
        model.selectedNotes = Set(model.selectedTrack!.notes.prefix(3).map(\.id))
        model.inspectorTab = .track
        try render(InspectorView().environment(model).padding(14).background(Palette.panel),
                   size: NSSize(width: 312, height: 640), name: "inspector-track")
    }

    /// Ten tracks in the ten colors, one being renamed.
    @Test func tenColors() throws {
        var song = demoSong()
        let parts = song.tracks
        song.tracks = TrackColor.allCases.enumerated().map { index, color in
            var track = parts[index % 3]
            track.id = UUID()
            track.name = color.name
            track.color = color
            for i in track.notes.indices { track.notes[i].pitch += index / 3 * 2; track.notes[i].velocity = 100 }
            return track
        }
        let model = makeModel(song)
        model.inspectorTab = .track
        model.renamingTrackID = song.tracks[1].id
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 1060), name: "ten-colors")
    }

    /// Colored notes and bars, comments with pins, the Comments tab, and both popovers.
    @Test func speed() throws {
        let model = annotatedModel()
        model.selectedNotes = Set(model.song!.tracks[0].notes[0...5].map(\.id))
        for direction in [SpeedChange.Direction.slower, .faster] {
            try render(SpeedSheet(direction: direction).environment(model).background(Color(nsColor: .windowBackgroundColor)),
                       size: NSSize(width: 360, height: 190), name: direction == .slower ? "speed-slower" : "speed-faster")
        }
        model.verticalZoom = 0.5
        model.zoom = 0.3
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1040, height: 620), name: "short-rows")
    }

    @Test func pen() throws {
        let model = makeModel(demoSong())
        model.togglePen()
        model.preferences.penShape = .seventh
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: Metrics.windowMinSize, name: "pen")
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "pen-wide")
        model.togglePen()
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: Metrics.windowMinSize, name: "pen-off")
        try render(Image(nsImage: NSCursor.pencil.image).scaleEffect(4).frame(width: 120, height: 120).background(.gray),
                   size: NSSize(width: 120, height: 120), name: "pen-cursor")
    }

    @Test func colorsAndComments() throws {
        let model = annotatedModel()
        model.inspectorTab = .comments
        model.zoom = 0.4
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "comments")
        model.verticalZoom = 1.8
        model.zoom = 0.6
        model.preferences.followPlayhead = false
        model.isPlacingComment = true
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1040, height: 620), name: "comments-zoomed")
        model.isPlacingComment = false
        model.edit(model.song!.comments[0])
        try render(CommentEditor().padding(12).frame(width: 280).environment(model).background(Color(nsColor: .windowBackgroundColor)),
                   size: NSSize(width: 280, height: 190), name: "comment-editor")
        model.edit(model.song!.coloredRanges[0])
        try render(RangeColorEditor().padding(12).frame(width: 290).environment(model).background(Color(nsColor: .windowBackgroundColor)),
                   size: NSSize(width: 290, height: 240), name: "range-editor")
        for edge in [TimeEdge.before, .after] {
            try render(TimeSheet(edge: edge).environment(model).background(Color(nsColor: .windowBackgroundColor)),
                       size: NSSize(width: 360, height: 200), name: edge == .before ? "time-before" : "time-after")
        }
        model.testOpen(demoSong())
        try render(InspectorView().environment(model).padding(14).background(Palette.panel),
                   size: NSSize(width: 312, height: 560), name: "comments-empty")
    }

    private func annotatedModel() -> AppModel {
        let model = makeModel(demoSong())
        let q = 480, notes = model.song!.tracks[0].notes
        func comment(_ text: String, done: Bool = false) {
            model.editingComment?.comment.text = text
            model.finishComment(saving: true)
            if done { model.setDone(true, for: model.song!.comments.last!.id) }
        }
        model.beginComment(onNotes: Set(notes[2...4].map(\.id)))
        comment("Try this an octave lower, and hold the last note a little longer so it runs into the next bar.")
        model.beginComment(on: NoteArea(start: 12 * q, end: 17 * q, low: 73, high: 79))
        comment("Too busy here")
        model.beginComment(onTrack: model.song!.tracks[2].id)
        comment("Check the bass volume", done: true)
        model.beginComment(onTrack: nil)
        comment("সুরটা আরেকটু ধীর হবে")
        model.beginColoring(0..<(8 * q))
        model.setRangeColor(.green)
        model.beginColoring((12 * q)..<(16 * q))
        model.setRangeColor(.purple)
        model.setRangeIsForTrack(true)
        model.finishColoring()
        model.selectedNotes = Set(notes[6...8].map(\.id))
        model.setNoteColor(.yellow)
        model.deselectAll()
        model.selectedCommentID = model.song!.comments[1].id
        return model
    }

    /// Everything that can be lit: the metronome, a muted and a soloed track, a chord and a black key.
    @Test func litControls() throws {
        let model = makeModel(demoSong())
        model.preferences.metronome = true
        model.inspectorTab = .track
        let tracks = model.song!.tracks
        model[soloOf: tracks[0].id] = true
        model[muteOf: tracks[1].id] = true
        model.playChord(0, down: true)
        model.noteOn([73], source: .screenPiano)
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "lit")
        model.releaseAllNotes()
        model.preferences.metronome = false
    }

    /// The left keys during playback.
    @Test func playingKeys() throws {
        let model = makeModel(demoSong())
        model.setColor(.purple, for: model.song!.tracks[0].id)
        model.playhead = model.song!.ticksPerQuarter * 8 + 200
        var state = try #require(PianoRollHost.state(of: model))
        state.isPlaying = true
        state.followPlayhead = false
        struct Roll: NSViewRepresentable {
            let state: RollState
            func makeNSView(context: Context) -> PianoRollView { PianoRollView(frame: .zero) }
            func updateNSView(_ view: PianoRollView, context: Context) { view.apply(state) }
        }
        try render(Roll(state: state), size: NSSize(width: 900, height: 640), name: "playing-keys")
    }

    @Test func startScreen() throws {
        let model = makeModel()
        let names = ["Morning Walk.midistudio", "Late Train.midistudio", "Bach Invention.mid", "Sketch 4.midistudio"]
        for (hours, name) in names.enumerated().reversed() {
            let url = FileManager.default.temporaryDirectory.appending(path: name)
            try Data().write(to: url)
            model.recents.add(url, song: demoSong(), date: .now.addingTimeInterval(-Double(hours) * 30_000 - 400))
        }
        model.closeSong()
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "start")
    }

    @Test func emptyWindow() throws {
        let model = makeModel()
        model.closeSong()
        try render(RootView().environment(model).environment(MIDIInput(model: model)),
                   size: NSSize(width: 1320, height: 840), name: "empty")
    }

    @Test func settingsPages() throws {
        let model = makeModel()
        try render(KeyboardSettingsPage().environment(model).frame(width: 480, height: 380).background(Palette.panel), size: NSSize(width: 480, height: 380),
                   name: "settings-keyboard")
    }

    @Test func onboardingPages() throws {
        let pages = MIDIStudioOnboarding.pages()
        #expect(pages.count == 3)
        for (index, page) in pages.enumerated() {
            for (label, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let window = OnboardingWindowController.makeWindow(
                    flow: OnboardingFlow(pages: pages, startAt: index), style: .native, live: false)
                window.appearance = NSAppearance(named: name)
                RunLoop.main.run(until: Date().addingTimeInterval(0.8))
                let frame = try #require(window.contentView?.superview)
                frame.layoutSubtreeIfNeeded()
                let rep = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
                frame.cacheDisplay(in: frame.bounds, to: rep)
                let url = Self.directory.appending(path: String(format: "onboarding-%02d-%@-%@.png", index + 1, page.id, label))
                try #require(rep.representation(using: .png, properties: [:])).write(to: url)
            }
        }
    }
}
