import SwiftUI

/// A flat white key. Pressed, it takes the accent color.
struct WhiteKey: View {
    var isPressed = false

    var body: some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4, style: .continuous)
            .fill(isPressed ? Color.accentColor : Color(nsColor: Palette.pianoWhite))
    }
}

/// A black key: a dark body with a lighter top that ends above its front. Pressed, the top reaches further down.
struct BlackKey: View {
    var isPressed = false

    var body: some View {
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3, style: .continuous)
        shape.fill(Color(nsColor: Palette.pianoBlackEdge))
            .overlay {
                shape.fill(isPressed ? Color.accentColor : Color(nsColor: Palette.pianoBlack))
                    .padding(.horizontal, 2)
                    .padding(.bottom, isPressed ? 2 : 6)
            }
    }
}
