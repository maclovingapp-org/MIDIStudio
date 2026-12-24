import AppKit
import MIDIStudioCore
import Observation
import OSLog
import SwiftUI
import UniformTypeIdentifiers

enum AppConfiguration {
    static let appName = "MIDI Studio"
    static let maclovingSlug = "midistudio"
    static let log = Logger(subsystem: "com.macloving.midistudio", category: "app")
    static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || NSClassFromString("XCTestCase") != nil
}

/// Where a live note came from.
enum NoteSource: Hashable {
    case computerKey(UInt16)
    case screenPiano
    case midi(channel: Int)
}

/// The app's state: the open song, selection, undo history, playback, recording and live input.
@MainActor
@Observable
final class AppModel {
    let preferences: Preferences
    @ObservationIgnored let audio: PlaybackEngine
    /// All open songs. Nil in tests of a single song.
    @ObservationIgnored weak var workspace: Workspace?
    @ObservationIgnored weak var window: NSWindow?

    // MARK: Document

    /// The open song, or nil when nothing is open (the drop screen shows).
    private(set) var song: Song? { didSet { songEnd = song?.end ?? 0 } }
    /// The song's `end`, which is read for every frame of playback.
    @ObservationIgnored private(set) var songEnd = 0
    /// Changes on every edit, so views redraw only when the song really changed.
    private(set) var revision = 0
    private(set) var fileURL: URL?
    /// Whether the song has changes that aren't in its file yet. Autosave writes them within a few seconds.
    private(set) var isDirty = false
    let library: SongLibrary
    @ObservationIgnored private var autosaveTask: Task<Void, Never>?
    /// Counts edits, so a save knows whether the song changed while it was written.
    @ObservationIgnored private var changeCount = 0
    /// Counts saves and opened songs, so a slow background save never overwrites a newer one or another song's file.
    @ObservationIgnored private var saveCount = 0
    static let autosaveDelay: Duration = .seconds(2)

    /// The name of the MIDI file an unsaved song came from.
    private(set) var importedName: String?
    /// That MIDI file, until the song has a file of its own.
    @ObservationIgnored private(set) var importedURL: URL?
    /// MIDI files dropped on this song, while the app asks what to do with them.
    var midiDrop: MIDIDrop?
    /// The song's versions, saved inside its file.
    private(set) var history = VersionHistory()
    /// When the app last looked at making an automatic version.
    @ObservationIgnored private var lastAutomaticVersion = Date.now
    static let automaticVersionInterval: TimeInterval = 300
    let recents: RecentSongs

    /// Whether the song is only in the app's own folder, or not saved at all yet.
    var needsFolder: Bool { fileURL == nil || library.contains(fileURL) }
    @ObservationIgnored private var keptOpeningVersion = false

    var title: String { fileURL?.deletingPathExtension().lastPathComponent ?? importedName ?? "Untitled" }

    // MARK: Selection and view

    var selectedTrackID: Track.ID?
    var selectedNotes: Set<Note.ID> = []
    /// Horizontal zoom; 1 shows a quarter note as 96 pt.
    var zoom: Double = 1
    /// The track whose name is being edited in the sidebar.
    var renamingTrackID: Track.ID?
    /// How tall the piano roll's rows are; 1 shows a row as 14 pt.
    var verticalZoom: Double = 1
    static let verticalZoomRange: ClosedRange<Double> = 0.5...2.5
    /// The comment that is marked in the piano roll and the sidebar.
    var selectedCommentID: SongComment.ID?
    /// The comment being written or changed.
    var editingComment: CommentDraft?
    /// Whether the next click or drag in the piano roll puts a comment there.
    var isPlacingComment = false
    /// Clicks in the piano roll draw notes.
    var isPenOn = false
    var showsDoneComments = false
    /// Where the piano roll should scroll to.
    var reveal: RevealRequest?
    /// The stretch of time being selected in the ruler, and then the one that gets a color.
    var timeSelection: Range<Int>?
    var editingRange: RangeDraft?
    var showsInspector = true
    var inspectorTab = InspectorTab.song
    /// The version whose restore window is open.
    var restoringVersion: SongVersion?
    /// What the version name window is naming.
    var namingVersion: VersionNaming?
    var speedPrompt: SpeedPrompt?
    var timePrompt: TimePrompt?
    static let zoomRange: ClosedRange<Double> = 0.125...8
    /// Length of notes drawn with a double-click; follows the last note resized.
    var drawLength: Int?

    // MARK: Transport

    /// The play position in ticks.
    var playhead = 0
    private(set) var isPlaying = false
    private(set) var isRecording = false
    private(set) var isCountingIn = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var recordStart = 0

    // MARK: Live input

    /// The octave the A key plays (C4 = middle C).
    var octave = KeyboardLayout.defaultOctave
    var velocity = KeyboardLayout.defaultVelocity
    /// Pitches sounding now, from any source, for the on-screen piano and the piano roll's keys.
    private(set) var heldPitches: [Int: Int] = [:]
    private(set) var activeChords: Set<Int> = []
    @ObservationIgnored private var sourceNotes: [NoteSource: [Int]] = [:]
    @ObservationIgnored private var liveTrack: Track.ID?
    /// Notes recorded in this take; drawn live, added to the track when recording stops.
    private(set) var recordedNotes: [Note] = []
    @ObservationIgnored private var openRecording: [Int: (start: Int, velocity: Int)] = [:]

    // MARK: Undo

