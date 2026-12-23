import MIDIStudioCore
import SwiftUI

/// The text of the comment being written. Return saves it, Option-Return starts a new line, Escape cancels.
struct CommentEditor: View {
    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var model = model
        if let draft = model.editingComment, let song = model.song {
            VStack(alignment: .leading, spacing: 8) {
                Text(song.placeText(of: draft.comment))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("Write a comment", text: $model.editedCommentText, axis: .vertical)
                    .lineLimit(2...8)
                    .textFieldStyle(.roundedBorder)
                    .focused($isFocused)
                    .onSubmit { model.finishComment(saving: true) }
                HStack(spacing: 6) {
                    if !draft.isNew {
                        Button("Delete", systemImage: "trash") { model.deleteComment(draft.id) }
                            .labelStyle(.iconOnly)
                            .help("Delete Comment")
                        Button(draft.comment.isDone ? "Reopen" : "Mark as Done",
                               systemImage: draft.comment.isDone ? "arrow.uturn.backward.circle" : "checkmark.circle") {
                            model.finishComment(saving: true)
                            model.setDone(!draft.comment.isDone, for: draft.id)
                        }
                        .labelStyle(.iconOnly)
                        .help(draft.comment.isDone ? "Reopen" : "Mark as Done")
                    }
                    Spacer(minLength: 0)
                    Button("Cancel") { model.finishComment(saving: false) }
                        .keyboardShortcut(.cancelAction)
                    Button("Save") { model.finishComment(saving: true) }
                        .buttonStyle(.borderedProminent)
                        .disabled(draft.comment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task(id: draft.id) { isFocused = true }
        }
    }
}
