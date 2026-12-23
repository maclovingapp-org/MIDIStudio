import AppKit
@testable import MIDI_Studio
import MIDIStudioCore
import SwiftUI
import Testing

/// The top bar shares its place with the window's title bar. These check that clicks still reach its controls and that the
/// traffic lights line up with it.
@MainActor
struct TopBarTests {
    private func makeWindow(_ model: AppModel, width: CGFloat) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 700),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: RootView().environment(model).environment(MIDIInput(model: model)))
        window.setContentSize(NSSize(width: width, height: 700))
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        return window
    }

    @Test func trafficLightsAreCentered() throws {
        let window = makeWindow(makeModel(), width: 1320)
        defer { window.close() }
        for type in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            let button = try #require(window.standardWindowButton(type))
            let frame = button.convert(button.bounds, to: nil)
            let fromTop = window.frame.height - frame.midY
            #expect(abs(fromTop - Metrics.topBarHeight / 2) <= 1, "button is \(fromTop) pt from the top")
            #expect(frame.maxX + 6 <= Metrics.trafficLightsWidth, "button ends at \(frame.maxX)")
        }
    }

    /// What's under the pointer in the top bar is the app's content, not the title bar over it.
    @Test(arguments: [1040.0, 1320.0]) func clicksReachTheControls(width: CGFloat) throws {
        let window = makeWindow(makeModel(), width: width)
        defer { window.close() }
        let content = try #require(window.contentView)
        let frameView = try #require(content.superview)
        for x in stride(from: 220, to: width - 14, by: 20) {
            let hit = frameView.hitTest(NSPoint(x: x, y: window.frame.height - Metrics.topBarHeight / 2))
            #expect(hit?.isDescendant(of: content) == true, "\(x): \(String(describing: hit.map { type(of: $0) }))")
        }
    }

    /// The app's own windows have the same title bar.
    @Test func appWindow() throws {
        let workspace = makeWorkspace()
        workspace.newSong()
        let window = try #require(workspace.windows.first?.window)
        defer { window.close() }
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        #expect(window.toolbar != nil)
        let close = try #require(window.standardWindowButton(.closeButton))
        #expect(abs(window.frame.height - close.convert(close.bounds, to: nil).midY - Metrics.topBarHeight / 2) <= 1)
    }
}
