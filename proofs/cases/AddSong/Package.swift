// swift-tools-version: 6.2
import PackageDescription

// The app's import code, compiled for the Mac so the check on each push can replay an order of `proofs/tla/AddSongIntake.tla` on it with no
// simulator. `Sources/PraiseLineup` holds links to the app's own files, never copies.
let package = Package(
    name: "AddSong",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "../../../ios/Packages/Domain"), .package(path: "../../../ios/Packages/ChordKit")],
    targets: [
        .target(
            name: "PraiseLineup",
            dependencies: [.product(name: "Domain", package: "Domain"), .product(name: "ChordKit", package: "ChordKit")]),
        .testTarget(name: "AddSongReplay", dependencies: ["PraiseLineup"]),
    ],
    swiftLanguageModes: [.v6])
