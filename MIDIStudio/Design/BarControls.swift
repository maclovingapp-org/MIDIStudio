import SwiftUI

/// Related buttons on one flat gray track.
struct BarGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 1) { content }
            .padding(.horizontal, 2)
            .frame(height: Metrics.barControlHeight)
            .fixedSize()
            .background(Palette.group, in: .rect(cornerRadius: Metrics.barRadius, style: .continuous))
    }
}

/// A button inside a `BarGroup`. While it's on it's filled with its color.
struct BarButtonStyle: ButtonStyle {
    var isOn = false
    var onColor: Color = .accentColor
    var offColor: Color = .primary
    var width: CGFloat = 34
    var symbolSize: CGFloat = 14
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.barRadius - 2, style: .continuous)
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: symbolSize, weight: .medium))
            .foregroundStyle(isOn ? Color.white : offColor)
            .frame(width: width, height: Metrics.barControlHeight - 4)
            .opacity(isEnabled ? 1 : 0.35)
            .background(isOn ? onColor : .clear, in: shape)
            .highlight(in: shape, isHovered: isHovered && isEnabled, isPressed: configuration.isPressed)
            .contentShape(shape)
            .trackingHover($isHovered)
    }
}

/// An icon-only bar button with its own tooltip and accessibility label.
struct BarIconButton: View {
    let symbol: String
    let label: String
    var isOn = false
    var onColor: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(label, systemImage: symbol, action: action)
            .buttonStyle(BarButtonStyle(isOn: isOn, onColor: onColor))
            .help(label)
    }
}
