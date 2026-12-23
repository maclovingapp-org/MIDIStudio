import SwiftUI

/// The plus in the corner left of bar 1.
struct AddTimeButton: View {
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        Menu("Add Time", systemImage: "plus") { AddTimeItems(model: model) }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isHovered ? Palette.hover : .clear, in: .rect(cornerRadius: 5))
            .contentShape(.rect)
            .trackingHover($isHovered)
            .padding(2)
            .help("Add Time Before or After")
    }
}
