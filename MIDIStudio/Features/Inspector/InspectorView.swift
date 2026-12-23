import SwiftUI

/// The right sidebar: Song, Track, History and Comments, a panel of the window whose tabs stay put while
/// the section below scrolls.
struct InspectorView: View {
    @Environment(AppModel.self) private var model

    static let width: CGFloat = 284
    static let inset: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            InspectorTabStrip()
                .padding(10)
            switch model.inspectorTab {
            case .song: InspectorScroll { SongInspector() }
            case .track: InspectorScroll { TrackInspector() }
            case .history: HistoryInspector()
            case .comments: CommentsInspector()
            }
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.panel)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }
}

private struct InspectorScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .padding(.horizontal, InspectorView.inset)
                .padding(.top, 6)
                .padding(.bottom, InspectorView.inset)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}
