// swift-tools-version: 6.2
import PackageDescription

// Domain holds the app's models and rules: the bottom of the app's folder order (docs/ARCHITECTURE.md, "Folder order"), above ChordKit and
// PracticeAudio and below every folder left in the app. It uses no UI framework and nothing of the app, which the compiler enforces.
// It also builds for macOS so that `swift test` runs its tests on the Mac with no simulator (gate_unit_tests.sh).
// The starter songs are a target of their own, StarterSongs, because StarterLibrary.json (2 MB) is a resource: Xcode copies a package's
// resources into every target that links it, and the share extension, which links Domain, never reads them. The app links both.
// SongForms makes up songs from the parts a song can have and opens, saves and reads them back. The tests and the push check
// (proofs/cases/app) link it, the app never does.
// The tests may read ChordDiagrams too, for the tests of the starter songs' chord shapes; Domain itself may not.
let package = Package(
    name: "Domain",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "Domain", targets: ["Domain"]),
        .library(name: "StarterSongs", targets: ["StarterSongs"]),
        .library(name: "SongForms", targets: ["SongForms"]),
    ],
    dependencies: [.package(path: "../ChordKit"), .package(path: "../PracticeAudio"), .package(path: "../ChordDiagrams")],
    targets: [
        .target(
            name: "Domain",
            dependencies: [.product(name: "ChordKit", package: "ChordKit"), .product(name: "PracticeAudio", package: "PracticeAudio")]),
        .target(name: "StarterSongs", dependencies: ["Domain"], resources: [.process("StarterLibrary.json")]),
        .target(name: "SongForms", dependencies: ["Domain", .product(name: "ChordKit", package: "ChordKit")]),
        .testTarget(
            name: "DomainTests",
            dependencies: [
                "Domain", "SongForms", "StarterSongs", .product(name: "ChordKit", package: "ChordKit"),
                .product(name: "PracticeAudio", package: "PracticeAudio"), .product(name: "ChordDiagrams", package: "ChordDiagrams"),
            ]),
    ],
    swiftLanguageModes: [.v6]
)
