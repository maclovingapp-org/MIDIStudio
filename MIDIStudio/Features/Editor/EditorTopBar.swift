import MIDIStudioCore
import SwiftUI

/// The top bar, in one row with the traffic lights: the song's name, transport and display in the middle, then the input
/// mode, the inspector and Export. In a narrow window the last three get shorter so the name keeps its place.
struct EditorTopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TopBarLayout {
            SongTitle()
            HStack(spacing: Metrics.barSpacing) {
                TransportControls()
                PositionDisplay()
            }
            ViewThatFits(in: .horizontal) {
                trailing(compactMode: false, compactExport: false)
                trailing(compactMode: true, compactExport: false)
                trailing(compactMode: true, compactExport: true)
            }
        }
        .padding(.leading, Metrics.trafficLightsWidth)
        .padding(.trailing, Metrics.barPadding)
    }

    private func trailing(compactMode: Bool, compactExport: Bool) -> some View {
        HStack(spacing: Metrics.barSpacing) {
            ModeSelector(compact: compactMode)
            BarGroup {
                BarIconButton(symbol: "sidebar.right", label: model.showsInspector ? "Hide Inspector (⌥⌘I)" : "Show Inspector (⌥⌘I)",
                              isOn: model.showsInspector, onColor: Palette.view) {
                    withAnimation(.snappy(duration: 0.2)) { model.showsInspector.toggle() }
                }
            }
            if compactExport { exportMenu.labelStyle(.iconOnly) } else { exportMenu.labelStyle(.titleAndIcon) }
        }
        .fixedSize()
    }

    private var exportMenu: some View {
        Menu("Export", systemImage: "square.and.arrow.up") {
            ExportCommands(model: model, showsShortcuts: false)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(PanelButtonStyle(isProminent: true, height: Metrics.barControlHeight, radius: Metrics.barRadius, padding: 13))
        .fixedSize()
        .disabled(model.exportProgress != nil)
        .help("Export MIDI, audio or separate track files")
    }
}
