import AppKit
import SwiftUI

/// A slider with a round knob in a flat track. It's a real `NSSlider`, so the keyboard and VoiceOver work like in any
/// other slider; its drawing and dragging are its own.
struct Fader: NSViewRepresentable {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let label: String
    /// What VoiceOver says for the value.
    var valueText: String?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSSlider {
        let slider = FaderSlider()
        slider.isContinuous = true
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.changed(_:))
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        slider.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.change = { value = $0 }
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        if slider.doubleValue != value { slider.doubleValue = value }
        slider.isEnabled = context.environment.isEnabled
        slider.setAccessibilityLabel(label)
        slider.setAccessibilityValueDescription(valueText)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSlider, context: Context) -> CGSize? {
        CGSize(width: proposal.replacingUnspecifiedDimensions(by: CGSize(width: 100, height: 0)).width, height: FaderCell.knob.height + 4)
    }

    @MainActor
    final class Coordinator: NSObject {
        var change: (Double) -> Void = { _ in }
        @objc func changed(_ slider: NSSlider) { change(slider.doubleValue) }
    }
}

/// The slider of a `Fader`: the knob follows the pointer, and a click on the track brings the knob there.
final class FaderSlider: NSSlider {
    /// From the middle of the knob to the pointer, so a knob that's grabbed at its edge doesn't jump.
    private var grip: CGFloat = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        cell = FaderCell()
        gestureRecognizers = []
    }

    required init?(coder: NSCoder) { fatalError() }

    private var faderCell: FaderCell? { cell as? FaderCell }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled, let faderCell else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let cap = faderCell.knobRect(flipped: isFlipped)
        grip = cap.minX...cap.maxX ~= x ? x - cap.midX : 0
        faderCell.isHeld = true
        move(to: x)
    }

    override func mouseDragged(with event: NSEvent) {
        guard faderCell?.isHeld == true else { return }
        move(to: convert(event.locationInWindow, from: nil).x)
    }

    override func mouseUp(with event: NSEvent) {
        faderCell?.isHeld = false
        needsDisplay = true
    }

    private func move(to x: CGFloat) {
        let travel = bounds.width - FaderCell.knob.width - 2
        guard travel > 0 else { return }
        let share = min(max((x - grip - bounds.minX - 1 - FaderCell.knob.width / 2) / travel, 0), 1)
        let value = minValue + Double(share) * (maxValue - minValue)
        needsDisplay = true
        guard value != doubleValue else { return }
        doubleValue = value
        sendAction(action, to: target)
    }
}

/// Draws the track and the knob of a `Fader`.
final class FaderCell: NSSliderCell {
    static let knob = NSSize(width: 16, height: 16)
    private static let track: CGFloat = 18
    var isHeld = false

    override func barRect(flipped: Bool) -> NSRect {
        guard let bounds = controlView?.bounds else { return super.barRect(flipped: flipped) }
        return NSRect(x: bounds.minX + 1, y: bounds.midY - Self.track / 2, width: bounds.width - 2, height: Self.track)
    }

    override func knobRect(flipped: Bool) -> NSRect {
        guard let bounds = controlView?.bounds else { return super.knobRect(flipped: flipped) }
        let share = maxValue > minValue ? CGFloat((doubleValue - minValue) / (maxValue - minValue)) : 0
        return NSRect(x: bounds.minX + 1 + share * (bounds.width - Self.knob.width - 2), y: bounds.midY - Self.knob.height / 2,
                      width: Self.knob.width, height: Self.knob.height)
    }

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        let track = barRect(flipped: controlView.isFlipped), knob = knobRect(flipped: controlView.isFlipped)
        NSColor(white: 1, alpha: isEnabled ? 0.10 : 0.05).setFill()
        NSBezierPath(roundedRect: track, xRadius: track.height / 2, yRadius: track.height / 2).fill()
        // The part up to the knob, a little lighter.
        let filled = NSRect(x: track.minX, y: track.minY, width: knob.maxX + 1 - track.minX, height: track.height)
        NSColor(white: 1, alpha: isEnabled ? 0.10 : 0.04).setFill()
        NSBezierPath(roundedRect: filled, xRadius: track.height / 2, yRadius: track.height / 2).fill()
        NSColor(white: !isEnabled ? 0.35 : isHeld ? 0.82 : 0.62, alpha: 1).setFill()
        NSBezierPath(ovalIn: knob).fill()
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView) { drawInterior(withFrame: cellFrame, in: controlView) }
}
