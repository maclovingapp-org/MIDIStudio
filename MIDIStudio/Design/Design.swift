import AppKit
import MIDIStudioCore
import SwiftUI

/// Layout metrics: one owner for every inset and size. Values are points.
enum Metrics {
    // Window: one top bar that also holds the traffic lights, and panels that meet at thin dark seams
    static let sidebarWidth: CGFloat = 228
    /// Where the title starts, right of the traffic lights.
    static let trafficLightsWidth: CGFloat = 90
    /// The height of a title bar with a toolbar, so the traffic lights are in the middle.
    static let topBarHeight: CGFloat = 52
    static let barPadding: CGFloat = 12
    static let seam: CGFloat = 2
    static let windowMinSize = CGSize(width: 1040, height: 620)

    // Controls in the top bar
    static let barControlHeight: CGFloat = 32
    static let barSpacing: CGFloat = 10
    static let barRadius: CGFloat = 8
    static let displayHeight: CGFloat = 40

    // Compact sidebar rows (tracks, Settings categories)
    static let rowHeight: CGFloat = 28
    static let rowLabelSize: CGFloat = 13
    static let rowSymbolSize: CGFloat = 14
    static let rowIconColumn: CGFloat = 18
    static let rowIconGap: CGFloat = 8
    static let rowRadius: CGFloat = 8
    static let sidebarInset: CGFloat = 12
    /// Row highlights start 6 pt inside the sidebar inset, so the icons sit on the 12 pt guide.
    static let rowPadding: CGFloat = 6
}

/// Tracks the pointer over a view and clears on disappearance, so no hover state goes stale.
private struct HoverTracking: ViewModifier {
    @Binding var isHovered: Bool
    func body(content: Content) -> some View {
        content
            .onHover { isHovered = $0 }
            .onDisappear { isHovered = false }
    }
}

extension View {
    func trackingHover(_ isHovered: Binding<Bool>) -> some View { modifier(HoverTracking(isHovered: isHovered)) }
}

/// A flat search field.
struct BarSearchField: View {
    @Binding var text: String
    var prompt: String
    var height: CGFloat = Metrics.barControlHeight
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void = {}

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .focused(focus)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: height)
        .background(Palette.control, in: .rect(cornerRadius: 7, style: .continuous))
    }
}

/// A compact sidebar row: 14 pt symbol in an 18 pt column, 13 pt label, 28 pt tall, 8 pt corners. An optional
/// second line (status) makes it taller without changing the first line's metrics.
struct CompactRow<Detail: View>: View {
    let symbol: String
    var symbolStyle: AnyShapeStyle = AnyShapeStyle(.secondary)
    let title: String
    var isSelected = false
    @ViewBuilder var detail: Detail

    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.rowIconGap) {
            Image(systemName: symbol)
                .font(.system(size: Metrics.rowSymbolSize))
                .foregroundStyle(symbolStyle)
                .frame(width: Metrics.rowIconColumn, alignment: .center)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: Metrics.rowLabelSize, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .truncationMode(.middle)
                detail
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Metrics.rowPadding)
        .padding(.vertical, 6)
        .frame(minHeight: Metrics.rowHeight)
        .background {
            RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous)
                .fill(isSelected ? Palette.selection : (isHovered ? Palette.hover.opacity(0.6) : .clear))
        }
        .contentShape(RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous))
        .trackingHover($isHovered)
    }
}

extension CompactRow where Detail == EmptyView {
    init(symbol: String, title: String, isSelected: Bool = false) {
        self.init(symbol: symbol, title: title, isSelected: isSelected) { EmptyView() }
    }
}

/// A sidebar section heading: 11 pt semibold, secondary.
struct SidebarHeading: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.rowPadding)
            .accessibilityAddTraits(.isHeader)
    }
}
