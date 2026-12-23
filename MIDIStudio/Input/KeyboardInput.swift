import AppKit
import MIDIStudioCore

/// Watches the Mac keyboard while a song's window is in front.
///
/// - Space plays and stops, Return goes back to the start (unless a text field is being edited).
/// - In keyboard mode, and in either mode while recording, the Musical Typing keys play notes and chords and are kept
///   from the rest of the app. Keys with Command, Control or Option, and every other key, go on as usual, so menus,
///   Delete and the arrows keep working.
@MainActor
final class KeyboardInput {
    /// The song in the front window.
    private let front: () -> AppModel?
    private var monitor: Any?
    private var observers: [NSObjectProtocol] = []
    /// Keys pressed in keyboard mode, so their key-up is handled even if the mode changes while they are held.
    private var heldKeys: [UInt16: KeyAction] = [:]
    /// The song those keys play in.
    private weak var heldModel: AppModel?

    init(front: @escaping () -> AppModel?) {
        self.front = front
    }

    convenience init(model: AppModel) {
        self.init { [weak model] in model }
    }

    func start() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event) ? nil : event
        }
        // A key held while the window loses focus never sends its key-up: release everything.
        let center = NotificationCenter.default
        for name in [NSWindow.didResignKeyNotification, NSApplication.didResignActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.releaseAll() }
            })
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    private func releaseAll() {
        for (code, action) in heldKeys { heldModel?.computerKeyUp(action, keyCode: code) }
        heldKeys = [:]
        if let heldModel, heldModel !== front() { heldModel.releaseAllNotes() }
        front()?.releaseAllNotes()
    }

    /// Returns true when the event was used.
    private func handle(_ event: NSEvent) -> Bool {
        if event.type == .keyUp { return handleKeyUp(event.keyCode) }
        guard isEditorKeyWindow(event.window), !isEditingText(event.window) else { return false }
        return handleKeyDown(event.keyCode, isRepeat: event.isARepeat, modifiers: event.modifierFlags)
    }

    /// A key-up. Returns true when it ended a note or chord.
    func handleKeyUp(_ keyCode: UInt16) -> Bool {
        guard let action = heldKeys.removeValue(forKey: keyCode) else { return false }
        heldModel?.computerKeyUp(action, keyCode: keyCode)
        return true
    }

    /// A key-down in the editor window, with no text being edited. Returns true when the key was used.
    func handleKeyDown(_ keyCode: UInt16, isRepeat: Bool, modifiers flags: NSEvent.ModifierFlags) -> Bool {
        guard let model = front(), model.hasSong else { return false }
        guard flags.intersection([.command, .control, .option]).isEmpty else { return false }

        switch keyCode {
        case 49:   // Space
            if !isRepeat { model.togglePlay() }
            return true
        case 36 where !isRepeat:   // Return
            model.goToStart()
            return true
        case 53 where model.isPlacingComment:   // Escape
            model.isPlacingComment = false
            return true
        case 15:   // R, which plays no note
            if !isRepeat { model.toggleRecord() }
            return true
        default:
            break
        }

        // While recording, the Mac keyboard plays in either mode: in regular mode these keys do nothing else.
        guard model.preferences.inputMode == .computerKeyboard || model.isRecording,
              let action = KeyboardLayout.action(forKeyCode: keyCode) else { return false }
        if heldKeys[keyCode] != nil, isRepeat { return true }
        let used = model.computerKeyDown(action, keyCode: keyCode, isRepeat: isRepeat, shift: flags.contains(.shift))
        if used, !isRepeat {
            switch action {
            case .note, .chord:
                heldKeys[keyCode] = action
                heldModel = model
            default: break
            }
        }
        return used
    }

    /// A song's window, not Settings, the About window or a panel.
    private func isEditorKeyWindow(_ window: NSWindow?) -> Bool {
        guard let window, window.isKeyWindow else { return false }
        return window.identifier == SongWindow.identifier
    }

    private func isEditingText(_ window: NSWindow?) -> Bool {
        guard let responder = window?.firstResponder else { return false }
        if let textView = responder as? NSTextView { return textView.isEditable }
        return responder is NSTextField
    }
}
