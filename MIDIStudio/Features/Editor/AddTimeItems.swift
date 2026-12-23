import MIDIStudioCore
import SwiftUI

/// The choices for adding time, for the plus button and the Notes menu.
struct AddTimeItems: View {
    let model: AppModel

    var body: some View {
        Section("Before “\(model.selectedTrackName)”") { items(.before) }
            .disabled(!model.canAddTimeBefore)
        Section("After the Song") { items(.after) }
    }

    @ViewBuilder private func items(_ edge: TimeEdge) -> some View {
        ForEach(AppModel.timePresets, id: \.self) { seconds in
            Button("Add \(seconds) Seconds \(edge == .before ? "Before" : "After")") { model.addTime(seconds: Double(seconds), edge) }
        }
        Button("Add Custom Time \(edge == .before ? "Before" : "After")…") { model.timePrompt = TimePrompt(edge: edge) }
    }
}
