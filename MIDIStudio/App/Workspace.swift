import AppKit
import MIDIStudioCore
import Observation

/// Every open song and its window. Each window has its own `AppModel`; settings, recent songs and copied notes are shared.
@MainActor
@Observable
final class Workspace {
    let preferences: Preferences
    let recents: RecentSongs
    /// The song in the front window, which the menus and live input work on. With no window open, an empty one that has no
    /// window yet.
    private(set) var current: AppModel
    @ObservationIgnored private(set) var windows: [SongWindow] = []
    @ObservationIgnored private let library: SongLibrary
    @ObservationIgnored private let clipboard = NoteClipboard()
    @ObservationIgnored private(set) lazy var midi = MIDIInput { [weak self] in self?.liveModel }
    @ObservationIgnored private(set) lazy var keyboard = KeyboardInput { [weak self] in self?.current }
    @ObservationIgnored private var isQuitting = false
    /// While songs come back, the list of them stays whole in case the app is stopped halfway.
    @ObservationIgnored private var isRestoring = false
    /// Tests make windows without putting them on the screen.
    @ObservationIgnored private let showsWindows: Bool

    init(preferences: Preferences = Preferences(), library: SongLibrary = .standard(),
         showsWindows: Bool = !AppConfiguration.isRunningTests) {
        self.preferences = preferences
        self.library = library
        self.showsWindows = showsWindows
        recents = RecentSongs(defaults: preferences.defaults, library: library)
        current = AppModel(preferences: preferences, library: library, recents: recents, clipboard: clipboard)
        current.workspace = self
    }

    private func makeModel() -> AppModel {
        let model = AppModel(preferences: preferences, library: library, recents: recents, clipboard: clipboard)
        model.workspace = self
        return model
    }

    var models: [AppModel] { windows.map(\.model) }

    /// The song a MIDI keyboard plays: the one being recorded, or else the one in front.
    var liveModel: AppModel { models.first(where: \.isRecording) ?? current }

    func model(in window: NSWindow?) -> AppModel? { windows.first { $0.window === window }?.model }

    // MARK: - Opening

    /// Where the next song goes: a window that's still on the start screen, or a new one.
    private func emptyModel(preferring model: AppModel?) -> AppModel {
        if let model, !model.hasSong { return model }
        if !current.hasSong { return current }
        return models.first { !$0.hasSong } ?? makeModel()
    }

    func newSong(from model: AppModel? = nil) {
        let target = emptyModel(preferring: model)
        target.newSong()
        show(target)
    }

    /// Opens every file in its own window. A song that's open already comes to the front.
    func open(_ urls: [URL], from model: AppModel? = nil) {
        for url in urls where AppModel.canOpen(url) {
            if let open = self.model(for: url) {
                show(open)
                continue
            }
            let target = emptyModel(preferring: model)
            target.openFile(url)
            if !target.hasSong, window(of: target) == nil, let visible = model ?? windows.last?.model {
                // Don't open an empty window just to say that the file can't be read.
                visible.alert = target.alert
                target.alert = nil
            } else {
                show(target)
            }
        }
    }

    func openRecent(_ recent: RecentSong, from model: AppModel? = nil) {
        if let url = recents.url(for: recent) {
            open([url], from: model)
        } else {
            (model ?? current).openRecent(recent)   // says that the file is gone
        }
    }

