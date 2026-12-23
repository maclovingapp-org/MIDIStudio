import SwiftUI

/// A flat button that's filled with its color while it's on.
struct PanelToggleStyle: ToggleStyle {
    let onColor: Color

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Button { configuration.isOn.toggle() } label: {
            configuration.label
                .font(.body.weight(.medium))
                .foregroundStyle(configuration.isOn ? Color.black.opacity(0.85) : .primary)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(configuration.isOn ? onColor : Palette.control, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