    private struct Snapshot {
        var song: Song
        var selectedTrackID: Track.ID?
        var selectedNotes: Set<Note.ID>
        var name: String
    }
    @ObservationIgnored private var undoStack: [Snapshot] = []
    @ObservationIgnored private var redoStack: [Snapshot] = []
    @ObservationIgnored private var lastCoalesce: (key: String, time: Date)?
    private(set) var undoName: String?
    private(set) var redoName: String?

    // MARK: Messages and export

    var alert: AppAlert?
    private(set) var exportProgress: Double?
    @ObservationIgnored private var exportJob: ExportJob?
    @ObservationIgnored private let clipboard: NoteClipboard
    var hasClipboard: Bool { !clipboard.notes.isEmpty }

    init(preferences: Preferences = Preferences(), audio: PlaybackEngine? = nil, library: SongLibrary = .standard(),
         recents: RecentSongs? = nil, clipboard: NoteClipboard? = nil) {
        self.preferences = preferences
        self.library = library
        self.recents = recents ?? RecentSongs(defaults: preferences.defaults, library: library)
        self.clipboard = clipboard ?? NoteClipboard()
        // Tests never open the Mac's audio device.
        self.audio = audio ?? PlaybackEngine(offline: AppConfiguration.isRunningTests)
    }

    // MARK: - Derived

    var selectedTrackIndex: Int? { song?.trackIndex(selectedTrackID) }
    var selectedTrack: Track? { selectedTrackIndex.flatMap { song?.tracks[$0] } }
    var hasSong: Bool { song != nil }

    /// The notes edit commands work on: the selection, or the whole selected track when nothing is selected.
    var editTargets: Set<Note.ID> {
        if !selectedNotes.isEmpty { return selectedNotes }
        return Set(selectedTrack?.notes.map(\.id) ?? [])
    }

    /// Ticks the editor shows: the song plus room to keep writing.
    var editorLength: Int {
        guard let song else { return 0 }
        let content = max(songEnd, playhead, recordedNotes.map(\.end).max() ?? 0)
        let bars = max(32, Int(ceil(Double(content) / Double(song.ticksPerBar))) + 8)
        return bars * song.ticksPerBar
    }

    // MARK: - Documents

    func newSong() {
        stop()
        guard keepChanges() else { return }
        var song = Song()
        song.tracks = [Track(name: song.unusedTrackName(for: preferences.newTrackInstrument),
                             instrument: preferences.newTrackInstrument)]
        open(song)
    }

    static func canOpen(_ url: URL) -> Bool { isSong(url) || ["mid", "midi", "smf", "kar"].contains(url.pathExtension.lowercased()) }
    static func isSong(_ url: URL) -> Bool { url.pathExtension.lowercased() == SongFile.fileExtension }

    static func readMIDI(_ url: URL) throws -> Song {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return try MIDIFile.read(Data(contentsOf: url))
    }

    /// Opens a song with its versions, or imports a MIDI file as a new song, in this window. The workspace picks the window.
    func openFile(_ url: URL) {
        stop()
        guard keepChanges() else { return }
        do {
            if Self.isSong(url) {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                let file = try SongFile(data: Data(contentsOf: url))
                open(file.song, history: file.history, url: url)
            } else {
                open(try Self.readMIDI(url), importedURL: url)
            }
            noteRecent(url)
        } catch {
            alert = AppAlert(title: "Couldn’t open “\(url.lastPathComponent)”", message: error.localizedDescription)
        }
    }

    func openRecent(_ recent: RecentSong) {
        guard let url = recents.url(for: recent) else {
            recents.remove(recent)
            alert = AppAlert(title: "Couldn’t find “\(recent.name)”", message: "The file was moved or deleted.")
            return
        }
        openFile(url)
    }

