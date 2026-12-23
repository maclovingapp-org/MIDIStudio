import SwiftUI

/// A flat button on a panel. The main one of a screen has the accent color.
struct PanelButtonStyle: ButtonStyle {
    var isProminent = false
    var height: CGFloat = 24
    var radius: CGFloat = 6
    var padding: CGFloat = 10
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .font(.body.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, padding)
            .frame(height: height)
            .background(isProminent ? Color.accentColor : Palette.control, in: shape)
            .highlight(in: shape, isHovered: isHovered && isEnabled, isPressed: configuration.isPressed)
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(shape)
            .trackingHover($isHovered)
    }
}

extension View {
    /// A little lighter under the pointer, darker while pressed.
    func highlight(in shape: some Shape, isHovered: Bool, isPressed: Bool) -> some View {
        overlay {
            shape.fill(isPressed ? Color.black.opacity(0.25) : .white.opacity(isHovered ? 0.06 : 0)).allowsHitTesting(false)
        }
    }
}
