import MaclovingOnboarding
import SwiftUI

/// MIDI Studio's first-run pages for the shared Macloving onboarding template, which draws the window, the app's real
/// icon, the keyboard (Return continues, Esc skips, ⌘[ goes back), VoiceOver and Help › Welcome to MIDI Studio.
/// Changes need the owner's OK on new screenshots before a release (Macloving onboarding rule).
@MainActor
enum MIDIStudioOnboarding {
    static func show(model: AppModel) {
        MaclovingOnboarding.show(pages: { pages() }) { _ in
            model.preferences.hasCompletedOnboarding = true
        }
    }

    /// First launch only; test runs skip it unless a test asks for it with `-MIDIStudioShowOnboarding`.
    static func showIfNeeded(model: AppModel) {
        let forced = ProcessInfo.processInfo.arguments.contains("-MIDIStudioShowOnboarding")
        guard forced || (!model.preferences.hasCompletedOnboarding && !AppConfiguration.isRunningTests) else { return }
        show(model: model)
    }

    @OnboardingBuilder
    static func pages() -> [OnboardingPage] {
        OnboardingPage.welcome(
            title: MaclovingOnboarding.welcomeTitle,
            message: "Open a MIDI file or start a song, change its notes and sounds, and play along.",
            items: [
                OnboardingItem(symbol: "doc.badge.arrow.up", title: "Drop in a MIDI file",
                               detail: "Every track opens in a piano roll you can edit with the mouse."),
                OnboardingItem(symbol: "pianokeys", title: "Five built-in instruments",
                               detail: "Grand piano, electric piano, strings, guitar and synth. Nothing to download."),
                OnboardingItem(symbol: "clock.arrow.circlepath", title: "Go back to earlier versions",
                               detail: "Songs keep their history. Restore the whole song, one track or a few bars.")
            ]
        )
        OnboardingPage.features(
            title: "Two ways to play",
            message: "Switch between them in the top bar or with ⌘K.",
            symbol: OnboardingSymbol("keyboard"),
            items: [
                OnboardingItem(symbol: "cursorarrow", title: "Regular mode",
                               detail: "Double-click to add notes and drag to move them. Click the on-screen piano or play a MIDI keyboard."),
                OnboardingItem(symbol: "keyboard", title: "Keyboard mode",
                               detail: "A to ; play notes and W to P the sharps. Keys 1 to 7 play the chords of the song’s key."),
                OnboardingItem(symbol: "record.circle", title: "Record what you play",
                               detail: "Press ⌘R to record into the selected track while the song plays, after a one-bar count-in.")
            ]
        )
        OnboardingPage.done(
            title: "You’re ready",
            message: "Drop a MIDI file on the window, or choose New Song to start from nothing.",
            items: [
                OnboardingItem(symbol: "space", title: "Space plays and stops",
                               detail: "Return goes back to the start."),
                OnboardingItem(symbol: "square.and.arrow.up", title: "Export MIDI or audio",
                               detail: "The Export button makes MIDI, WAV, AIFF, FLAC, M4A and MP3 files."),
                OnboardingItem(symbol: "questionmark.circle", title: "See this again",
                               detail: "Choose Help › Welcome to MIDI Studio.")
            ],
            finishTitle: "Start Using MIDI Studio"
        )
    }
}
