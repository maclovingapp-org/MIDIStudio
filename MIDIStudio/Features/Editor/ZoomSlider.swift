import SwiftUI

/// A slider on a logarithmic scale, so every step changes the zoom by the same factor. Clicking the symbol resets it.
struct ZoomSlider: View {
    @Binding var zoom: Double
    let range: ClosedRange<Double>
    let symbol: String
    let label: String
    var width: CGFloat = 84

    var body: some View {
        HStack(spacing: 4) {
            Button("Reset \(label)", systemImage: symbol) { zoom = 1 }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 22)
                .contentShape(.rect)
                .help("Reset \(label)")
            Fader(value: $zoom.binaryLogarithm, range: log2(range.lowerBound)...log2(range.upperBound), label: label,
                  valueText: zoom.formatted(.percent.precision(.fractionLength(0))))
                .frame(width: width)
                .help(label)
        }
    }
}

private extension Double {
    var binaryLogarithm: Double {
        get { log2(self) }
        set { self = exp2(newValue) }
    }
}