    private func noteRecent(_ url: URL) {
        guard let song else { return }
        // Making a bookmark needs access to the file.
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        recents.add(url, song: song)
        if !AppConfiguration.isRunningTests, !library.contains(url) { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
    }

    /// Opens a song without a file (tests and previews).
    func testOpen(_ song: Song, history: VersionHistory = VersionHistory()) { open(song, history: history) }

    private func open(_ song: Song, history: VersionHistory = VersionHistory(), url: URL? = nil, importedURL: URL? = nil) {
        var song = song
        song.assignTrackColors()
        self.song = song
        self.history = history
        self.importedURL = importedURL
        importedName = importedURL?.deletingPathExtension().lastPathComponent
        midiDrop = nil
        cancelAutosave()
        keptOpeningVersion = false
        renamingTrackID = nil
        resetAnnotationEditing()
        lastAutomaticVersion = .now
        fileURL = url
        isDirty = false
        selectedTrackID = song.tracks.first?.id
        selectedNotes = []
        playhead = 0
        zoom = 1
        drawLength = nil
        recordedNotes = []
        restoringVersion = nil
        namingVersion = nil
        speedPrompt = nil
        timePrompt = nil
        undoStack = []
        redoStack = []
        lastCoalesce = nil
        updateUndoNames()
        revision += 1
        audio.sync(song)
        workspace?.saveSession()
    }

    /// Closes the song and goes back to the start screen.
    func closeSong() {
        guard song != nil else { return }
        stop()
        guard keepChanges() else { return }
        cancelAutosave()
        renamingTrackID = nil
        resetAnnotationEditing()
        song = nil
        history = VersionHistory()
        importedName = nil
        importedURL = nil
        fileURL = nil
        isDirty = false
        selectedTrackID = nil
        selectedNotes = []
        restoringVersion = nil
        namingVersion = nil
        speedPrompt = nil
        timePrompt = nil
        undoStack = []
        redoStack = []
        updateUndoNames()
        revision += 1
        workspace?.saveSession()
    }

    @discardableResult
    func save() -> Bool {
        guard song != nil else { return false }
        guard let url = fileURL, !needsFolder else { return saveAs() }
        do {
            try write(to: currentPlace(of: url))
            return true
        } catch {
            // The file may have become read-only or its disk unavailable: ask where to save instead.
            return saveAs()
        }
    }

    @discardableResult
    func saveAs() -> Bool {
        guard song != nil, let url = askWhereToSave(.midiStudioSong, name: title, message: nil) else { return false }
        if let other = workspace?.model(for: url), other !== self {
            alert = AppAlert(title: "“\(other.title)” is open in another window", message: "Close that song first, or choose another name.")
            return false
        }
        do {
            try write(to: url)
            return true
        } catch {
            alert = AppAlert(title: "Couldn’t save the song", message: error.localizedDescription)
            return false
        }
    }

    /// Saves the song and its versions to `url`, with this save as a version, and makes it the song's file. A song that
    /// was in the app's own folder moves out of it.
    func write(to url: URL) throws {
        guard let song else { return }
        let old = fileURL
        var history = history
        history.record(song, kind: .saved)
        try write(SongFile(song: song, history: history).data(), to: url)
        self.history = history
        lastAutomaticVersion = .now
        cancelAutosave()
        fileURL = url
        importedName = nil
        importedURL = nil
        isDirty = false
        noteRecent(url)
        defer { workspace?.saveSession() }
        if let old, library.contains(old), old.standardizedFileURL != url.standardizedFileURL {
            try? FileManager.default.removeItem(at: old)
            recents.forget(old)
        }
    }

    // MARK: - Autosave

    /// Call after anything that belongs in the song's file changed.
    private func noteChange() {
        isDirty = true
        changeCount += 1
        scheduleAutosave()
    }

    private func scheduleAutosave() {
        guard autosaveTask == nil else { return }
        autosaveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.autosaveDelay)
            guard !Task.isCancelled else { return }
            await self?.autosaveInBackground()
        }
    }

    private func cancelAutosave() {
        autosaveTask?.cancel()
        autosaveTask = nil
        saveCount += 1
    }

    /// Packs the song away from the main thread, then writes it unless it was saved or closed meanwhile.
    private func autosaveInBackground() async {
        guard let song, isDirty else { autosaveTask = nil; return }
        let file = SongFile(song: song, history: history)
        let changes = changeCount, saves = saveCount
        let data = await Task.detached(priority: .utility) { try? file.data() }.value
        guard saves == saveCount else { return }
        autosaveTask = nil
        guard let data, autosave(data) else { return }
        if changes == changeCount { isDirty = false } else { scheduleAutosave() }
    }

    /// Saves pending changes right away.
    @discardableResult
    func autosaveNow() -> Bool {
        guard let song, isDirty else { return true }
        cancelAutosave()
        guard let data = try? SongFile(song: song, history: history).data(), autosave(data) else { return false }
        isDirty = false
        return true
    }

    /// Writes to the song's file, or to the app's own folder when it has none or its file can't be written.
    private func autosave(_ data: Data) -> Bool {
        if let url = fileURL {
            do {
                let url = try currentPlace(of: url)
                try write(data, to: url)
                let moved = url != fileURL
                fileURL = url
                noteRecent(url)
                if moved { workspace?.saveSession() }
                return true
            } catch {
                AppConfiguration.log.error("Autosave failed: \(error.localizedDescription)")
            }
        }
        let lost = fileURL
        do {
            let url = try library.newFile(named: title)
            try write(data, to: url)
            fileURL = url
            importedName = nil
            importedURL = nil
            noteRecent(url)
            workspace?.saveSession()
            if let lost {
                alert = AppAlert(title: "Couldn’t save to “\(lost.lastPathComponent)”",
                                 message: "The file was moved or deleted, or can’t be changed. MIDI Studio now keeps the song itself. Choose File › Save… to put it in a folder.")
            }
            return true
        } catch {
            AppConfiguration.log.error("Autosave to the app's folder failed: \(error.localizedDescription)")
            return false
        }
    }

    /// The song's file, followed when it was renamed or moved in Finder. Throws when it's gone, so a deleted file
    /// doesn't come back by itself.
    private func currentPlace(of url: URL) throws -> URL {
        // Without access, the sandbox can make a file that's there look missing.
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) { return url }
        guard let moved = recents.movedFile(from: url) else { throw CocoaError(.fileNoSuchFile) }
        recents.forget(url)
        return moved
    }

    /// Moves a song that only the app keeps to the Trash.
    func trashSong(_ recent: RecentSong) {
        guard let url = recents.url(for: recent), library.contains(url), url != fileURL else { return }
        if workspace?.model(for: url) != nil {
            alert = AppAlert(title: "“\(recent.name)” is open in another window", message: "Close it there first, then move it to the Trash.")
            return
        }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            recents.remove(recent)
        } catch {
            alert = AppAlert(title: "Couldn’t move “\(recent.name)” to the Trash", message: error.localizedDescription)
        }
    }

    /// Saves a copy that holds only the song as it is now. The open song keeps its file and versions.
    func saveCopyWithoutHistory() {
        guard let song, let url = askWhereToSave(.midiStudioSong, name: title + " Copy",
                                                 message: "The copy has the song as it is now, without earlier versions.") else { return }
        export(to: url) { try SongFile(song: song).data() }
    }

    func exportMIDI() {
        guard let song, let url = askWhereToSave(.midi, name: title, message: nil) else { return }
        export(to: url) { MIDIFile.write(song) }
    }

    private func export(to url: URL, _ data: () throws -> Data) {
        do {
            // Writing over the open song would silently drop its versions.
            guard url.standardizedFileURL != fileURL?.standardizedFileURL else { throw CocoaError(.fileWriteFileExists) }
            try write(data(), to: url)
            revealInFinder(url)
        } catch {
            alert = AppAlert(title: "Couldn’t save “\(url.lastPathComponent)”", message: error.localizedDescription)
        }
    }

    private func askWhereToSave(_ type: UTType?, name: String, message: String?) -> URL? {
        let panel = NSSavePanel()
        if let type { panel.allowedContentTypes = [type] }
        panel.nameFieldStringValue = name + (type?.preferredFilenameExtension.map { "." + $0 } ?? "")
        panel.isExtensionHidden = false
        if let message { panel.message = message }
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func write(_ data: Data, to url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        try data.write(to: url, options: .atomic)
    }

    private func revealInFinder(_ url: URL) {
        guard !AppConfiguration.isRunningTests else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    /// Saves pending changes before the song closes. Asks only when nothing can be written, such as on a full disk.
    /// Returns false when the person cancels.
    func keepChanges() -> Bool {
        finishComment(saving: true)
        guard isDirty, song != nil else { return true }
        if autosaveNow() { return true }
        let alert = NSAlert()
        alert.messageText = "“\(title)” couldn’t be saved."
        alert.informativeText = "The latest changes will be lost if you don’t save them somewhere else."
        alert.addButton(withTitle: "Save As…")
        alert.addButton(withTitle: "Cancel")
        let dontSave = alert.addButton(withTitle: "Don’t Save")
        dontSave.hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn: return saveAs()
        case .alertSecondButtonReturn: return false
        default: return true
        }
    }

    // MARK: - Audio export

    func exportAudio(_ format: AudioFormat) {
        guard let song else { return }
        stop()
        guard let url = askWhereToSave(UTType(filenameExtension: format.fileExtension), name: title, message: nil) else { return }
        runExport(reveal: url) { progress in
            try AudioRenderer.render(song, to: url, format: format, progress: progress)
        }
    }

    /// Exports every audible track to its own file, in a new folder.
    func exportTracks(_ format: AudioFormat) {
        guard let song else { return }
        stop()
        let message = "Choose a name for the folder. Each track becomes one \(format.name) file, and all files are equally long."
        guard let folder = askWhereToSave(nil, name: title + " Tracks", message: message) else { return }
        runExport(reveal: folder) { progress in
            try AudioRenderer.renderTracks(song, to: folder, format: format, progress: progress)
        }
    }

    private func runExport(reveal url: URL, _ work: @escaping @Sendable ((Double) -> Bool) throws -> Void) {
        let job = ExportJob()
        exportJob = job
        exportProgress = 0
        Task { [weak self] in
            let failure = await Task.detached(priority: .userInitiated) { () -> Error? in
                do {
                    try work { fraction in
                        Task { @MainActor [weak self] in
                            guard let self, exportJob === job else { return }
                            exportProgress = fraction
                        }
                        return !job.isCancelled
                    }
                    return nil
                } catch {
                    return error
                }
            }.value
            guard let self else { return }
            exportProgress = nil
            exportJob = nil
            if let failure {
                if !job.isCancelled { alert = AppAlert(title: "Couldn’t export the audio", message: failure.localizedDescription) }
            } else {
                revealInFinder(url)
            }
        }
    }

    func cancelExport() { exportJob?.cancel() }

    // MARK: - Versions

    /// Keeps the song as it is now as a version with a name. It's written with the next autosave.
    func nameCurrentVersion(_ name: String) {
        guard let song else { return }
        history.record(song, kind: .saved, name: name)
        noteChange()
    }

    func renameVersion(_ id: SongVersion.ID, to name: String) {
        history.rename(id, to: name)
        noteChange()
    }

    func deleteVersion(_ id: SongVersion.ID) {
        history.remove(id)
        noteChange()
    }

    /// Brings back the whole song from a version. The song as it is now is kept as a version first.
    func restoreAll(from version: SongVersion) {
        keepSafetyVersion()
        perform("Restore Version") { $0 = $0.restoringAll(from: version.song) }
    }

    /// Brings back only the chosen parts of a version.
    func restore(_ request: RestoreRequest, from version: SongVersion) {
        guard !request.isEmpty else { return }
        keepSafetyVersion()
        perform("Restore Version") { $0 = $0.restoring(request, from: version.song) }
    }

    private func keepSafetyVersion() {
        guard let song else { return }
        history.record(song, kind: .safety)
        lastAutomaticVersion = .now
    }

    /// Keeps the song as it was before an edit: as it was opened, before its first change (autosave writes over the file),
    /// then every five minutes of work.
    private func keepAutomaticVersion(of song: Song, now: Date) {
        let isFirst = !keptOpeningVersion && song.noteCount > 0
        keptOpeningVersion = true
        guard isFirst || now.timeIntervalSince(lastAutomaticVersion) >= Self.automaticVersionInterval else { return }
        lastAutomaticVersion = now
        history.record(song, kind: .automatic, date: now)
    }

    // MARK: - Undo

    /// Applies an edit as one undoable step. Edits with the same `coalesce` key within a second share one step
    /// (dragging a slider). Colors and comments aren't music: they make no version and don't touch what's playing.
    func perform(_ name: String, coalesce: String? = nil, isMusic: Bool = true, now: Date = .now, _ change: (inout Song) -> Void) {
        guard var song else { return }
        if isMusic { keepAutomaticVersion(of: song, now: now) }
        let coalescing = coalesce != nil && lastCoalesce?.key == coalesce
            && now.timeIntervalSince(lastCoalesce!.time) < 1
        if !coalescing {
            undoStack.append(Snapshot(song: song, selectedTrackID: selectedTrackID, selectedNotes: selectedNotes, name: name))
            trimUndo()
            redoStack = []
        }
        lastCoalesce = coalesce.map { ($0, now) }
        change(&song)
        song.assignTrackColors()
        song.updateAnnotations()
        self.song = song
        songChanged(isMusic: isMusic)
        updateUndoNames()
    }

    /// The most notes the undo steps may keep, about 200 MB. Steps share the tracks they didn't change.
    static let maximumUndoNotes = 4_000_000

    /// How many steps can be undone.
    var undoCount: Int { undoStack.count }

    /// Drops the oldest steps when there are over 200, or when they hold too many notes together.
    private func trimUndo() {
        if undoStack.count > 200 { undoStack.removeFirst() }
        var seen: Set<UnsafeRawPointer> = [], notes = 0
        for index in undoStack.indices.reversed() {
            for track in undoStack[index].song.tracks {
                let isNew = track.notes.withUnsafeBytes { bytes in bytes.baseAddress.map { seen.insert($0).inserted } ?? false }
                if isNew { notes += track.notes.count }
            }
            // The latest step always stays.
            if notes > Self.maximumUndoNotes, index < undoStack.count - 1 {
                undoStack.removeFirst(index + 1)
                return
            }
        }
    }

    func undo() {
        guard let song, let snapshot = undoStack.popLast() else { return }
        redoStack.append(Snapshot(song: song, selectedTrackID: selectedTrackID, selectedNotes: selectedNotes, name: snapshot.name))
        restore(snapshot)
    }

    func redo() {
        guard let song, let snapshot = redoStack.popLast() else { return }
        undoStack.append(Snapshot(song: song, selectedTrackID: selectedTrackID, selectedNotes: selectedNotes, name: snapshot.name))
        restore(snapshot)
    }

    private func restore(_ snapshot: Snapshot) {
        // Keys held now would never be let go of on the track they sound on.
        if snapshot.selectedTrackID != selectedTrackID { releaseAllNotes() }
        song = snapshot.song
        selectedTrackID = snapshot.selectedTrackID
        selectedNotes = snapshot.selectedNotes
        lastCoalesce = nil
        songChanged()
        updateUndoNames()
    }

    private func updateUndoNames() {
        undoName = undoStack.last?.name
        redoName = redoStack.last?.name
    }

    private func songChanged(isMusic: Bool = true) {
        guard let song else { return }
        noteChange()
        revision += 1
        if selectedTrackID == nil || song.trackIndex(selectedTrackID) == nil { selectedTrackID = song.tracks.first?.id }
        if let track = selectedTrack {
            let ids = Set(track.notes.map(\.id))
            selectedNotes.formIntersection(ids)
        } else {
            selectedNotes = []
        }
        if selectedCommentID != nil, !song.comments.contains(where: { $0.id == selectedCommentID }) { selectedCommentID = nil }
        guard isMusic else { return }
        audio.sync(song)
        if isPlaying && !isRecording { restartPlayback() }
    }

    // MARK: - Notes

    func selectAll() { selectedNotes = Set(selectedTrack?.notes.map(\.id) ?? []) }

    func deselectAll() {
        selectedNotes = []
        selectedCommentID = nil
    }

    /// Adds a note where the person double-clicked and selects it.
    func newNoteLength(in song: Song) -> Int {
        max(drawLength ?? preferences.grid.ticks(in: song) ?? song.ticksPerQuarter, 1)
    }

    func addNote(pitch: Int, at tick: Int) {
        guard let song, let track = selectedTrackID else { return }
        let note = Note(pitch: pitch, start: song.snapDown(tick, to: preferences.grid), duration: newNoteLength(in: song),
                        velocity: velocity)
        perform("Add Note") { $0.addNote(note, to: track) }
        selectedNotes = [note.id]
        audition(pitch)
    }

    func deleteSelectedNotes() {
        guard let track = selectedTrackID, !selectedNotes.isEmpty else { return }
        let ids = selectedNotes
        perform(ids.count == 1 ? "Delete Note" : "Delete Notes") { $0.deleteNotes(ids, in: track) }
        selectedNotes = []
    }

    func deleteNotes(_ ids: Set<Note.ID>) {
        guard let track = selectedTrackID, !ids.isEmpty else { return }
        perform(ids.count == 1 ? "Delete Note" : "Delete Notes") { $0.deleteNotes(ids, in: track) }
        selectedNotes.subtract(ids)
    }

    func moveNotes(_ ids: Set<Note.ID>, byTicks dt: Int, semitones dp: Int, copying: Bool = false) {
        guard let track = selectedTrackID, !ids.isEmpty, dt != 0 || dp != 0 || copying else { return }
        if copying {
            guard let song else { return }
            let copies = song.notes(ids, in: track).filter { (0...127).contains($0.pitch + dp) && $0.start + dt >= 0 }.map {
                $0.copy(byTicks: dt, semitones: dp)
            }
            perform(copies.count == 1 ? "Copy Note" : "Copy Notes") { $0.addNotes(copies, to: track) }
            selectedNotes = Set(copies.map(\.id))
        } else {
            perform(dp != 0 && dt == 0 ? "Transpose" : "Move Notes") { $0.moveNotes(ids, in: track, byTicks: dt, semitones: dp) }
        }
    }

    func resizeNotes(_ ids: Set<Note.ID>, byTicks dt: Int) {
        guard let track = selectedTrackID, !ids.isEmpty, dt != 0 else { return }
        perform("Change Length") { $0.resizeNotes(ids, in: track, byTicks: dt) }
        if let first = song?.notes(ids, in: track).first { drawLength = first.duration }
    }

    func setVelocity(_ velocity: Int, for ids: Set<Note.ID>) {
        guard let track = selectedTrackID, !ids.isEmpty else { return }
        perform("Change Velocity", coalesce: "velocity") { $0.setVelocity(velocity, for: ids, in: track) }
    }

    func transposeSelection(_ semitones: Int) {
        let ids = editTargets
        guard let track = selectedTrackID, !ids.isEmpty else { return }
        perform("Transpose") { $0.transpose(ids, in: track, semitones: semitones) }
    }

    /// Moves the selection by one grid step (a sixteenth when the grid is off).
    func nudgeSelection(steps: Int) {
        guard let song, !selectedNotes.isEmpty else { return }
        let step = preferences.grid.ticks(in: song) ?? song.ticksPerQuarter / 4
        moveNotes(selectedNotes, byTicks: step * steps, semitones: 0)
    }

    /// Makes the selected notes, and the track's notes between them, slower or faster.
    func changeSpeed(_ change: SpeedChange) {
        guard let track = selectedTrackID, !selectedNotes.isEmpty else { return }
        let ids = selectedNotes
        perform(change.direction.title) { $0.changeSpeed(of: ids, in: track, by: change) }
    }

    /// How long the selected notes last before and after: "2 → 2.5 bars".
    func speedPreview(_ change: SpeedChange) -> String? {
        guard let song, let track = selectedTrackID, let span = song.span(of: selectedNotes, in: track) else { return nil }
        let bars = Double(span.count) / Double(song.ticksPerBar)
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2))
        return "\(bars.formatted(format)) → \((bars * change.factor).formatted(format)) bars"
    }

    func quantizeSelection() {
        let ids = editTargets
        guard let track = selectedTrackID, !ids.isEmpty else { return }
        let grid = preferences.grid == .off ? GridValue.sixteenth : preferences.grid
        perform("Quantize") { $0.quantize(ids, in: track, to: grid) }
    }

    func copySelection() {
        guard let song, let track = selectedTrackID, !selectedNotes.isEmpty else { return }
        clipboard.copy(song.notes(selectedNotes, in: track), ticksPerQuarter: song.ticksPerQuarter)
    }

    func cutSelection() {
        copySelection()
        guard !clipboard.notes.isEmpty, !selectedNotes.isEmpty else { return }
        let ids = selectedNotes
        guard let track = selectedTrackID else { return }
        perform("Cut") { $0.deleteNotes(ids, in: track) }
        selectedNotes = []
    }

    /// Pastes at the playhead into the selected track.
    func paste() {
        guard let song, let track = selectedTrackID, !clipboard.notes.isEmpty else { return }
        let notes = Song.pasted(clipboard.notes(ticksPerQuarter: song.ticksPerQuarter), at: playhead)
        perform("Paste") { $0.addNotes(notes, to: track) }
        selectedNotes = Set(notes.map(\.id))
    }

    /// Copies the selection to right after itself.
    func duplicateSelection() {
        guard let song, let track = selectedTrackID, !selectedNotes.isEmpty else { return }
        let notes = song.notes(selectedNotes, in: track)
        guard let start = notes.map(\.start).min(), let end = notes.map(\.end).max() else { return }
        let step = preferences.grid.ticks(in: song) ?? 1
        let length = Int((Double(end - start) / Double(step)).rounded(.up)) * step
        moveNotes(selectedNotes, byTicks: max(length, step), semitones: 0, copying: true)
    }

    /// Plays one note briefly on the selected track (clicking or moving a note).
    func audition(_ pitch: Int) {
        guard let track = selectedTrackID, !isRecording else { return }
        audio.noteOn(pitch, velocity: velocity, track: track)
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if heldPitches[pitch] == nil { audio.noteOff(pitch, track: track) }
        }
    }

    // MARK: - Tracks

    func selectTrack(_ id: Track.ID) {
        guard id != selectedTrackID else { return }
        releaseAllNotes()
        selectedTrackID = id
        selectedNotes = []
        selectedCommentID = nil
    }

    func addTrack(_ instrument: Instrument? = nil) {
        let instrument = instrument ?? preferences.newTrackInstrument
        var newID: Track.ID?
        perform("Add Track") { newID = $0.addTrack(instrument: instrument) }
        if let newID { selectTrack(newID) }
    }

    func duplicateTrack(_ id: Track.ID) {
        var newID: Track.ID?
        perform("Duplicate Track") { newID = $0.duplicateTrack(id) }
        if let newID { selectTrack(newID) }
    }

    func deleteTrack(_ id: Track.ID) {
        guard let song, song.tracks.count > 1 else { return }
        let index = song.trackIndex(id) ?? 0
        keepSafetyVersion()
        perform("Delete Track") { $0.removeTrack(id) }
        if selectedTrackID == id || selectedTrackID == nil, let tracks = self.song?.tracks {
            selectedTrackID = tracks[min(index, tracks.count - 1)].id
            selectedNotes = []
        }
    }

    func renameTrack(_ id: Track.ID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = song?.trackIndex(id), song?.tracks[index].name != name else { return }
        perform("Rename Track") { $0.tracks[index].name = name }
    }

    func startRenaming(_ id: Track.ID) {
        selectTrack(id)
        renamingTrackID = id
    }

    func setColor(_ color: TrackColor, for id: Track.ID) {
        guard let index = song?.trackIndex(id), song?.tracks[index].color != color else { return }
        perform("Change Color") { $0.tracks[index].color = color }
    }

    func setInstrument(_ instrument: Instrument, for id: Track.ID) {
        guard let index = song?.trackIndex(id), song?.tracks[index].instrument != instrument else { return }
        perform("Change Instrument") { $0.tracks[index].instrument = instrument }
    }

    func setVolume(_ volume: Double, for id: Track.ID) {
        guard let index = song?.trackIndex(id) else { return }
        perform("Change Volume", coalesce: "volume-\(id)") { $0.tracks[index].volume = volume }
    }

    func moveTrack(_ id: Track.ID, by offset: Int) {
        guard let song, let index = song.trackIndex(id) else { return }
        let target = index + offset
        guard song.tracks.indices.contains(target) else { return }
        perform("Move Track") { $0.tracks.swapAt(index, target) }
    }

    /// Mute and solo are listening aids: they aren't undoable, and on their own they don't put a new song on disk.
    func toggleMute(_ id: Track.ID) {
        guard let index = song?.trackIndex(id) else { return }
        song?.tracks[index].isMuted.toggle()
        mixChanged()
    }

    func toggleSolo(_ id: Track.ID) {
        guard let index = song?.trackIndex(id) else { return }
        song?.tracks[index].isSolo.toggle()
        mixChanged()
    }

    private func mixChanged() {
        revision += 1
        if let song { audio.updateMutes(song) }
        if fileURL != nil { noteChange() }
    }

    // MARK: - Song settings

    func setTempo(_ tempo: Double) {
        let tempo = tempo.clamped(to: Song.tempoRange)
        guard song?.tempo != tempo else { return }
        perform("Change Tempo", coalesce: "tempo") { $0.tempo = tempo }
    }

    func setTimeSignature(_ signature: TimeSignature) {
        guard song?.timeSignature != signature else { return }
        perform("Change Time Signature") { $0.timeSignature = signature }
    }

    func setKey(_ key: MusicalKey) {
        guard song?.key != key else { return }
        perform("Change Key") { $0.key = key }
    }

    // MARK: - Zoom

    func zoomIn() { zoom = min(zoom * 1.5, Self.zoomRange.upperBound) }
    func zoomOut() { zoom = max(zoom / 1.5, Self.zoomRange.lowerBound) }
    func zoomVertically(by factor: Double) { verticalZoom = (verticalZoom * factor).clamped(to: Self.verticalZoomRange) }
    func resetZoom() {
        zoom = 1
        verticalZoom = 1
    }
    var canZoomIn: Bool { zoom < Self.zoomRange.upperBound }
    var canZoomOut: Bool { zoom > Self.zoomRange.lowerBound }

    // MARK: - Transport

    func togglePlay() { isPlaying ? stop() : play() }

    func play() {
        guard let song, !isPlaying else { return }
        if playhead >= song.end { playhead = 0 }
        workspace?.willPlay(self)
        do {
            try audio.play(song, from: playhead, metronome: preferences.metronome)
            isPlaying = true
            endTextEditing()
            startClock()
        } catch {
            alert = AppAlert(title: "Couldn’t play the song", message: error.localizedDescription)
        }
    }

    private func restartPlayback() {
        guard let song, let tick = audio.currentTick else { return }
        try? audio.play(song, from: max(0, tick), metronome: preferences.metronome)
    }

    func stop() {
        if isRecording { finishRecording() }
        guard isPlaying else { return }
        if let tick = audio.currentTick { playhead = max(0, tick) }
        audio.stop()
        isPlaying = false
        isCountingIn = false
        timer?.invalidate()
        timer = nil
        heldPitches = [:]
        activeChords = []
        sourceNotes = [:]
    }

    func goToStart() {
        let wasPlaying = isPlaying && !isRecording
        if wasPlaying { stop() }
        playhead = 0
        if wasPlaying { play() }
    }

    func seek(to tick: Int) {
        let wasPlaying = isPlaying && !isRecording
        if wasPlaying { stop() }
        playhead = max(0, tick)
        if wasPlaying { play() }
    }

    func toggleMetronome() {
        preferences.metronome.toggle()
        audio.setMetronome(preferences.metronome)
    }

    func toggleRecord() {
        if isRecording { stop() } else { record() }
    }

    func record() {
        guard var song = song, !isRecording else { return }
        if isPlaying { stop() }
        if selectedTrackID == nil {
            addTrack()
            guard let current = self.song else { return }
            song = current
        }
        guard let track = selectedTrackID else { return }
        releaseAllNotes()
        workspace?.willPlay(self)
        recordStart = song.snapDown(playhead, to: .bar) == playhead ? playhead : playhead
        let countIn = preferences.countIn ? song.ticksPerBar : 0
        let length = max(song.end, recordStart) + song.ticksPerBar * 200
        do {
            // With a count-in the sequence starts one bar early and clicks through that bar; after it, the clicks
            // follow the metronome switch.
            try audio.play(song, from: recordStart, metronome: preferences.metronome, countIn: countIn, length: length)
            liveTrack = track
            recordedNotes = []
            openRecording = [:]
            isPlaying = true
            isRecording = true
            isCountingIn = countIn > 0
            endTextEditing()
            startClock()
        } catch {
            alert = AppAlert(title: "Couldn’t start recording", message: error.localizedDescription)
        }
    }

    private func finishRecording() {
        guard isRecording else { return }
        let now = max(recordStart, audio.currentTick ?? playhead)
        for (pitch, open) in openRecording {
            recordedNotes.append(Note(pitch: pitch, start: open.start, duration: max(now - open.start, 1), velocity: open.velocity))
        }
        openRecording = [:]
        isRecording = false
        isCountingIn = false
        var notes = recordedNotes
        recordedNotes = []
        guard let track = liveTrack, !notes.isEmpty, let song else { return }
        let minimum = max(1, song.ticksPerQuarter / 32)
        notes = notes.map { var n = $0; n.duration = max(n.duration, minimum); return n }
        let grid = preferences.recordQuantize
        perform("Record") { song in
            song.addNotes(notes, to: track)
            if grid != .off { song.quantize(Set(notes.map(\.id)), in: track, to: grid) }
        }
        selectedTrackID = track
        selectedNotes = Set(notes.map(\.id))
    }

    /// Ends editing in the Tempo or Name field, so the Mac keyboard plays notes instead of typing into the field.
    private func endTextEditing() {
        guard let window, let text = window.firstResponder as? NSTextView, text.isEditable else { return }
        window.makeFirstResponder(nil)
    }

    private func startClock() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard isPlaying, let song, let tick = audio.currentTick else { return }
        audio.setMetronome(preferences.metronome)   // also follows the switch in Settings
        if isRecording {
            isCountingIn = tick < recordStart
            playhead = max(tick, isCountingIn ? recordStart : 0)
        } else {
            playhead = max(0, tick)
            if tick >= songEnd + song.ticksPerQuarter / 2 {
                stop()
                playhead = songEnd
            }
        }
    }

    // MARK: - Live notes

    /// The track live notes play on: the selected one, or the one being recorded.
    private var playingTrack: Track.ID? { isRecording ? liveTrack : selectedTrackID }

    func noteOn(_ pitches: [Int], velocity: Int? = nil, source: NoteSource) {
        guard let track = playingTrack else { return }
        let velocity = velocity ?? self.velocity
        let pitches = pitches.filter { (0...127).contains($0) }
        if let previous = sourceNotes[source] { noteOff(previous, track: track) }
        sourceNotes[source] = pitches
        for pitch in pitches {
            let count = heldPitches[pitch, default: 0]
            heldPitches[pitch] = count + 1
            guard count == 0 else { continue }
            audio.noteOn(pitch, velocity: velocity, track: track)
            if isRecording, let now = audio.currentTick {
                openRecording[pitch] = (max(now, recordStart), velocity)
            }
        }
    }

    func noteOff(source: NoteSource) {
        guard let pitches = sourceNotes.removeValue(forKey: source), let track = playingTrack else { return }
        noteOff(pitches, track: track)
    }

    private func noteOff(_ pitches: [Int], track: Track.ID) {
        for pitch in pitches {
            guard let count = heldPitches[pitch] else { continue }
            if count > 1 { heldPitches[pitch] = count - 1; continue }
            heldPitches[pitch] = nil
            audio.noteOff(pitch, track: track)
            if isRecording, let open = openRecording.removeValue(forKey: pitch) {
                let now = max(audio.currentTick ?? open.start, recordStart)
                recordedNotes.append(Note(pitch: pitch, start: open.start, duration: max(now - open.start, 1), velocity: open.velocity))
            }
        }
    }

    /// Stops every live note (the window lost focus, the track changed).
    func releaseAllNotes() {
        for source in Array(sourceNotes.keys) { noteOff(source: source) }
        heldPitches = [:]
        activeChords = []
        audio.allNotesOff()
    }

    // MARK: Computer keyboard

    /// Handles a key in keyboard mode. Returns true when the key belongs to the instrument.
    func computerKeyDown(_ action: KeyAction, keyCode: UInt16, isRepeat: Bool, shift: Bool) -> Bool {
        guard song != nil else { return false }
        if isRepeat { return true }
        switch action {
        case .note(let offset):
            noteOn([(octave + 1) * 12 + offset], source: .computerKey(keyCode))
        case .chord(let degree):
            guard let song else { return true }
            let chord = song.key.chord(degree: degree, octave: octave - preferences.chordOctaveOffset,
                                       seventh: preferences.seventhChords || shift)
            noteOn(chord.pitches, source: .computerKey(keyCode))
            activeChords.insert(degree)
        case .octaveDown:
            octave = max(KeyboardLayout.octaveRange.lowerBound, octave - 1)
        case .octaveUp:
            octave = min(KeyboardLayout.octaveRange.upperBound, octave + 1)
        case .velocityDown:
            velocity = KeyboardLayout.velocity(after: velocity, up: false)
        case .velocityUp:
            velocity = KeyboardLayout.velocity(after: velocity, up: true)
        }
        return true
    }

    func computerKeyUp(_ action: KeyAction, keyCode: UInt16) {
        if case .chord(let degree) = action { activeChords.remove(degree) }
        noteOff(source: .computerKey(keyCode))
    }

    /// The chords the number keys play now.
    var chords: [Chord] {
        guard let song else { return [] }
        return song.key.chords(octave: octave - preferences.chordOctaveOffset, seventh: preferences.seventhChords)
    }

    func playChord(_ degree: Int, down: Bool) {
        if down {
            guard let chord = chords[safe: degree] else { return }
            noteOn(chord.pitches, source: .screenPiano)
            activeChords.insert(degree)
        } else {
            activeChords.remove(degree)
            noteOff(source: .screenPiano)
        }
    }
}

struct AppAlert: Identifiable {
    let id = UUID()
    var title: String
    var message: String
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}

/// A cancel flag shared with the export thread.
final class ExportJob: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    var isCancelled: Bool { lock.withLock { cancelled } }
    func cancel() { lock.withLock { cancelled = true } }
}
