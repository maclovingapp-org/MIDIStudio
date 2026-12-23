import AppKit
@testable import MIDI_Studio
import SwiftUI
import Testing

/// The faders draw themselves, so these check that they still work like the system's slider.
@MainActor
struct FaderTests {
    private final class Box { var value = 0.5 }

    private func makeFader(_ box: Box) throws -> (NSWindow, NSSlider) {
        let fader = Fader(value: Binding { box.value } set: { box.value = $0 }, range: 0...1, label: "Volume", valueText: "50%")
        let host = NSHostingView(rootView: fader.frame(width: 120))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 120, height: 30), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        func find(_ view: NSView) -> NSSlider? { view as? NSSlider ?? view.subviews.lazy.compactMap(find).first }
        return (window, try #require(find(host)))
    }

    private func event(_ type: NSEvent.EventType, x: CGFloat, _ slider: NSSlider) throws -> NSEvent {
        let point = slider.convert(NSPoint(x: x, y: slider.bounds.midY), to: nil)
        return try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: slider.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }

    @Test func dragging() throws {
        let box = Box()
        let (window, slider) = try makeFader(box)
        defer { window.close() }
        #expect(slider.bounds.width == 120)
        // Grabbing the knob off its middle doesn't move it.
        slider.mouseDown(with: try event(.leftMouseDown, x: 66, slider))
        #expect(box.value == 0.5)
        slider.mouseDragged(with: try event(.leftMouseDragged, x: 91, slider))
        #expect(abs(box.value - (0.5 + 25.0 / (120 - FaderCell.knob.width - 2))) < 0.001)
        slider.mouseDragged(with: try event(.leftMouseDragged, x: 400, slider))
        #expect(box.value == 1)
        slider.mouseDragged(with: try event(.leftMouseDragged, x: -50, slider))
        #expect(box.value == 0)
        slider.mouseUp(with: try event(.leftMouseUp, x: -50, slider))
        slider.mouseDragged(with: try event(.leftMouseDragged, x: 60, slider))
        #expect(box.value == 0)
        // A click on the slot brings the knob there.
        slider.mouseDown(with: try event(.leftMouseDown, x: 60, slider))
        slider.mouseUp(with: try event(.leftMouseUp, x: 60, slider))
        #expect(abs(box.value - 0.5) < 0.001)
    }

    @Test func knobStaysInside() throws {
        let (window, slider) = try makeFader(Box())
        defer { window.close() }
        let cell = try #require(slider.cell as? FaderCell)
        slider.doubleValue = 0
        #expect(cell.knobRect(flipped: slider.isFlipped).minX >= 0)
        slider.doubleValue = 1
        #expect(cell.knobRect(flipped: slider.isFlipped).maxX <= slider.bounds.maxX)
    }

    @Test func accessibility() throws {
        let box = Box()
        let (window, slider) = try makeFader(box)
        defer { window.close() }
        #expect(slider.accessibilityLabel() == "Volume")
        #expect(slider.acceptsFirstResponder)
        _ = slider.cell?.accessibilityPerformIncrement()
        #expect(box.value > 0.5)
    }
}
