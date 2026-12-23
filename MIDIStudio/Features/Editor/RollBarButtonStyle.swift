import SwiftUI

/// A small flat button in the bar over the piano roll. It has the accent color while it's on.
struct RollBarButtonStyle: ButtonStyle {
    let isOn: Bool
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label
            .labelStyle(.titleAndIcon)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isOn ? Color.white : .primary)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(isOn ? Color.accentColor : Palette.control, in: shape)
            .highlight(in: shape, isHovered: isHovered, isPressed: configuration.isPressed)
            .contentShape(.rect)
            .trackingHover($isHovered)
    }
}
