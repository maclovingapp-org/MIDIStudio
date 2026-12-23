import MIDIStudioCore
import SwiftUI

/// Asks for the seconds to add and shows how many bars that is.
struct TimeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let edge: TimeEdge
    @State private var text = "30"
    @FocusState private var isFocused: Bool

    /// The seconds typed, or nil when it isn't a number from 1 to 3,600.
    static func seconds(from text: String) -> Double? {
        guard let seconds = try? Double(text.trimmingCharacters(in: .whitespaces), format: .number), (1...3600).contains(seconds) else { return nil }
        return seconds
    }

    private var seconds: Double? { Self.seconds(from: text) }
    private var title: String { edge == .before ? "Add Time Before" : "Add Time After" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            HStack(spacing: 6) {
                TextField("Seconds", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 64)
                    .focused($isFocused)
                    .onSubmit(commit)
                Text("seconds")
                Spacer(minLength: 8)
                if let seconds, let song = model.song {
                    let bars = song.bars(closestTo: seconds)
                    Text("\(bars) \(bars == 1 ? "bar" : "bars") · \(song.timeText(at: bars * song.ticksPerBar))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Text(seconds == nil ? "Enter a number from 1 to \(3600.formatted())."
                : edge == .before ? "Moves “\(model.selectedTrackName)” later by full bars. Other tracks stay where they are."
                : "The song ends with silence, in full bars.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(seconds == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .task { isFocused = true }
    }

    private func commit() {
        guard let seconds else { return }
        model.addTime(seconds: seconds, edge)
        dismiss()
    }
}
