// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MIDIStudioCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MIDIStudioCore", targets: ["MIDIStudioCore"])
    ],
    dependencies: [
        // LAME for MP3 export, linked dynamically (LGPL).
        .package(path: "../MIDIStudioLAME")
    ],
    targets: [
        .target(name: "MIDIStudioCore", dependencies: [.product(name: "MIDIStudioLAME", package: "MIDIStudioLAME")]),
        .testTarget(name: "MIDIStudioCoreTests", dependencies: ["MIDIStudioCore"])
    ]
)
