import MIDIStudioCore
import SwiftUI

/// What's beside the tracks when a song is open: the piano roll, the on-screen keyboard and the inspector.
struct EditorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Metrics.seam) {
            VStack(spacing: Metrics.seam) {
                VStack(spacing: 1) {
                    RollBar()
                    PianoRollHost(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .overlay(alignment: .topLeading) {
                            AddTimeButton().frame(width: RollMetrics.keysWidth - 1, height: RollMetrics.rulerHeight - 1)
                        }
                }
                KeyboardPanel()
            }
            if model.showsInspector {
                InspectorView()
                    .transition(.move(edge: .trailing))
            }
        }
    }
}
