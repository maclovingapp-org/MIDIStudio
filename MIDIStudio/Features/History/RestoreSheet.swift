import MIDIStudioCore
import SwiftUI

/// Restores a whole version, or chosen tracks, bars and song settings from it.
struct RestoreSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var choices: RestoreChoices
    private let version: SongVersion

    init(version: SongVersion, current: Song, scope: RestoreChoices.Scope = .everything) {
        self.version = version
        let choices = RestoreChoices(version: version, current: current)
        choices.scope = scope
        _choices = State(initialValue: choices)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(20)
            if choices.scope == .parts {
                Divider()
                ScrollView {
                    RestorePartsView(choices: choices)
                        .padding(20)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: 400)
                .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text("The song as it is now is kept in History.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Restore", action: restore)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!choices.canRestore)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 480)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Restore “\(version.title)”")
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                Text("\(version.date.formatted(date: .abbreviated, time: .shortened)) · \(version.summary)")
                    .foregroundStyle(.secondary)
            }
            Picker("What to restore", selection: $choices.scope) {
                Text("The whole song").tag(RestoreChoices.Scope.everything)
                Text("Only some parts").tag(RestoreChoices.Scope.parts)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
    }

    private func restore() {
        switch choices.scope {
        case .everything: model.restoreAll(from: version)
        case .parts: model.restore(choices.request, from: version)
        }
        dismiss()
    }
}
