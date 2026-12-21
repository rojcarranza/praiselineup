// swift-tools-version: 6.2
import PackageDescription

// ChordKit uses no other package or folder of the app; the compiler refuses a reference upward (docs/ARCHITECTURE.md, "Folder order").
// Its types are plain values, so it keeps the default isolation (nonisolated) the app's code was written for.
let package = Package(
    name: "ChordKit",
    platforms: [.iOS("27.0")],
    products: [.library(name: "ChordKit", targets: ["ChordKit"])],
    targets: [
        .target(name: "ChordKit")
    ],
    swiftLanguageModes: [.v6]
)
