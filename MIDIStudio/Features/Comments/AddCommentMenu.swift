import SwiftUI

/// Starts a comment on the selected notes, a box, the track or the whole song.
struct AddCommentMenu: View {
    let model: AppModel

    var body: some View {
        Menu {
            Button("On Selected Notes") { model.beginComment(onNotes: model.selectedNotes) }
                .disabled(model.selectedNotes.isEmpty)
            Button("On an Area") { model.isPlacingComment = true }
            Button("On This Track") { if let id = model.selectedTrackID { model.beginComment(onTrack: id) } }
                .disabled(model.selectedTrackID == nil)
            Button("On the Whole Song") { model.beginComment(onTrack: nil) }
        } label: {
            Label("Add Comment", systemImage: "plus.bubble").frame(maxWidth: .infinity)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(PanelButtonStyle(height: 28))
        .buttonSizing(.flexible)
    }
}
