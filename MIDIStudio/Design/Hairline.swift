import SwiftUI

/// The thin line between rows and at the edge of a pinned footer.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Palette.hairline).frame(height: 1).allowsHitTesting(false)
    }
}