    func chooseFiles(from model: AppModel? = nil) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.midiStudioSong, .midi]
        panel.allowsMultipleSelection = true
        panel.message = "Choose MIDI Studio songs or MIDI files."
        guard panel.runModal() == .OK else { return }
        open(panel.urls, from: model)
    }

    /// The song whose file is `url`, if it's open.
    func model(for url: URL) -> AppModel? {
        models.first { $0.fileURL?.standardizedFileURL.path == url.standardizedFileURL.path }
    }

    // MARK: - Windows

    func window(of model: AppModel) -> SongWindow? { windows.first { $0.model === model } }

    /// Brings the song's window to the front, and makes one if it has none.
    func show(_ model: AppModel, frame: NSRect? = nil) {
        if let existing = window(of: model) {
            if showsWindows { existing.window.makeKeyAndOrderFront(nil) }
        } else {
            let window = SongWindow(model: model, frame: frame ?? newFrame(), workspace: self)
            windows.append(window)
            if showsWindows { window.window.makeKeyAndOrderFront(nil) }
        }
        current = model
        saveSession()
    }

    func becameMain(_ window: SongWindow) { current = window.model }

    func closed(_ window: SongWindow) {
        guard !isQuitting else { return }
        windows.removeAll { $0 === window }
        if current === window.model { current = frontToBack.first?.model ?? makeModel() }
        window.model.audio.shutDown()
        saveSession()
    }

    private var frontToBack: [SongWindow] {
        let order = NSApp.orderedWindows
        return windows.sorted { (order.firstIndex(of: $0.window) ?? .max) < (order.firstIndex(of: $1.window) ?? .max) }
    }

    /// A little below and to the right of the front window, as big as it is, or smaller when that doesn't fit.
    private func newFrame() -> NSRect? {
        guard let front = frontToBack.first?.window, let screen = front.screen ?? NSScreen.main else { return nil }
        return Self.newFrame(beside: windows.map(\.window.frame), front: front.frame, on: screen.visibleFrame)
    }

    static func newFrame(beside others: [NSRect], front: NSRect, on screen: NSRect) -> NSRect {
        let step: CGFloat = 26
        let next = front.offsetBy(dx: step, dy: -step)
        if screen.contains(next) { return next }
        let size = NSSize(width: min(front.width, SongWindow.defaultSize.width, screen.width - step),
                          height: min(front.height, SongWindow.defaultSize.height, screen.height - step))
        var frame = NSRect(x: screen.minX + step, y: screen.maxY - step - size.height, width: size.width, height: size.height)
        while others.contains(where: { $0.minX == frame.minX && $0.maxY == frame.maxY }),
              screen.contains(frame.offsetBy(dx: step, dy: -step)) {
            frame = frame.offsetBy(dx: step, dy: -step)
        }
        return frame
    }

    // MARK: - Playback

    /// Only one song plays at a time.
    func willPlay(_ model: AppModel) {
        for other in models where other !== model {
            other.stop()
            other.audio.rest()
        }
    }

    // MARK: - Quitting and coming back

    /// Saves every song. Returns false when the person cancels.
    func prepareToQuit() -> Bool {
        for model in models {
            model.stop()
            guard model.keepChanges() else { return false }
        }
        saveSession()
        isQuitting = true
        return true
    }

    private static let sessionKey = "openWindows"
    private static let frameKey = "lastWindowFrame"

    /// Remembers the open songs, so they come back on the next launch.
    func saveSession() {
        guard !isQuitting, !isRestoring else { return }
        let open = frontToBack
        // The front window last, so it's in front again.
        let saved = open.reversed().compactMap { $0.model.hasSong ? SavedWindow($0, library: library) : nil }
        preferences.defaults.set(try? JSONEncoder().encode(saved), forKey: Self.sessionKey)
        if let frame = open.first?.frameToSave { preferences.defaults.set(frame, forKey: Self.frameKey) }
    }

    /// Opens the songs that were open when the app quit, or the start screen.
    func restoreSession() {
        let saved = preferences.defaults.data(forKey: Self.sessionKey)
            .flatMap { try? JSONDecoder().decode([SavedWindow].self, from: $0) } ?? []
        var missing: [String] = []
        isRestoring = true
        for entry in saved {
            let target = emptyModel(preferring: nil)
            if entry.path.isEmpty {
                target.newSong()
            } else if let url = entry.url(library: library) {
                target.openFile(url)
            } else {
                missing.append(entry.name)
                continue
            }
            show(target, frame: entry.frame.map(NSRectFromString))
        }
        if windows.isEmpty { show(current, frame: lastFrame) }
        isRestoring = false
        saveSession()
        if !missing.isEmpty, current.alert == nil {
            current.alert = AppAlert(title: "Couldn’t find \(missing.map { "“\($0)”" }.formatted(.list(type: .and)))",
                                     message: "It was open when you last used MIDI Studio, but it was moved or deleted.")
        }
    }

    private var lastFrame: NSRect? {
        if let saved = preferences.defaults.string(forKey: Self.frameKey) { return NSRectFromString(saved) }
        // Up to 1.6.2 the system kept it: "x y width height" and then the screen's.
        let old = preferences.defaults.string(forKey: "NSWindow Frame main")?.split(separator: " ").prefix(4).compactMap { Double($0) } ?? []
        return old.count == 4 ? NSRect(x: old[0], y: old[1], width: old[2], height: old[3]) : nil
    }
}

/// A window to bring back on the next launch.
struct SavedWindow: Codable {
    /// Empty for a new song nobody has changed yet.
    var path = ""
    /// Opens the file again in the sandbox. Empty for songs in the app's own folder.
    var bookmark = Data()
    var frame: String?

    var name: String { URL(filePath: path).deletingPathExtension().lastPathComponent }

    @MainActor
    init?(_ window: SongWindow, library: SongLibrary) {
        frame = window.frameToSave
        // A MIDI file nobody has changed yet has no song file: it's read again.
        guard let url = window.model.fileURL ?? window.model.importedURL else { return }
        path = url.standardizedFileURL.path(percentEncoded: false)
        guard !library.contains(url) else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? url.bookmarkData(options: .withSecurityScope) else { return nil }
        bookmark = data
    }

    func url(library: SongLibrary) -> URL? {
        if library.contains(URL(filePath: path)) {
            return FileManager.default.fileExists(atPath: path) ? URL(filePath: path) : nil
        }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &isStale),
              !url.pathComponents.contains(".Trash"), !url.pathComponents.contains(".Trashes") else { return nil }
        return url
    }
}

/// Copied notes, shared by all windows.
@MainActor
@Observable
final class NoteClipboard {
    private(set) var notes: [Note] = []
    private var ticksPerQuarter = 480

    func copy(_ notes: [Note], ticksPerQuarter: Int) {
        self.notes = notes
        self.ticksPerQuarter = ticksPerQuarter
    }

    /// The notes, just as long in a song that counts time in other steps.
    func notes(ticksPerQuarter new: Int) -> [Note] {
        guard new != ticksPerQuarter else { return notes }
        return notes.map {
            var note = $0
            note.start = note.start * new / ticksPerQuarter
            note.duration = max(1, note.duration * new / ticksPerQuarter)
            return note
        }
    }
}
