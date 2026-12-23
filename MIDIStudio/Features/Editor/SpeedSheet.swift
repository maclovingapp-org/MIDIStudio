import MIDIStudioCore
import SwiftUI

/// Asks for the percentage and shows how long the notes will be.
struct SpeedSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let direction: SpeedChange.Direction
    @State private var text = "15"
    @FocusState private var isFocused: Bool

    /// The change typed, or nil when it isn't a number in range.
    static func change(_ direction: SpeedChange.Direction, from text: String) -> SpeedChange? {
        let text = text.replacing("%", with: "").trimmingCharacters(in: .whitespaces)
        guard let percent = try? Double(text, format: .number), SpeedChange.range(direction).contains(percent) else { return nil }
        return SpeedChange(direction, percent: percent)
    }

    private var change: SpeedChange? { Self.change(direction, from: text) }

    var body: some View {
        let range = SpeedChange.range(direction)
        VStack(alignment: .leading, spacing: 12) {
            Text(direction.title).font(.headline)
            HStack(spacing: 6) {
                TextField("Percent", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 64)
                    .focused($isFocused)
                    .onSubmit(commit)
                Text(direction == .slower ? "% longer" : "% shorter")
                Spacer(minLength: 8)
                if let change, let preview = model.speedPreview(change) {
                    Text(preview).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Text(change == nil ? "Enter a number from \(range.lowerBound.formatted()) to \(range.upperBound.formatted())."
                : direction == .slower ? "Later notes in this track move to make room." : "Later notes stay where they are.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(direction.title, action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(change == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .task { isFocused = true }
    }

    private func commit() {
        guard let change else { return }
        model.changeSpeed(change)
        dismiss()
    }
}
