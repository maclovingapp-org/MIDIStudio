import SwiftUI

/// The three parts of the top bar: the title at the leading edge, the transport in the middle of the window and the
/// other controls at the trailing edge. In a narrow window the middle moves left, the trailing part gets less room so it
/// can pick a shorter form, and the title is cut short last.
struct TopBarLayout: Layout {
    /// The title keeps this much, or all it needs when it's shorter.
    static let minTitleWidth: CGFloat = 110
    var spacing = Metrics.barSpacing

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let needed = sizes.map(\.width).reduce(0, +) + spacing * 2
        return CGSize(width: proposal.width ?? needed, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let reserved = min(subviews[0].sizeThatFits(.unspecified).width, Self.minTitleWidth)
        let center = subviews[1].sizeThatFits(.unspecified)
        let room = bounds.width - reserved - center.width - spacing * 2
        let trailing = subviews[2].sizeThatFits(ProposedViewSize(width: room, height: bounds.height))
        let earliest = bounds.minX + reserved + spacing
        let latest = bounds.maxX - trailing.width - spacing - center.width
        // The middle of the window, not of this bar, which starts after the traffic lights.
        let middle = (bounds.maxX + Metrics.barPadding + bounds.minX - Metrics.trafficLightsWidth) / 2
        let x = min(max(middle - center.width / 2, earliest), latest)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: max(0, x - spacing - bounds.minX), height: bounds.height))
        subviews[1].place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(trailing))
    }
}
