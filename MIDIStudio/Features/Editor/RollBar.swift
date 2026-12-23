import SwiftUI

/// The slim bar over the piano roll: the pen, the comment tool, and the vertical and horizontal zoom sliders.
struct RollBar: View {
    static let height: CGFloat = 34
    @Environment(AppModel.self) private var model

    var body: some View {
        ViewThatFits(in: .horizontal) {
            bar(isCompact: false)
            bar(isCompact: true)
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(height: Self.height)
        .background(Palette.panel)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func bar(isCompact: Bool) -> some View {
        @Bindable var model = model
        return HStack(spacing: isCompact ? 8 : 14) {
            PenControls(isCompact: isCompact)
            Button(model.isPlacingComment ? "Click a note or drag a box" : "Comment", systemImage: "plus.bubble") { model.isPlacingComment.toggle() }
                .buttonStyle(RollBarButtonStyle(isOn: model.isPlacingComment))
                .help(model.isPlacingComment ? "Cancel (Esc)" : "Comment on a Note or an Area")
            Spacer(minLength: 8)
            ZoomSlider(zoom: $model.verticalZoom, range: AppModel.verticalZoomRange, symbol: "arrow.up.and.down", label: "Vertical Zoom", width: isCompact ? 68 : 84)
            ZoomSlider(zoom: $model.zoom, range: AppModel.zoomRange, symbol: "arrow.left.and.right", label: "Horizontal Zoom", width: isCompact ? 68 : 84)
        }
    }
}
