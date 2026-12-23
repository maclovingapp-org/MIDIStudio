import MIDIStudioCore
import SwiftUI
import UniformTypeIdentifiers

/// The window: the top bar, then the tracks beside the editor or the start screen. The
/// panels run edge to edge and meet at thin dark seams.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var isTargeted = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Group {
                if model.hasSong { EditorTopBar() } else { Color.clear }
            }
            .frame(maxWidth: .infinity)
            .frame(height: Metrics.topBarHeight)
            .background(Palette.panel)
            .padding(.bottom, Metrics.seam)
            .background(Palette.seam)
            // The panels' backgrounds reach up into the title bar's safe area, so the top bar lies over them.
            .zIndex(1)
            HStack(spacing: Metrics.seam) {
                TrackSidebar()
                    .frame(width: Metrics.sidebarWidth)
                Group {
                    if model.hasSong { EditorView() } else { StartView(isTargeted: isTargeted) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if isTargeted && model.hasSong {
                        Rectangle().strokeBorder(Color.accentColor, lineWidth: 3)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    if let progress = model.exportProgress { ExportProgressView(progress: progress) }
                }
            }
        }
        .background(Palette.seam)
        .background { TitleBarHeight() }
        .ignoresSafeArea()
        .containerBackground(Palette.seam, for: .window)
        .frame(minWidth: Metrics.windowMinSize.width, minHeight: Metrics.windowMinSize.height)
        .dropDestination(for: URL.self) { urls, _ in
            model.receive(urls)
        } isTargeted: { isTargeted = $0 }
        .sheet(item: $model.restoringVersion) { version in
            if let song = model.song { RestoreSheet(version: version, current: song) }
        }
        .sheet(item: $model.namingVersion) { VersionNameSheet(naming: $0) }
        .sheet(item: $model.speedPrompt) { SpeedSheet(direction: $0.direction) }
        .sheet(item: $model.timePrompt) { TimeSheet(edge: $0.edge) }
        .alert(model.midiDrop?.title ?? "", isPresented: Binding(get: { model.midiDrop != nil }, set: { if !$0 { model.midiDrop = nil } }),
               presenting: model.midiDrop) { drop in
            Button("Add to This Project") { model.addToSong(drop) }
            Button(drop.newTitle) { model.openAsNewProjects(drop) }
            Button("Cancel", role: .cancel) {}
        } message: { drop in
            Text(drop.message(tempo: model.song?.tempo ?? 120))
        }
        .alert(item: $model.alert) { alert in
            Alert(title: Text(alert.title), message: Text(alert.message))
        }
    }
}

private struct ExportProgressView: View {
    @Environment(AppModel.self) private var model
    let progress: Double

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(alignment: .leading, spacing: 12) {
                Text("Exporting audio…").font(.headline)
                ProgressView(value: progress)
                    .frame(width: 260)
                HStack {
                    Text(progress.formatted(.percent.precision(.fractionLength(0))))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Cancel") { model.cancelExport() }
                        .buttonStyle(PanelButtonStyle())
                        .keyboardShortcut(.cancelAction)
                }
            }
            .padding(20)
            .background(Palette.section, in: .rect(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
            .accessibilityElement(children: .contain)
        }
    }
}
