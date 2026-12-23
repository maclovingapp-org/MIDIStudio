import AppKit
import MIDIStudioCore
import SwiftUI

/// A Settings page.
enum SettingsCategory: String, CaseIterable, Identifiable {
    case general, keyboard, recording, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .keyboard: "Keyboard"
        case .recording: "Recording"
        case .updates: "Updates"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .keyboard: "keyboard"
        case .recording: "record.circle"
        case .updates: "arrow.triangle.2.circlepath"
        }
    }

    /// The page's settings by label, which the search lists.
    var settings: [String] {
        switch self {
        case .general: ["Instrument for new tracks", "Follow the playhead", "Grid"]
        case .keyboard: ["Start in keyboard mode", "Show key letters on the piano", "Number keys play seventh chords",
                         "Chord octave"]
        case .recording: ["Count in one bar", "Quantize recorded notes", "Metronome"]
        case .updates: ["Check for updates automatically", "Get beta updates", "Check Now"]
        }
    }

    /// Other words that find the page.
    var keywords: [String] {
        switch self {
        case .general: ["instrument", "piano", "strings", "guitar", "synth", "snap", "scroll", "track"]
        case .keyboard: ["mac keyboard", "typing", "chords", "letters", "labels", "octave", "seventh", "7th", "mode"]
        case .recording: ["record", "click", "metronome", "quantize", "count-in", "timing"]
        case .updates: ["sparkle", "beta", "version", "update"]
        }
    }

    func matches(_ query: String) -> Bool {
        let q = query.lowercased()
        return title.lowercased().contains(q) || keywords.contains { $0.contains(q) }
            || settings.contains { $0.lowercased().contains(q) }
    }
}

/// The Macloving Settings layout: a persistent category sidebar with search, a compact leading page title and
/// grouped native controls.
struct SettingsView: View {
    @Environment(UpdateController.self) private var updates
    @State private var selection: SettingsCategory = .general
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    /// Space above the sidebar's search for the traffic lights.
    static let trafficLightClearance: CGFloat = 48
    /// The leading margin a grouped Form gives its cards on macOS; the page title sits on it.
    static let formMargin: CGFloat = 20

    private var categories: [SettingsCategory] {
        SettingsCategory.allCases.filter { $0 != .updates || updates.isAvailable }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var filtered: [SettingsCategory] {
        trimmedQuery.isEmpty ? categories : categories.filter { $0.matches(trimmedQuery) }
    }

    /// Single settings whose label contains the search text.
    private var hits: [(category: SettingsCategory, title: String)] {
        guard !trimmedQuery.isEmpty else { return [] }
        return categories.flatMap { c in
            c.settings.filter { $0.localizedCaseInsensitiveContains(trimmedQuery) }.map { (c, $0) }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(alignment: .leading, spacing: 0) {
                Text(selection.title)
                    .font(.title3.weight(.semibold))
                    .frame(height: 32)
                    .padding(.top, Self.trafficLightClearance - 2)
                    .padding(.horizontal, Self.formMargin)
                    .accessibilityAddTraits(.isHeader)
                page
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .frame(width: 480, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Palette.panel)
        }
        .frame(minHeight: 420, maxHeight: .infinity)
        .ignoresSafeArea()
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .background(SettingsWindowChrome())
        .onChange(of: query) {
            if let first = filtered.first ?? hits.first?.category, !filtered.contains(selection) { selection = first }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            BarSearchField(text: $query, prompt: "Search", height: 28, focus: $searchFocused) {
                if let first = filtered.first ?? hits.first?.category { selection = first }
            }
            .onKeyPress(.escape) {
                guard !query.isEmpty else { return .ignored }
                query = ""
                return .handled
            }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(filtered) { category in
                        Button { selection = category } label: {
                            CompactRow(symbol: category.symbol, title: category.title, isSelected: selection == category)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selection == category ? .isSelected : [])
                    }
                    if !hits.isEmpty {
                        SidebarHeading(title: "Settings")
                            .padding(.top, 10)
                        ForEach(hits, id: \.title) { hit in
                            Button { selection = hit.category } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(hit.title).font(.body).lineLimit(2).multilineTextAlignment(.leading)
                                    Text(hit.category.title).font(.subheadline).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, Metrics.rowPadding)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(hit.title), \(hit.category.title)")
                        }
                    }
                    if filtered.isEmpty && hits.isEmpty {
                        Text("No Results")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.top, 12)
                    }
                }
            }
        }
        .padding(.top, Self.trafficLightClearance)
        .padding(.horizontal, Metrics.sidebarInset - Metrics.rowPadding)
        .padding(.bottom, 12)
        .frame(width: 200)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.section)
        .overlay(alignment: .trailing) { Rectangle().fill(Palette.seam).frame(width: 1) }
    }

    @ViewBuilder private var page: some View {
        switch selection {
        case .general: GeneralSettingsPage()
        case .keyboard: KeyboardSettingsPage()
        case .recording: RecordingSettingsPage()
        case .updates: UpdatesSettingsPage()
        }
    }
}

struct GeneralSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var prefs = model.preferences
        Form {
            Section {
                Picker("Instrument for new tracks", selection: $prefs.newTrackInstrument) {
                    ForEach(Instrument.melodic) { Text($0.name).tag($0) }
                }
                Picker("Grid", selection: $prefs.grid) {
                    ForEach(GridValue.allCases) { Text($0.name).tag($0) }
                }
                Toggle("Follow the playhead", isOn: $prefs.followPlayhead)
            } footer: {
                Text("Sounds come from the instruments built into macOS, so nothing needs to be downloaded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct KeyboardSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var prefs = model.preferences
        Form {
            Section {
                Toggle("Start in keyboard mode", isOn: Binding(get: { prefs.inputMode == .computerKeyboard },
                                                               set: { prefs.inputMode = $0 ? .computerKeyboard : .regular }))
                Toggle("Show key letters on the piano", isOn: $prefs.showKeyLabels)
            } footer: {
                Text("In keyboard mode A to ; play the white keys and W E T Y U O P the black keys. Z and X change the octave, C and V the velocity.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Chords") {
                Toggle("Number keys play seventh chords", isOn: $prefs.seventhChords)
                Picker("Chord octave", selection: $prefs.chordOctaveOffset) {
                    Text("Same as the melody").tag(0)
                    Text("One octave lower").tag(1)
                    Text("Two octaves lower").tag(2)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct RecordingSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var prefs = model.preferences
        Form {
            Section {
                Toggle("Count in one bar", isOn: $prefs.countIn)
                Picker("Quantize recorded notes", selection: $prefs.recordQuantize) {
                    ForEach(GridValue.allCases) { Text($0.name).tag($0) }
                }
                Toggle("Metronome", isOn: $prefs.metronome)
            } footer: {
                Text("The metronome clicks while playing and recording. The count-in clicks even when it’s off.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct UpdatesSettingsPage: View {
    @Environment(UpdateController.self) private var updates

    var body: some View {
        @Bindable var updates = updates
        Form {
            Section {
                Toggle("Check for updates automatically", isOn: $updates.automaticallyChecks)
                Toggle("Get beta updates", isOn: $updates.betaUpdates)
            } footer: {
                HStack {
                    Spacer()
                    Button("Check Now") { updates.checkForUpdates() }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Gives the Settings window the System Settings frame: a transparent, untitled title bar with no separator and the
/// content running under it. The traffic lights stay real and in place.
private struct SettingsWindowChrome: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ nsView: Probe, context: Context) {}
}
