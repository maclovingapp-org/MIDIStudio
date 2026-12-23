import SwiftUI

/// A number in the display with its name below. Places that aren't used yet show an unlit zero.
struct DisplayValue: View {
    let text: String
    let digits: Int
    let label: String
    var size: CGFloat = 20

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(String(repeating: "0", count: max(0, digits - text.count))).foregroundStyle(Palette.displayUnlit)
                Text(text)
            }
            .font(.system(size: size, weight: .regular).monospacedDigit())
            .frame(height: 23)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Palette.displayLabel)
        }
    }
}
