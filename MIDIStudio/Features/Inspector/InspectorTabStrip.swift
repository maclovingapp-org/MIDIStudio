import SwiftUI

/// The sections as a switch: a flat track with the selected one lighter, 2 pt from its edges.
struct InspectorTabStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            ForEach(InspectorTab.allCases) { tab in
                let selected = model.inspectorTab == tab
                Button { model.inspectorTab = tab } label: {
                    Text(tab.title)
                        .font(.body.weight(selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.white : .secondary)
                        .lineLimit(1)
                        .fixedSize()
                        // The longest name needs more than an equal share.
                        .frame(minWidth: tab == .comments ? 80 : 0, maxWidth: tab == .comments ? 80 : .infinity)
                        .frame(height: 24)
                        .background(selected ? Palette.view : .clear, in: .rect(cornerRadius: 5, style: .continuous))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(Palette.group, in: .rect(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector sections")
    }
}
