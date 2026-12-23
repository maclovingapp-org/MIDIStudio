import AppKit

extension NSCursor {
    /// A pencil whose tip is the point that's clicked, outlined in white so it shows on any background.
    @MainActor static let pencil: NSCursor = {
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        func symbol(_ color: NSColor) -> NSImage? {
            NSImage(systemSymbolName: "pencil", accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration.applying(.init(paletteColors: [color])))
        }
        guard let black = symbol(.black), let white = symbol(.white) else { return .crosshair }
        let margin: CGFloat = 2
        let size = NSSize(width: black.size.width + margin * 2, height: black.size.height + margin * 2)
        let image = NSImage(size: size, flipped: false) { _ in
            let origin = NSPoint(x: margin, y: margin)
            for (dx, dy) in [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)] as [(CGFloat, CGFloat)] {
                white.draw(at: NSPoint(x: origin.x + dx, y: origin.y + dy), from: .zero, operation: .sourceOver, fraction: 1)
            }
            black.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: margin + 1, y: size.height - margin - 2))
    }()
}
