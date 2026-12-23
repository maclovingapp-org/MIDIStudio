import MIDIStudioCore
import SwiftUI

/// The bottom of the editor: octave and velocity, the chord buttons of the song's key, and an on-screen piano that
/// shows which Mac key plays which note in keyboard mode.
struct KeyboardPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            controls
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            // The keys fill the panel from edge to edge.
            OnScreenPiano()
                .frame(height: 104)
                .background(Palette.seam)
        }
        .background(Palette.panel)
    }

    private var isKeyboardMode: Bool { model.preferences.inputMode == .computerKeyboard }

    /// Chords lead; octave and velocity trail. When the roll is narrow they move to a second line.
    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                ChordStrip(showKeys: isKeyboardMode)
                Spacer(minLength: 8)
                octaveControl
                velocityControl
            }
            VStack(alignment: .leading, spacing: 8) {
                ChordStrip(showKeys: isKeyboardMode)
                HStack(spacing: 16) {
                    octaveControl
                    velocityControl
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(hint)
    }

    private var octaveControl: some View {
        HStack(spacing: 6) {
            LabeledValue(title: "Octave", value: "C\(model.octave)", key: isKeyboardMode ? "Z X" : nil)
            Stepper("Octave", value: Bindable(model).octave, in: KeyboardLayout.octaveRange)
                .labelsHidden()
        }
        .fixedSize()
        .help("The octave the A key plays (Z and X in keyboard mode)")
    }

    private var velocityControl: some View {
        HStack(spacing: 6) {
            LabeledValue(title: "Velocity", value: "\(model.velocity)", key: isKeyboardMode ? "C V" : nil)
            Stepper("Velocity") {
                model.velocity = KeyboardLayout.velocity(after: model.velocity, up: true)
            } onDecrement: {
                model.velocity = KeyboardLayout.velocity(after: model.velocity, up: false)
            }
            .labelsHidden()
        }
        .fixedSize()
        .help("How hard new notes are played (C and V in keyboard mode)")
    }

    private var hint: String {
        if isKeyboardMode {
            return "Letter keys play notes, 1 to 7 play chords, Shift adds the 7th. Space plays, R records."
        }
        return "Double-click the grid to add a note. Drag to move, drag the right edge to change length."
    }
}

private struct LabeledValue: View {
    let title: String
    let value: String
    let key: String?

    var body: some View {
        HStack(spacing: 6) {
            Text(title).foregroundStyle(.secondary)
            Text(value)
                .font(.body.monospacedDigit().weight(.medium))
                .foregroundStyle(Palette.displayText)
                .frame(minWidth: 28)
                .padding(.horizontal, 5)
                .frame(height: 22)
                .background(Palette.well, in: .rect(cornerRadius: 5, style: .continuous))
            if let key {
                KeyCap(text: key)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .frame(minHeight: 18)
            .background(Palette.control, in: .rect(cornerRadius: 4, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// The seven chords of the song's key. Press and hold to play; number keys play them in keyboard mode.
private struct ChordStrip: View {
    @Environment(AppModel.self) private var model
    let showKeys: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(model.chords.enumerated()), id: \.offset) { degree, chord in
                ChordButton(degree: degree, chord: chord, showKey: showKeys, isActive: model.activeChords.contains(degree))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chords in \(model.song?.key.description ?? "")")
    }
}

private struct ChordButton: View {
    @Environment(AppModel.self) private var model
    let degree: Int
    let chord: Chord
    let showKey: Bool
    let isActive: Bool
    @State private var isPressed = false
    @State private var isHovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        VStack(spacing: 0) {
            Text(chord.name)
                .font(.body.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(showKey ? "\(degree + 1)" : chord.numeral)
                .font(.subheadline)
                .foregroundStyle(isActive ? Color.white.opacity(0.9) : .secondary)
        }
        .foregroundStyle(isActive ? Color.white : Color.primary)
        .frame(width: 50, height: 38)
        .background(isActive ? Color.accentColor : Palette.control, in: shape)
        .highlight(in: shape, isHovered: isHovered && !isActive, isPressed: false)
        .contentShape(shape)
        .onHover { isHovered = $0 }
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !isPressed else { return }
                isPressed = true
                model.playChord(degree, down: true)
            }
            .onEnded { _ in
                isPressed = false
                model.playChord(degree, down: false)
            })
        .help("Play \(chord.name)\(showKey ? " (key \(degree + 1))" : "")")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chord.name) chord, \(chord.numeral)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            model.playChord(degree, down: true)
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                model.playChord(degree, down: false)
            }
        }
    }
}

