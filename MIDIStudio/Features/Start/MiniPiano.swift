import SwiftUI

/// Two octaves of keys, as a picture. A chord lights up while a file is held over the window.
struct MiniPiano: View {
    let isLit: Bool
    private static let chord: Set<Int> = [2, 4, 6]

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width / 14, height = geometry.size.height
            ZStack(alignment: .topLeading) {
                ForEach(0..<14, id: \.self) { index in
                    WhiteKey(isPressed: isLit && Self.chord.contains(index))
                        .frame(width: width - 1, height: height)
                        .offset(x: CGFloat(index) * width)
                }
                // No black key after E and B.
                ForEach([0, 1, 3, 4, 5, 7, 8, 10, 11, 12], id: \.self) { index in
                    BlackKey()
                        .frame(width: width * 0.6, height: height * 0.6)
                        .offset(x: CGFloat(index + 1) * width - width * 0.3)
                }
            }
        }
    }
}
