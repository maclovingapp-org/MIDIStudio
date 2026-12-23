import MIDIStudioCore
import SwiftUI

/// Hosts the AppKit piano roll. Only this view reads the playhead, so the 60 Hz playback clock redraws nothing else.
struct PianoRollHost: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> PianoRollView {
        let view = PianoRollView(frame: .zero)
        view.model = model
        return view
    }

    func updateNSView(_ view: PianoRollView, context: Context) {
        guard let state = Self.state(of: model) else { return }
        view.apply(state)
    }

    static func state(of model: AppModel) -> RollState? {
        guard let song = model.song else { return nil }
        return RollState(
            song: song,
            revision: model.revision,
            selectedTrackIndex: model.selectedTrackIndex,
            selectedNotes: model.selectedNotes,
            grid: model.preferences.grid,
            zoom: model.zoom,
            playhead: model.playhead,
            isPlaying: model.isPlaying,
            followPlayhead: model.preferences.followPlayhead,
            showsOtherTracks: model.preferences.showOtherTracks,
            recordedNotes: model.recordedNotes,
            heldPitches: Set(model.heldPitches.keys),
            length: model.editorLength,
            rowHeight: (RollMetrics.rowHeight * model.verticalZoom).rounded(),
            selectedCommentID: model.selectedCommentID,
            draft: model.editingComment.flatMap { $0.isInSidebar ? nil : $0 },
            isPlacingComment: model.isPlacingComment,
            isPenOn: model.isPenOn,
            penShape: model.preferences.penShape,
            showsDoneComments: model.showsDoneComments,
            timeSelection: model.timeSelection,
            editingRange: model.editingRange,
            reveal: model.reveal)
    }
}
