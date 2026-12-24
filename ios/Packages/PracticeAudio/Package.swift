// swift-tools-version: 6.2
import PackageDescription

// PracticeAudio reads the chart's chords from ChordKit for the band and uses nothing else of the app.
// Its engines keep the default isolation (nonisolated): their render and input callbacks run on audio threads.
// It also builds for macOS so that `swift test` runs its tests on the Mac with no simulator (gate_unit_tests.sh); macOS has no
// AVAudioSession, so the code that claims the iOS session compiles only for iOS.
let package = Package(
    name: "PracticeAudio",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [.library(name: "PracticeAudio", targets: ["PracticeAudio"])],
    dependencies: [.package(path: "../ChordKit")],
    targets: [
        .target(name: "PracticeAudio", dependencies: [.product(name: "ChordKit", package: "ChordKit")]),
        .testTarget(name: "PracticeAudioTests", dependencies: ["PracticeAudio", .product(name: "ChordKit", package: "ChordKit")]),
    ],
    swiftLanguageModes: [.v6]
)
