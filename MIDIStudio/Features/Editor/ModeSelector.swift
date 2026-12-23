import SwiftUI

/// Regular and Keyboard as a switch: a flat track with the selected mode lighter, 2 pt from its edges. When compact, only
/// the selected mode shows its name.
struct ModeSelector: View {
    var compact = false
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            ForEach(InputMode.allCases) { mode in
                let selected = model.preferences.inputMode == mode
                Button {
                    model.releaseAllNotes()
                    model.preferences.inputMode = mode
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbol)
                        if selected || !compact { Text(mode.title) }
                    }
                    .font(.body.weight(selected ? .semibold : .medium))
                    .padding(.horizontal, 12)
                    .frame(height: Metrics.barControlHeight - 4)
                    .foregroundStyle(selected ? Color.white : .secondary)
                    .background(selected ? Palette.view : .clear, in: .rect(cornerRadius: Metrics.barRadius - 2, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(mode.help)
                .accessibilityLabel(mode.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 2)
        .frame(height: Metrics.barControlHeight)
        .fixedSize()
        .background(Palette.group, in: .rect(cornerRadius: Metrics.barRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Input mode")
    }
}
