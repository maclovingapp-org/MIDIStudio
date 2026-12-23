import AppKit
import SwiftUI

/// Makes the window's title bar as tall as the top bar, so the traffic lights sit in the middle of it. An empty toolbar is
/// the system's way to do that. In full screen it would cover the top bar, so it's away there.
struct TitleBarHeight: NSViewRepresentable {
    func makeNSView(context: Context) -> TitleBarHeightView { TitleBarHeightView() }
    func updateNSView(_ view: TitleBarHeightView, context: Context) {}
}

final class TitleBarHeightView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self)
        guard let window else { return }
        center.addObserver(self, selector: #selector(hideToolbar), name: NSWindow.willEnterFullScreenNotification, object: window)
        center.addObserver(self, selector: #selector(showToolbar), name: NSWindow.didExitFullScreenNotification, object: window)
        if !window.styleMask.contains(.fullScreen) { showToolbar() }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    @objc private func showToolbar() {
        guard let window, window.toolbar == nil else { return }
        let toolbar = NSToolbar(identifier: "TitleBarHeight")
        toolbar.allowsUserCustomization = false
        toolbar.allowsDisplayModeCustomization = false
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
        window.toolbar = toolbar
    }

    @objc private func hideToolbar() { window?.toolbar = nil }
}
