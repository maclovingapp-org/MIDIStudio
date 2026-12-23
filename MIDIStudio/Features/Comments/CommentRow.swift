import MIDIStudioCore
import SwiftUI

/// A comment: the circle marks it as done, a click goes to its place, a double-click edits it.
struct CommentRow: View {
    @Environment(AppModel.self) private var model
    let comment: SongComment
    let song: Song
    @State private var isHovered = false

    private var isSelected: Bool { model.selectedCommentID == comment.id }

    var body: some View {
        if let draft = model.editingComment, draft.isInSidebar, draft.id == comment.id {
            CommentEditor()
                .padding(10)
                .background(Palette.hover.opacity(0.6), in: .rect(cornerRadius: Metrics.rowRadius, style: .continuous))
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button(comment.isDone ? "Reopen" : "Mark as Done", systemImage: comment.isDone ? "checkmark.circle.fill" : "circle") {
                    model.setDone(!comment.isDone, for: comment.id)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(comment.isDone ? Color.accentColor : Color.secondary)
                .help(comment.isDone ? "Reopen" : "Mark as Done")
                Button { model.show(comment) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(comment.text)
                            .lineLimit(isSelected ? nil : 3)
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(comment.isDone ? .secondary : .primary)
                        Text(song.placeText(of: comment))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityHint("Goes to its place in the song")
                .accessibilityAction(named: "Edit") { model.edit(comment, inSidebar: true) }
                .accessibilityAction(named: "Delete") { model.deleteComment(comment.id) }
                .simultaneousGesture(TapGesture(count: 2).onEnded { model.edit(comment, inSidebar: true) })
                Button("Edit", systemImage: "pencil") { model.edit(comment, inSidebar: true) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .opacity(isHovered || isSelected ? 1 : 0)
                    .help("Edit Comment")
                    .accessibilityHidden(true)      // An action on the comment itself, so it works without hovering
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(isSelected ? Palette.selection : isHovered ? Palette.hover : .clear, in: .rect(cornerRadius: Metrics.rowRadius, style: .continuous))
            .trackingHover($isHovered)
            .contextMenu {
                Button("Edit…") { model.edit(comment, inSidebar: true) }
                Button(comment.isDone ? "Reopen" : "Mark as Done") { model.setDone(!comment.isDone, for: comment.id) }
                Divider()
                Button("Delete", role: .destructive) { model.deleteComment(comment.id) }
            }
            .accessibilityElement(children: .contain)
        }
    }
}
