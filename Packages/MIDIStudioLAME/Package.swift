// swift-tools-version: 6.2
import PackageDescription

/// LAME 3.100 (libmp3lame, encoder only), LGPL-2.0-or-later. Built as its own dynamic library
/// (MIDIStudioLAME.framework inside MIDI Studio.app) so it can be replaced, as the LGPL requires. The
/// upstream C sources are unmodified (compiled with warnings suppressed); see COPYING.
let package = Package(
    name: "MIDIStudioLAME",
    platforms: [.macOS("26.0")],
    products: [.library(name: "MIDIStudioLAME", type: .dynamic, targets: ["CLame"])],
    targets: [
        .target(
            name: "CLame",
            path: "Sources/CLame",
            exclude: ["config"],
            cSettings: [
                .unsafeFlags(["-w", "-UDEBUG", "-fno-profile-instr-generate", "-fno-coverage-mapping"]),
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("config"),
            ]
        ),
    ]
)
