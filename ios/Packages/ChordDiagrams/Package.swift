// swift-tools-version: 6.2
import PackageDescription

// ChordDiagrams reads a chord's notes and quality from ChordKit and uses nothing else of the app.
// The two shape files are package resources, read through Bundle.module.
let package = Package(
    name: "ChordDiagrams",
    platforms: [.iOS("27.0")],
    products: [.library(name: "ChordDiagrams", targets: ["ChordDiagrams"])],
    dependencies: [.package(path: "../ChordKit")],
    targets: [
        .target(
            name: "ChordDiagrams",
            dependencies: [.product(name: "ChordKit", package: "ChordKit")],
            resources: [.process("ChordShapes.json"), .process("UkuleleShapes.json")])
    ],
    swiftLanguageModes: [.v6]
)
