import SwiftUI

/// The small M and S buttons of a track.
struct MixButton: View {
    let title: String
    let label: String
    let onColor: Color
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .frame(width: 25, height: 21)
                .foregroundStyle(isOn ? Color.black.opacity(0.85) : Color.primary.opacity(0.8))
                .background(isOn ? onColor : Palette.control, in: .rect(cornerRadius: 5, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}
