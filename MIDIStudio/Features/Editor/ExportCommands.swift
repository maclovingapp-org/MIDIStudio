import MIDIStudioCore
import SwiftUI

/// The export choices, shared by the File menu and the top bar's Export button.
struct ExportCommands: View {
    let model: AppModel
    /// The top bar leaves the shortcuts to the File menu, so no shortcut is registered twice.
    var showsShortcuts = true

    var body: some View {
        Button("MIDI File…") { model.exportMIDI() }
            .keyboardShortcut(showsShortcuts ? KeyboardShortcut("e", modifiers: [.command, .shift]) : nil)
        Divider()
        ForEach(AudioFormat.allCases) { format in
            Button("\(format.name)…") { model.exportAudio(format) }
                .keyboardShortcut(showsShortcuts ? shortcut(for: format) : nil)
        }
        Divider()
        Menu("Separate Track Files") {
            ForEach(AudioFormat.allCases) { format in
                Button("\(format.name)…") { model.exportTracks(format) }
            }
        }
    }

    private func shortcut(for format: AudioFormat) -> KeyboardShortcut? {
        switch format {
        case .wav: KeyboardShortcut("e", modifiers: .command)
        case .m4a: KeyboardShortcut("e", modifiers: [.command, .option])
        default: nil
        }
    }
}
