import CoreMIDI
import Foundation
import Observation

/// Listens to every connected MIDI keyboard and controller (USB, Bluetooth, network) and passes notes to the song in front.
@MainActor
@Observable
final class MIDIInput {
    private(set) var sourceNames: [String] = []
    @ObservationIgnored private var client = MIDIClientRef()
    @ObservationIgnored private var port = MIDIPortRef()
    @ObservationIgnored private var sources: Set<MIDIEndpointRef> = []
    @ObservationIgnored private let live: () -> AppModel?

    init(live: @escaping () -> AppModel?) {
        self.live = live
    }

    convenience init(model: AppModel) {
        self.init { [weak model] in model }
    }

    func start() {
        guard client == 0 else { return }
        let status = MIDIClientCreateWithBlock("MIDI Studio" as CFString, &client, Self.setupObserver { [weak self] in
            self?.connectSources()
        })
        guard status == noErr else { return }
        MIDIInputPortCreateWithProtocol(client, "MIDI Studio Input" as CFString, ._1_0, &port, Self.receiver { [weak self] in
            self?.deliver($0)
        })
        connectSources()
    }

    // CoreMIDI calls these blocks on its own threads. They have to be made in nonisolated functions: a closure written
    // in a main-actor method belongs to the main actor, and Swift stops the app when it runs on another thread.

    /// The block for incoming MIDI. Passes its notes on to the main actor.
    nonisolated static func receiver(_ deliver: @escaping @MainActor @Sendable ([Message]) -> Void) -> MIDIReceiveBlock {
        { list, _ in
            let messages = decode(list)
            guard !messages.isEmpty else { return }
            Task { @MainActor in deliver(messages) }
        }
    }

    /// The block for changes to the connected devices.
    nonisolated static func setupObserver(_ changed: @escaping @MainActor @Sendable () -> Void) -> MIDINotifyBlock {
        { notification in
            guard notification.pointee.messageID == .msgSetupChanged else { return }
            Task { @MainActor in changed() }
        }
    }

    private func connectSources() {
        var names: [String] = []
        var found: Set<MIDIEndpointRef> = []
        for index in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(index)
            MIDIPortConnectSource(port, source, nil)   // connecting twice is harmless
            found.insert(source)
            var name: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(source, kMIDIPropertyDisplayName, &name) == noErr, let name {
                names.append(name.takeRetainedValue() as String)
            }
        }
        sourceNames = names
        update(sources: found)
    }

    /// A keyboard that's unplugged while a key is down never says that the key came up.
    func update(sources found: Set<MIDIEndpointRef>) {
        if !sources.isSubset(of: found) { live()?.releaseAllNotes() }
        sources = found
    }

    struct Message: Sendable, Equatable {
        var channel: Int
        var pitch: Int
        /// 0 for note-off.
        var velocity: Int
    }

    private func deliver(_ messages: [Message]) {
        guard let model = live() else { return }
        for message in messages {
            // One live note per channel and pitch, so chords from a keyboard sound and record together.
            let source = NoteSource.midi(channel: message.channel << 8 | message.pitch)
            if message.velocity > 0 {
                model.noteOn([message.pitch], velocity: message.velocity, source: source)
            } else {
                model.noteOff(source: source)
            }
        }
    }

    /// Note-on and note-off messages in a MIDI 1.0 Universal MIDI Packet list.
    nonisolated static func decode(_ list: UnsafePointer<MIDIEventList>) -> [Message] {
        var messages: [Message] = []
        for packet in list.unsafeSequence() {
            let words = MIDIEventPacket.WordCollection(packet)
            for word in words {
                guard word >> 28 == 0x2 else { continue }   // MIDI 1.0 channel voice message
                messages += decode(word: word)
            }
        }
        return messages
    }

    nonisolated static func decode(word: UInt32) -> [Message] {
        let status = (word >> 16) & 0xF0
        let channel = Int((word >> 16) & 0x0F)
        let pitch = Int((word >> 8) & 0x7F)
        let velocity = Int(word & 0x7F)
        switch status {
        case 0x90: return [Message(channel: channel, pitch: pitch, velocity: velocity)]
        case 0x80: return [Message(channel: channel, pitch: pitch, velocity: 0)]
        default: return []
        }
    }
}