/// A piano covering the chord octave and the two octaves the letter keys play.
struct OnScreenPiano: View {
    @Environment(AppModel.self) private var model
    @State private var pressed: Int?

    private var lowestC: Int { (model.octave - model.preferences.chordOctaveOffset + 1) * 12 }
    private var highestPitch: Int { (model.octave + 2) * 12 + 11 }
    private var whitePitches: [Int] { (lowestC...highestPitch).filter { !NoteName.isBlack($0) } }
    private var lettersBase: Int { (model.octave + 1) * 12 }
    private var showLetters: Bool { model.preferences.inputMode == .computerKeyboard && model.preferences.showKeyLabels }

    var body: some View {
        GeometryReader { geometry in
            let whites = whitePitches
            let keyWidth = geometry.size.width / CGFloat(whites.count)
            let height = geometry.size.height
            ZStack(alignment: .topLeading) {
                ForEach(Array(whites.enumerated()), id: \.element) { index, pitch in
                    key(pitch, black: false)
                        .frame(width: keyWidth - 1, height: height)
                        .offset(x: CGFloat(index) * keyWidth)
                }
                ForEach(Array(whites.enumerated()), id: \.element) { index, pitch in
                    if pitch + 1 <= highestPitch, NoteName.isBlack(pitch + 1) {
                        key(pitch + 1, black: true)
                            .frame(width: keyWidth * 0.6, height: height * 0.6)
                            .offset(x: CGFloat(index + 1) * keyWidth - keyWidth * 0.3)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard let pitch = pitch(at: value.location, keyWidth: keyWidth, height: height), pitch != pressed else { return }
                    pressed = pitch
                    model.noteOn([pitch], source: .screenPiano)
                }
                .onEnded { _ in
                    pressed = nil
                    model.noteOff(source: .screenPiano)
                })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("On-screen piano, \(NoteName.name(for: lowestC)) to \(NoteName.name(for: highestPitch))")
        .accessibilityHint("Click or drag across the keys to play")
    }

    private func key(_ pitch: Int, black: Bool) -> some View {
        let held = model.heldPitches[pitch] != nil
        let offset = pitch - lettersBase
        let letter = showLetters ? KeyboardLayout.label(forNoteOffset: offset) : nil
        return Group { if black { BlackKey(isPressed: held) } else { WhiteKey(isPressed: held) } }
            .overlay(alignment: .bottom) {
                VStack(spacing: 1) {
                    if let letter {
                        Text(letter)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(held ? Color.white : Color(nsColor: black ? Palette.pianoBlackLabel : Palette.pianoWhiteLabel))
                    }
                    if !black, pitch % 12 == 0 {
                        Text(NoteName.name(for: pitch))
                            .font(.subheadline)
                            .foregroundStyle(held ? Color.white : Color(nsColor: Palette.pianoWhiteLabel).opacity(0.75))
                    }
                }
                .padding(.bottom, black ? 10 : 7)
                .allowsHitTesting(false)
            }
    }

    private func pitch(at point: CGPoint, keyWidth: CGFloat, height: CGFloat) -> Int? {
        guard point.x >= 0, point.y >= 0, point.y <= height else { return nil }
        let whites = whitePitches
        let index = Int(point.x / keyWidth)
        guard whites.indices.contains(index) else { return nil }
        let white = whites[index]
        if point.y < height * 0.6 {
            let within = point.x - CGFloat(index) * keyWidth
            if within > keyWidth * 0.7, white + 1 <= highestPitch, NoteName.isBlack(white + 1) { return white + 1 }
            if within < keyWidth * 0.3, white - 1 >= lowestC, NoteName.isBlack(white - 1) { return white - 1 }
        }
        return white
    }
}
