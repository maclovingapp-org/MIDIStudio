import MIDIStudioCore
import SwiftUI

/// A comment being written. It joins the song when editing ends and it has text.
struct CommentDraft: Identifiable, Equatable {
    var comment: SongComment
    var isNew: Bool
    /// Written in the sidebar's list instead of at its place in the piano roll.
    var isInSidebar: Bool
    var id: SongComment.ID { comment.id }
}

/// A stretch of time getting a color. It joins the song with the first color chosen.
struct RangeDraft: Identifiable, Equatable {
    var id = UUID()
    var range: Range<Int>
    var color: TrackColor?
    var isForTrack = false
}

/// Asks the piano roll to scroll somewhere, also to the same place twice.
struct RevealRequest: Equatable {
    var id = UUID()
    var area: NoteArea
}

/// Colors and comments: reminders that don't change the music.
extension AppModel {
    func resetAnnotationEditing() {
        selectedCommentID = nil
        editingComment = nil
        isPlacingComment = false
        reveal = nil
        timeSelection = nil
        editingRange = nil
    }

    // MARK: Note colors

    /// The selected notes' own color, or nil when they have none or differ.
    var selectedNoteColor: TrackColor? {
        guard let id = selectedTrackID, let notes = song?.notes(selectedNotes, in: id) else { return nil }
        let colors = Set(notes.map(\.color))
        return colors.count == 1 ? colors.first ?? nil : nil
    }

    /// Colors the selected notes; nil gives them their track's color again.
    func setNoteColor(_ color: TrackColor?) {
        guard let track = selectedTrackID, let notes = song?.notes(selectedNotes, in: track), notes.contains(where: { $0.color != color }) else { return }
        let ids = selectedNotes
        perform(ids.count == 1 ? "Color Note" : "Color Notes", isMusic: false) { $0.setNoteColor(color, for: ids, in: track) }
    }

    // MARK: Colored time

    func beginColoring(_ range: Range<Int>) {
        timeSelection = range
        editingRange = RangeDraft(range: range)
    }

    func edit(_ range: ColoredRange) {
        timeSelection = nil
        editingRange = RangeDraft(id: range.id, range: range.start..<range.end, color: range.color, isForTrack: range.trackID != nil)
    }

    /// Colors the time from the first to the last selected note.
    func colorTimeOfSelection() {
        guard let track = selectedTrackID, let area = NoteArea(around: song?.notes(selectedNotes, in: track) ?? []) else { return }
        reveal = RevealRequest(area: area)
        beginColoring(area.start..<area.end)
    }

    func setRangeColor(_ color: TrackColor) {
        editingRange?.color = color
        placeEditedRange()
    }

    func setRangeIsForTrack(_ isForTrack: Bool) {
        editingRange?.isForTrack = isForTrack
        placeEditedRange()
    }

    private func placeEditedRange() {
        guard let draft = editingRange, let color = draft.color else { return }
        timeSelection = nil
        let range = ColoredRange(id: draft.id, start: draft.range.lowerBound, end: draft.range.upperBound, color: color,
                                 trackID: draft.isForTrack ? selectedTrackID : nil)
        guard song?.coloredRanges.contains(range) == false else { return }
        perform("Color Bars", isMusic: false) { $0.place(range) }
    }

    func removeRange(_ id: ColoredRange.ID) {
        finishColoring()
        guard song?.coloredRanges.contains(where: { $0.id == id }) == true else { return }
        perform("Remove Color", isMusic: false) { $0.coloredRanges.removeAll { $0.id == id } }
    }

    func finishColoring() {
        timeSelection = nil
        editingRange = nil
    }

    // MARK: Comments

    /// On the selected notes, or where the person clicks or drags next.
    func addCommentAtSelection() {
        if selectedNotes.isEmpty { isPlacingComment = hasSong } else { beginComment(onNotes: selectedNotes) }
    }

    func beginComment(onNotes ids: Set<Note.ID>) {
        guard let track = selectedTrackID, let area = NoteArea(around: song?.notes(ids, in: track) ?? []) else { return }
        begin(SongComment(text: "", trackID: track, noteIDs: ids, area: area), isInSidebar: false)
        reveal = RevealRequest(area: area)
    }

    func beginComment(on area: NoteArea) {
        begin(SongComment(text: "", trackID: selectedTrackID, area: area), isInSidebar: false)
    }

    /// A comment on a whole track, or with nil on the whole song. It's written in the sidebar.
    func beginComment(onTrack track: Track.ID?) {
        begin(SongComment(text: "", trackID: track), isInSidebar: true)
        inspectorTab = .comments
        showsInspector = true
    }

    private func begin(_ comment: SongComment, isInSidebar: Bool) {
        finishComment(saving: true)
        isPlacingComment = false
        selectedCommentID = nil
        editingComment = CommentDraft(comment: comment, isNew: true, isInSidebar: isInSidebar)
    }

    func edit(_ comment: SongComment, inSidebar: Bool = false) {
        finishComment(saving: true)
        guard let current = song?.comments.first(where: { $0.id == comment.id }) else { return }
        selectedCommentID = current.id
        editingComment = CommentDraft(comment: current, isNew: false, isInSidebar: inSidebar)
    }

    /// Ends editing. Without text a new comment is dropped and an old one stays as it was.
    func finishComment(saving: Bool) {
        guard let draft = editingComment else { return }
        editingComment = nil
        let text = draft.comment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard saving, !text.isEmpty else { return }
        if draft.isNew {
            var comment = draft.comment
            comment.text = text
            comment.date = .now
            perform("Add Comment", isMusic: false) { $0.comments.append(comment) }
            if song?.comments.contains(where: { $0.id == comment.id }) == true { selectedCommentID = comment.id }
        } else if song?.comments.first(where: { $0.id == draft.id })?.text != text {
            changeComment(draft.id, "Edit Comment") { $0.text = text }
        }
    }

    func setDone(_ isDone: Bool, for id: SongComment.ID) {
        changeComment(id, isDone ? "Mark Comment as Done" : "Reopen Comment") { $0.isDone = isDone }
    }

    func deleteComment(_ id: SongComment.ID) {
        if editingComment?.id == id { editingComment = nil }
        if selectedCommentID == id { selectedCommentID = nil }
        guard song?.comments.contains(where: { $0.id == id }) == true else { return }
        perform("Delete Comment", isMusic: false) { $0.comments.removeAll { $0.id == id } }
    }

    private func changeComment(_ id: SongComment.ID, _ name: String, _ change: (inout SongComment) -> Void) {
        perform(name, isMusic: false) { song in
            guard let index = song.comments.firstIndex(where: { $0.id == id }) else { return }
            change(&song.comments[index])
        }
    }

    /// Selects what a comment is about and scrolls to it.
    func show(_ comment: SongComment) {
        if let track = comment.trackID, song?.trackIndex(track) != nil { selectTrack(track) }
        selectedNotes = comment.noteIDs.intersection(selectedTrack?.notes.map(\.id) ?? [])
        selectedCommentID = comment.id
        if let area = comment.area { reveal = RevealRequest(area: area) }
    }
}
