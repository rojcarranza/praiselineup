// swift-tools-version: 6.2
import PackageDescription

// Builds the app's own files (the links in Sources/PraiseLineup/Shipped) for the Mac, so R21's cases run on the shipped code with no
// simulator. The app's Swift files stay where they are, since other rules cover many of them too and the stage check holds those until
// their own pieces are done.
let package = Package(
    name: "R21",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(path: "../../../ios/Packages/ChordKit"), .package(path: "../../../ios/Packages/Domain"),
        .package(path: "../../../ios/Packages/PracticeAudio"),
    ],
    targets: [
        // The Mac has no UIKit; stage mode's session asks it only for the names of a pedal's keys.
        .target(name: "UIKit"),
        .executableTarget(
            name: "PraiseLineup",
            dependencies: [
                "UIKit", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain"),
                .product(name: "StarterSongs", package: "Domain"), .product(name: "PracticeAudio", package: "PracticeAudio"),
            ]),
    ],
    swiftLanguageModes: [.v6]
)
