import AppKit
import MaclovingKit
import MIDIStudioCore
import SwiftUI

@main
struct MIDIStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var updates = UpdateController()
    private var workspace: Workspace { appDelegate.workspace }

    var body: some Scene {
        // The songs' windows are made by `Workspace`.
        Settings {
            SettingsView()
                .environment(workspace.current)
                .environment(updates)
        }
        .commands {
            AppCommands(workspace: workspace)
            // About MIDI Studio (the shared Macloving About window), Check for Updates…, Get Beta Updates and
            // Help › Report a Problem…
            if let macloving = updates.macloving {
                MaclovingCommands(macloving: macloving)
            } else {
                MaclovingAboutCommand()
            }
            CommandGroup(after: .help) {
                Button("Welcome to MIDI Studio") { MIDIStudioOnboarding.show(model: workspace.current) }
                Button("Open Source Licenses") {
                    if let url = Bundle.main.url(forResource: "LAME License", withExtension: "txt") { NSWorkspace.shared.open(url) }
                }
            }
        }
    }
}

/// Sends a standard edit action to the text field being edited. Returns false when no text is being edited, so
/// the command acts on the notes instead.
@MainActor
private func sendToTextField(_ action: String) -> Bool {
    guard let textView = NSApp.keyWindow?.firstResponder as? NSTextView, textView.isEditable else { return false }
    NSApp.sendAction(Selector(action), to: nil, from: nil)
    return true
}

