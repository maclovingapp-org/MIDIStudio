import MIDIStudioCore
import SwiftUI

/// Make Slower or Make Faster for the Notes menu: 10%, 25%, 50% or a percentage of one's own.
struct SpeedMenu: View {
    let model: AppModel
    let direction: SpeedChange.Direction

    var body: some View {
        Menu(direction.title) {
            ForEach(SpeedChange.presets, id: \.self) { percent in
                Button("\(percent.formatted())%") { model.changeSpeed(SpeedChange(direction, percent: percent)) }
            }
            Divider()
            Button("Custom…") { model.speedPrompt = SpeedPrompt(direction: direction) }
        }
    }
}
