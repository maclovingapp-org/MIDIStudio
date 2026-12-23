import SwiftUI

/// Go to start, play, record, the metronome and follow playhead. Play and record are wider than the rest. What's on lights up
/// in its own color.
struct TransportControls: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        BarGroup {
            BarIconButton(symbol: "backward.end.fill", label: "Go to Start (Return)") { model.goToStart() }
            Button(model.isPlaying ? "Stop" : "Play", systemImage: model.isPlaying ? "pause.fill" : "play.fill") { model.togglePlay() }
                .buttonStyle(BarButtonStyle(isOn: model.isPlaying && !model.isRecording, onColor: Palette.play, width: 44, symbolSize: 17))
                .help(model.isPlaying ? "Stop (Space)" : "Play (Space)")
            Button(model.isRecording ? "Stop Recording" : "Record", systemImage: model.isRecording ? "stop.fill" : "record.circle.fill") {
                model.toggleRecord()
            }
            .buttonStyle(BarButtonStyle(isOn: model.isRecording, onColor: Palette.record, offColor: Palette.record, width: 44, symbolSize: 17))
            .help(model.isRecording ? "Stop Recording (R)" : "Record into the Selected Track (R)")
            Button("Metronome", systemImage: model.preferences.metronome ? "metronome.fill" : "metronome") { model.toggleMetronome() }
                .buttonStyle(BarButtonStyle(isOn: model.preferences.metronome, onColor: Palette.metronome))
                .help(model.preferences.metronome ? "Turn Off the Metronome" : "Turn On the Metronome")
                .accessibilityValue(model.preferences.metronome ? "On" : "Off")
            Button("Follow Playhead", systemImage: "arrow.right.to.line") { model.preferences.followPlayhead.toggle() }
                .buttonStyle(BarButtonStyle(isOn: model.preferences.followPlayhead))
                .help(model.preferences.followPlayhead ? "Stop Scrolling with the Playhead" : "Scroll with the Playhead")
                .accessibilityValue(model.preferences.followPlayhead ? "On" : "Off")
        }
    }
}