struct AppCommands: Commands {
    let workspace: Workspace
    /// The song in the front window.
    private var model: AppModel { workspace.current }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Song") { workspace.newSong() }
                .keyboardShortcut("n")
            Button("Open…") { workspace.chooseFiles() }
                .keyboardShortcut("o")
            Menu("Open Recent") {
                ForEach(workspace.recents.songs) { song in
                    Button(song.name) { workspace.openRecent(song) }
                }
                Divider()
                Button("Clear Menu") { model.recents.clear() }
                    .disabled(model.recents.songs.isEmpty)
            }
            Divider()
            Button("Close Window") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w")
            Button("Close Song") { model.closeSong() }
                .keyboardShortcut("w", modifiers: [.command, .shift])
                .disabled(!model.hasSong)
        }
        CommandGroup(replacing: .saveItem) {
            // Songs save by themselves. Save chooses a folder for a new song, and keeps a version of one that has a file.
            Button(model.needsFolder ? "Save…" : "Save Version") { model.save() }
                .keyboardShortcut("s")
                .disabled(!model.hasSong)
            Button("Save As…") { model.saveAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!model.hasSong)
            Button("Save a Copy Without History…") { model.saveCopyWithoutHistory() }
                .disabled(!model.hasSong)
            Divider()
            Button("Name This Version…") { model.namingVersion = .current }
                .keyboardShortcut("s", modifiers: [.command, .option])
                .disabled(!model.hasSong)
            Button("Show Version History") {
                model.inspectorTab = .history
                model.showsInspector = true
            }
            .keyboardShortcut("y")
            .disabled(!model.hasSong)
            Divider()
            Menu("Export") {
                ExportCommands(model: model)
            }
            .disabled(!model.hasSong || model.exportProgress != nil)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(model.undoName.map { "Undo \($0)" } ?? "Undo") {
                if !sendToTextField("undo:") { model.undo() }
            }
            .keyboardShortcut("z")
            Button(model.redoName.map { "Redo \($0)" } ?? "Redo") {
                if !sendToTextField("redo:") { model.redo() }
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { if !sendToTextField("cut:") { model.cutSelection() } }
                .keyboardShortcut("x")
            Button("Copy") { if !sendToTextField("copy:") { model.copySelection() } }
                .keyboardShortcut("c")
            Button("Paste") { if !sendToTextField("paste:") { model.paste() } }
                .keyboardShortcut("v")
            Button("Duplicate") { model.duplicateSelection() }
                .keyboardShortcut("d")
                .disabled(model.selectedNotes.isEmpty)
            Button("Delete") { if !sendToTextField("delete:") { model.deleteSelectedNotes() } }
            Button("Select All") { if !sendToTextField("selectAll:") { model.selectAll() } }
                .keyboardShortcut("a")
            Button("Deselect All") { model.deselectAll() }
                .keyboardShortcut("a", modifiers: [.command, .shift])
        }
        CommandMenu("Notes") {
            Button("Transpose Up a Semitone") { model.transposeSelection(1) }
            Button("Transpose Down a Semitone") { model.transposeSelection(-1) }
            Button("Transpose Up an Octave") { model.transposeSelection(12) }
            Button("Transpose Down an Octave") { model.transposeSelection(-12) }
            Divider()
            Button("Quantize") { model.quantizeSelection() }
                .keyboardShortcut("u")
            SpeedMenu(model: model, direction: .slower)
                .disabled(model.selectedNotes.isEmpty)
            SpeedMenu(model: model, direction: .faster)
                .disabled(model.selectedNotes.isEmpty)
            Divider()
            Menu("Add Time") { AddTimeItems(model: model) }
                .disabled(!model.hasSong)
            Divider()
            NoteColorMenu(model: model)
                .disabled(model.selectedNotes.isEmpty)
            Button("Color This Stretch of Time…") { model.colorTimeOfSelection() }
                .disabled(model.selectedNotes.isEmpty)
            Button("Add Comment…") { model.addCommentAtSelection() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(!model.hasSong)
        }
        CommandMenu("Track") {
            Button("Add Track") { model.addTrack() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(!model.hasSong)
            Button("Rename Track…") { if let id = model.selectedTrackID { model.startRenaming(id) } }
                .disabled(model.selectedTrackID == nil)
            if let id = model.selectedTrackID { TrackColorMenu(model: model, trackID: id) }
            Button("Duplicate Track") { if let id = model.selectedTrackID { model.duplicateTrack(id) } }
                .disabled(model.selectedTrackID == nil)
            Button("Delete Track") { if let id = model.selectedTrackID { model.deleteTrack(id) } }
                .disabled(model.selectedTrackID == nil || (model.song?.tracks.count ?? 0) < 2)
            Divider()
            Menu("Instrument") {
                ForEach(Array(Instrument.allCases.enumerated()), id: \.element) { index, instrument in
                    Button(instrument.name) { if let id = model.selectedTrackID { model.setInstrument(instrument, for: id) } }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [.command, .option])
                }
            }
            .disabled(model.selectedTrackID == nil)
            Button("Mute") { if let id = model.selectedTrackID { model.toggleMute(id) } }
                .disabled(model.selectedTrackID == nil)
            Button("Solo") { if let id = model.selectedTrackID { model.toggleSolo(id) } }
                .disabled(model.selectedTrackID == nil)
        }
        CommandMenu("Transport") {
            Button(model.isPlaying ? "Stop" : "Play") { model.togglePlay() }
                .disabled(!model.hasSong)
            Button("Go to Start") { model.goToStart() }
                .disabled(!model.hasSong)
            Button(model.isRecording ? "Stop Recording" : "Record") { model.toggleRecord() }
                .keyboardShortcut("r")
                .disabled(!model.hasSong)
            Divider()
            Toggle("Metronome", isOn: Binding(get: { model.preferences.metronome }, set: { _ in model.toggleMetronome() }))
            Toggle("Count In When Recording", isOn: Binding(get: { model.preferences.countIn },
                                                             set: { model.preferences.countIn = $0 }))
            Toggle("Follow Playhead", isOn: Binding(get: { model.preferences.followPlayhead },
                                                    set: { model.preferences.followPlayhead = $0 }))
        }
        // The sidebar is always visible (Macloving window profile), so there is no Show/Hide Sidebar item.
        CommandGroup(replacing: .sidebar) {}
        CommandGroup(before: .toolbar) {
            Toggle("Keyboard Mode", isOn: Binding(get: { model.preferences.inputMode == .computerKeyboard },
                                                  set: { model.releaseAllNotes(); model.preferences.inputMode = $0 ? .computerKeyboard : .regular }))
                .keyboardShortcut("k")
            Button(model.preferences.showOtherTracks ? "Hide Notes of Other Tracks" : "Show Notes of Other Tracks") {
                model.preferences.showOtherTracks.toggle()
            }
            Button("Show Comments") {
                model.inspectorTab = .comments
                model.showsInspector = true
            }
            .disabled(!model.hasSong)
            Button(model.showsInspector ? "Hide Inspector" : "Show Inspector") { model.showsInspector.toggle() }
                .keyboardShortcut("i", modifiers: [.command, .option])
            Divider()
            Button("Zoom In") { model.zoomIn() }
                .keyboardShortcut("=")
                .disabled(!model.canZoomIn || !model.hasSong)
            Button("Zoom Out") { model.zoomOut() }
                .keyboardShortcut("-")
                .disabled(!model.canZoomOut || !model.hasSong)
            Button("Taller Rows") { model.zoomVertically(by: 1.25) }
                .disabled(model.verticalZoom >= AppModel.verticalZoomRange.upperBound || !model.hasSong)
            Button("Shorter Rows") { model.zoomVertically(by: 0.8) }
                .disabled(model.verticalZoom <= AppModel.verticalZoomRange.lowerBound || !model.hasSong)
            Button("Actual Size") { model.resetZoom() }
                .keyboardShortcut("0")
                .disabled(!model.hasSong)
            Divider()
        }
    }
}

