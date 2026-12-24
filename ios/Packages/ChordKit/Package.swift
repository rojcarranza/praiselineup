// swift-tools-version: 6.2
import PackageDescription

// ChordKit uses no other package or folder of the app; the compiler refuses a reference upward (docs/ARCHITECTURE.md, "Folder order").
// Its types are plain values, so it keeps the default isolation (nonisolated) the app's code was written for.
// It also builds for macOS so that `swift test` runs its tests on the Mac with no simulator (gate_unit_tests.sh).
let package = Package(
    name: "ChordKit",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [.library(name: "ChordKit", targets: ["ChordKit"])],
    targets: [
        .target(name: "ChordKit"),
        .testTarget(name: "ChordKitTests", dependencies: ["ChordKit"]),
    ],
    swiftLanguageModes: [.v6]
)
