import MIDIStudioCore
import SwiftUI

/// Says why the list is empty: no comments yet, all done, or none that match.
struct EmptyComments: View {
    let song: Song
    let search: String

    var body: some View {
        let done = song.comments.count { $0.isDone }
        if !search.isEmpty {
            ContentUnavailableView.search(text: search)
        } else if song.comments.isEmpty {
            ContentUnavailableView("No Comments", systemImage: "text.bubble",
                                   description: Text("Leave notes to yourself on notes, an area, a track or the whole song."))
        } else if done == song.comments.count {
            ContentUnavailableView("All Done", systemImage: "checkmark.circle", description: Text("To see done comments, choose Show Done in the filter menu."))
        } else {
            ContentUnavailableView("Nothing Here", systemImage: "text.bubble", description: Text("No comments match this filter."))
        }
    }
}
