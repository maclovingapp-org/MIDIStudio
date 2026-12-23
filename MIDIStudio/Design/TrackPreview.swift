import MIDIStudioCore
import SwiftUI

/// A track's notes in miniature. `length` is the whole song, so previews of different tracks line up.
struct TrackPreview: View {
    let notes: [Note]
    let length: Int
    let color: Color

    var body: some View {
        Canvas { context, size in
            guard length > 0, let low = notes.map(\.pitch).min(), let high = notes.map(\.pitch).max() else { return }
            // At least an octave high, so a part on one note doesn't fill the preview.
            let span = max(high - low, 12)
            let bottom = Double(low) - Double(span - (high - low)) / 2
            let thickness = max(1.5, min(3, size.height / Double(span + 1)))
            var path = Path()
            for note in notes {
                let x = Double(note.start) / Double(length) * size.width
                let width = max(1.5, Double(note.duration) / Double(length) * size.width - 0.5)
                let y = (1 - (Double(note.pitch) - bottom) / Double(span)) * (size.height - thickness)
                path.addRect(CGRect(x: x, y: y, width: width, height: thickness))
            }
            context.fill(path, with: .color(color))
        }
        .accessibilityHidden(true)
    }
}

/// A track's part as a flat block in its color, with its notes in light. The selected one is deeper, with a bright header.
struct TrackRegion: View {
    let notes: [Note]
    let length: Int
    let color: NSColor
    var isSelected = false
    var isAudible = true

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let base = Color(nsColor: color).mix(with: .black, by: isSelected ? 0.42 : 0.22)
        TrackPreview(notes: notes, length: length, color: Color(nsColor: Palette.light(color)))
            .padding(.horizontal, 3)
            .padding(.top, isSelected ? 8 : 5)
            .padding(.bottom, 4)
            .background {
                shape.fill(base)
                    .overlay(alignment: .top) {
                        if isSelected { Rectangle().fill(Color(nsColor: Palette.light(color))).frame(height: 5) }
                    }
                    .clipShape(shape)
            }
            .saturation(isAudible ? 1 : 0)
            .opacity(isAudible ? 1 : 0.45)
    }
}
