// swift-tools-version: 6.2
import PackageDescription

// ChordDiagrams reads a chord's notes and quality from ChordKit and uses nothing else of the app.
// The two shape files and chords-db's MIT licence are package resources, read through Bundle.module and shipped in the app.
// It also builds for macOS so that `swift test` runs its tests on the Mac with no simulator (gate_unit_tests.sh).
let package = Package(
    name: "ChordDiagrams",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [.library(name: "ChordDiagrams", targets: ["ChordDiagrams"])],
    dependencies: [.package(path: "../ChordKit")],
    targets: [
        .target(
            name: "ChordDiagrams",
            dependencies: [.product(name: "ChordKit", package: "ChordKit")],
            resources: [.process("ChordShapes.json"), .process("UkuleleShapes.json"), .copy("chords-db-LICENSE.txt")]),
        .testTarget(name: "ChordDiagramsTests", dependencies: ["ChordDiagrams", .product(name: "ChordKit", package: "ChordKit")]),
    ],
    swiftLanguageModes: [.v6]
)
