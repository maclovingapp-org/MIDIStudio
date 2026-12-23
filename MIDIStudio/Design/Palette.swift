import AppKit
import MIDIStudioCore
import SwiftUI

/// Every color of the app. MIDI Studio is always dark and flat, like Logic Pro for iPad, so there is one value for each
/// role. Text uses the system's label colors; selection uses the accent color from System Settings.
enum Palette {
    // Surfaces: black gaps between the areas, nearly black content, and gray panels and bars
    static let seam = Color.black
    static let content = gray(0.065)
    static let panel = gray(0.115)
    /// A group of settings on a panel.
    static let section = gray(0.160)
    static let selectedTrack = gray(0.170)
    /// The play position and text fields.
    static let well = gray(0.045)
    static let hairline = Color(white: 1, opacity: 0.08)

    // Controls are see-through, so they stand out from every surface they're on.
    static let control = Color(white: 1, opacity: 0.11)
    /// The track behind a switch between views, or behind a group of buttons.
    static let group = Color(white: 1, opacity: 0.07)
    static let hover = Color(white: 1, opacity: 0.08)
    static let selection = Color(white: 1, opacity: 0.15)

    // What a lit control means. Switches between views are lit in gray, so color always says that something is on.
    static let view = Color(white: 1, opacity: 0.24)
    static let record = Color(red: 0.93, green: 0.20, blue: 0.21)
    static let play = Color(red: 0.06, green: 0.58, blue: 0.20)
    static let metronome = Color(red: 0.60, green: 0.25, blue: 0.76)
    static let mute = Color(red: 0.04, green: 0.66, blue: 0.84)
    static let solo = Color(red: 0.93, green: 0.73, blue: 0.10)

    // The display
    static let displayText = Color(red: 0.86, green: 0.93, blue: 0.98)
    static let displayLabel = Color(red: 0.56, green: 0.64, blue: 0.70)
    static let displayUnlit = Color(white: 0.24)

    // MARK: Piano roll

    static let gridRow = NSColor(white: 0.105, alpha: 1)
    /// Rows of the black keys.
    static let gridBlackRow = NSColor(white: 0.070, alpha: 1)
    /// Grid lines sit far behind the notes: steps are the faintest, then beats, then bars.
    static let gridBar = NSColor(white: 1, alpha: 0.20)
    static let gridBeat = NSColor(white: 1, alpha: 0.09)
    static let gridStep = NSColor(white: 1, alpha: 0.035)
    static let gridOctave = NSColor(white: 1, alpha: 0.10)
    static let ruler = NSColor(panel)
    static let rulerText = NSColor(white: 0.86, alpha: 1)
    static let lane = NSColor(content)
    static let edge = NSColor.black

    /// The playhead: a muted red, calmer than the record button.
    static let playhead = shade(0xE0655E)
    /// The faint edge beside the playhead's line.
    static let playheadShade = NSColor(white: 0, alpha: 0.35)

    // MARK: Piano keys

    static let pianoWhite = NSColor(white: 0.79, alpha: 1)
    static let pianoBlack = NSColor(white: 0.23, alpha: 1)
    static let pianoBlackEdge = NSColor(white: 0.09, alpha: 1)
    static let pianoWhiteLabel = NSColor(white: 0.22, alpha: 1)
    static let pianoBlackLabel = NSColor(white: 0.92, alpha: 1)

    // MARK: Track colors

    /// Bright enough for dark labels and to stand out from the grid (`trackColorsAreLegible` checks both).
    private static let trackColors: [TrackColor: NSColor] = [
        .blue: shade(0x4C98FF), .orange: shade(0xFF9230), .green: shade(0x32C24C), .pink: shade(0xF264B2), .purple: shade(0xA07CFA),
        .yellow: shade(0xE3BD1F), .teal: shade(0x1EBFC6), .red: shade(0xF2625A), .brown: shade(0xBE8B60), .gray: shade(0x9BA6B0)
    ]

    /// Text on a note.
    static let noteLabel = NSColor(white: 0, alpha: 0.88)

    static func color(_ color: TrackColor) -> NSColor { trackColors[color] ?? .controlAccentColor }

    /// The color of a track; one that has none yet gets the color of its place in the list.
    static func color(of track: Track, at index: Int) -> NSColor {
        color(track.color ?? TrackColor.allCases[max(0, index) % TrackColor.allCases.count])
    }

    /// A track's color as light: the line in a note, the notes in a region.
    static func light(_ color: NSColor) -> NSColor { color.blended(withFraction: 0.72, of: .white) ?? color }

    /// A filled circle for menus.
    static func swatch(_ color: TrackColor) -> NSImage {
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            Self.color(color).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    /// A gray with a touch of blue.
    private static func gray(_ value: Double) -> Color { Color(red: value, green: value, blue: value + 0.006) }

    private static func shade(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
