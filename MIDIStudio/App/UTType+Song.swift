import MIDIStudioCore
import UniformTypeIdentifiers

extension UTType {
    /// A .midistudio file, declared in Info.plist.
    static let midiStudioSong = UTType(exportedAs: SongFile.typeIdentifier)
}
