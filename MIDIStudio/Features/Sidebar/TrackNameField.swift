import MIDIStudioCore
import SwiftUI

/// Renames a track in place. Return and clicking elsewhere keep the new name; Escape keeps the old one.
struct TrackNameField: View {
    @Environment(AppModel.self) private var model
    let track: Track
    @State private var name: String
    @State private var isCancelled = false
    @FocusState private var isFocused: Bool

    init(track: Track) {
        self.track = track
        _name = State(initialValue: track.name)
    }

    var body: some View {
        TextField("Track name", text: $name)
            .textFieldStyle(.roundedBorder)
            .focused($isFocused)
            .onSubmit(finish)
            .onExitCommand {
                isCancelled = true
                finish()
            }
            .onChange(of: isFocused) { if !isFocused { finish() } }
            .task { isFocused = true }
            .onDisappear { if !isCancelled { model.renameTrack(track.id, to: name) } }
    }

    private func finish() {
        if model.renamingTrackID == track.id { model.renamingTrackID = nil }
    }
}