/// Opens songs and MIDI files from Finder and the Dock, and saves the songs before quitting.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let workspace = Workspace()
    private var hasLaunched = false
    /// The app's own delegate, for tests: `NSApp.delegate` is SwiftUI's.
    private(set) static weak var running: AppDelegate?
    /// Files opened before the app was ready.
    private var pendingOpen: [URL] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Always dark, also for menus, sheets and the other windows.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        // As a unit-test host the app never activates or shows a Dock icon, so test runs don't take focus.
        if AppConfiguration.isRunningTests { NSApp.setActivationPolicy(.prohibited) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppConfiguration.isRunningTests else {
            Self.running = self
            hasLaunched = true
            return
        }
        workspace.keyboard.start()
        workspace.midi.start()
        workspace.restoreSession()
        hasLaunched = true
        workspace.open(pendingOpen)
        pendingOpen = []
        MIDIStudioOnboarding.showIfNeeded(model: workspace.current)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if hasLaunched { workspace.open(urls) } else { pendingOpen += urls }
    }

    /// A click on the Dock icon while only Settings is open, or nothing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard workspace.windows.isEmpty else { return true }
        workspace.show(workspace.current)
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace.prepareToQuit() ? .terminateNow : .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Updates come from macloving.app: MaclovingKit runs Sparkle 2 against
/// https://macloving.app/api/v1/apps/midistudio/appcast.xml (Info.plist carries only `SUPublicEDKey`).
/// Unit tests never start the updater.
@MainActor
@Observable
final class UpdateController {
    @ObservationIgnored let macloving: Macloving?
    private(set) var revision = 0

    init(startUpdater: Bool = !AppConfiguration.isRunningTests) {
        macloving = startUpdater ? Macloving(appSlug: AppConfiguration.maclovingSlug) : nil
    }

    var isAvailable: Bool { macloving != nil }

    var automaticallyChecks: Bool {
        get {
            _ = revision
            return macloving?.updates.controller.updater.automaticallyChecksForUpdates ?? false
        }
        set {
            macloving?.updates.controller.updater.automaticallyChecksForUpdates = newValue
            revision += 1
        }
    }

    var betaUpdates: Bool {
        get {
            _ = revision
            return macloving?.updates.betaUpdates ?? false
        }
        set {
            macloving?.updates.betaUpdates = newValue
            revision += 1
        }
    }

    func checkForUpdates() { macloving?.updates.checkForUpdates() }
}
