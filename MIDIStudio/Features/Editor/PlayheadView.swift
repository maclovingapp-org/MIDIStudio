import AppKit

/// The playhead: a small glass-like marker in the ruler and one thin line down to the velocity lane.
///
/// It lies over the whole piano roll and only moves during playback; nothing is redrawn. Clicks go through it.
final class PlayheadView: NSView {
    static let width: CGFloat = 24
    private static let handle = NSSize(width: 13, height: 18)

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { needsDisplay = true }
        super.setFrameSize(newSize)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let middle = bounds.midX
        let tip = RollMetrics.rulerHeight
        drawLine(x: middle, from: tip - 3)
        drawHandle(middle: middle, tip: tip)
    }

    /// A solid core with a faint shade on both sides, so it stays visible over notes of any color.
    private func drawLine(x: CGFloat, from top: CGFloat) {
        let height = bounds.height - top
        Palette.playheadShade.setFill()
        NSRect(x: x - 1.75, y: top, width: 3.5, height: height).fill(using: .sourceOver)
        Palette.playhead.setFill()
        NSRect(x: x - 0.75, y: top, width: 1.5, height: height).fill()
    }

    private func drawHandle(middle: CGFloat, tip: CGFloat) {
        let body = NSRect(x: middle - Self.handle.width / 2, y: tip - Self.handle.height, width: Self.handle.width, height: Self.handle.height)
        let shape = Self.outline(in: body)

        Palette.playhead.setFill()
        shape.fill()
    }

    private static func outline(in rect: NSRect) -> NSBezierPath {
        let radius: CGFloat = 4
        let shoulder = rect.maxY - rect.height * 0.4
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.midX, y: rect.minY))
        path.appendArc(from: NSPoint(x: rect.maxX, y: rect.minY), to: NSPoint(x: rect.maxX, y: shoulder), radius: radius)
        path.appendArc(from: NSPoint(x: rect.maxX, y: shoulder), to: NSPoint(x: rect.midX, y: rect.maxY), radius: 2.5)
        path.appendArc(from: NSPoint(x: rect.midX, y: rect.maxY), to: NSPoint(x: rect.minX, y: shoulder), radius: 1)
        path.appendArc(from: NSPoint(x: rect.minX, y: shoulder), to: NSPoint(x: rect.minX, y: rect.minY), radius: 2.5)
        path.appendArc(from: NSPoint(x: rect.minX, y: rect.minY), to: NSPoint(x: rect.midX, y: rect.minY), radius: radius)
        path.close()
        return path
    }
}
