import AppKit
import SwiftUI

/// One song's window. AppKit makes it, so the app decides which window a song or a dropped file opens in, and can still
/// cancel closing it.
@MainActor
final class SongWindow: NSObject, NSWindowDelegate {
    static let identifier = NSUserInterfaceItemIdentifier("main")
    static let defaultSize = NSSize(width: 1320, height: 840)

    let model: AppModel
    let window: NSWindow
    private weak var workspace: Workspace?

    init(model: AppModel, frame: NSRect?, workspace: Workspace) {
        self.model = model
        self.workspace = workspace
        window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        super.init()
        window.identifier = Self.identifier
        window.isReleasedWhenClosed = false
        window.isRestorable = false          // the workspace brings songs back itself
        window.tabbingMode = .disallowed     // tabs would cover the top bar
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = NSColor(Palette.seam)
        window.contentMinSize = Metrics.windowMinSize
        window.delegate = self
        model.window = window

        let window = window
        let host = NSHostingView(rootView: SongWindowContent { window.title = $0 }
            .environment(model)
            .environment(workspace.midi))
        host.sizingOptions = []
        window.contentView = host

        if let frame, let screen = NSScreen.screens.first(where: { $0.visibleFrame.intersects(frame) }) {
            window.setFrame(window.constrainFrameRect(frame, to: screen), display: false)
        } else {
            window.setContentSize(Self.defaultSize)
            window.center()
        }
    }

    /// Full screen isn't a size to come back to.
    var frameToSave: String? { window.styleMask.contains(.fullScreen) ? nil : NSStringFromRect(window.frame) }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.stop()
        guard model.keepChanges() else { return false }
        model.cancelExport()
        return true
    }

    func windowWillClose(_ notification: Notification) { workspace?.closed(self) }
    func windowDidBecomeMain(_ notification: Notification) { workspace?.becameMain(self) }
}

/// The window's content, which also names the window for the Window menu, the Dock and VoiceOver.
private struct SongWindowContent: View {
    @Environment(AppModel.self) private var model
    let setTitle: (String) -> Void

    var body: some View {
        RootView()
            .onChange(of: model.hasSong ? model.title : AppConfiguration.appName, initial: true) { _, title in setTitle(title) }
    }
}
