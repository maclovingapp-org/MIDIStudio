import SwiftUI

/// Asks for a version's name.
struct VersionNameSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let naming: VersionNaming
    @State private var name: String

    init(naming: VersionNaming) {
        self.naming = naming
        if case .existing(let version) = naming { _name = State(initialValue: version.name ?? "") } else { _name = State(initialValue: "") }
    }

    private var isEmpty: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var isNew: Bool { if case .current = naming { true } else { false } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isNew ? "Name This Version" : "Rename Version")
                .font(.headline)
            TextField("Version name", text: $name, prompt: Text("Before chorus"))
                .textFieldStyle(.roundedBorder)
                .onSubmit(commit)
            Text("Versions with a name are kept until you delete them. They’re saved with the song.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Rename", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isNew && isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private func commit() {
        guard !isNew || !isEmpty else { return }
        switch naming {
        case .current: model.nameCurrentVersion(name)
        case .existing(let version): model.renameVersion(version.id, to: name)
        }
        dismiss()
    }
}
