// swift-tools-version: 6.2
import PackageDescription

// The app's own store, sync, push, import, stage, chart and chord timing files, and those that show a group in a widget, a reminder, the
// calendar or on the Lock Screen (the links in Sources/PraiseLineup/Shipped), built for the Mac, so a rule's cases run on the shipped code
// with no simulator.
// A rule adds a program of its own; run.sh builds and runs one that answers cases. The app's Swift files stay where they are, since several
// rules cover the same ones and the stage check holds those until each rule's piece is done.
let package = Package(
    name: "AppCases",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(path: "../../../ios/Packages/ChordDiagrams"), .package(path: "../../../ios/Packages/ChordKit"),
        .package(path: "../../../ios/Packages/Domain"), .package(path: "../../../ios/Packages/PracticeAudio"),
    ],
    targets: [
        // The Mac has no UIKit; stage mode's session asks it only for the names of a pedal's keys, the push code for a push token and the
        // import for a letter's font.
        .target(name: "UIKit"),
        // The Mac has no Live Activities.
        .target(name: "ActivityKit"),
        // The Mac's own stops a program that is no app bundle, so the push code gets this one.
        .target(name: "UserNotifications"),
        .target(
            name: "PraiseLineup",
            dependencies: [
                "ActivityKit", "UIKit", "UserNotifications", .product(name: "ChordDiagrams", package: "ChordDiagrams"),
                .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain"),
                .product(name: "StarterSongs", package: "Domain"), .product(name: "PracticeAudio", package: "PracticeAudio"),
            ],
            // The import's reader looks at every pixel of a page: unoptimized, R14's replay takes four times as long, which is more than the
            // optimizer adds to the build.
            swiftSettings: [.unsafeFlags(["-O"])]),
        .executableTarget(name: "AddSongReplay", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "DatesAndFeedReplay",
            dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "OutsideGroupReplay",
            dependencies: ["PraiseLineup", "UserNotifications", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "NothingLeftReplay",
            dependencies: [
                "PraiseLineup", "UserNotifications", .product(name: "ChordDiagrams", package: "ChordDiagrams"), .product(name: "Domain", package: "Domain"),
                .product(name: "PracticeAudio", package: "PracticeAudio"),
            ]),
        .executableTarget(name: "PushReplay", dependencies: ["PraiseLineup"]),
        .executableTarget(name: "MarkCases", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "R21Cases",
            dependencies: ["PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "R22Cases", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "R23Cases",
            dependencies: [
                "PraiseLineup", .product(name: "ChordDiagrams", package: "ChordDiagrams"), .product(name: "Domain", package: "Domain"),
                .product(name: "PracticeAudio", package: "PracticeAudio"),
            ]),
        .executableTarget(
            name: "R24Replay",
            dependencies: ["PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "R18Cases",
            dependencies: [.product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "R19Cases", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "R27Cases",
            dependencies: ["PraiseLineup", "UserNotifications", .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "R32Cases", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "R31Cases",
            dependencies: ["PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "SessionGroupsReplay",
            dependencies: ["PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "StageReplay", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "SoundReplay", dependencies: [.product(name: "PracticeAudio", package: "PracticeAudio")]),
        .executableTarget(
            name: "SongSyncCases",
            dependencies: ["PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "SongCases", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "R1Orders", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "SetlistCases",
            dependencies: ["PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "SongFileCases",
            dependencies: [
                "PraiseLineup", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain"),
                .product(name: "SongForms", package: "Domain"),
            ]),
        .executableTarget(name: "R30Replay", dependencies: ["PraiseLineup", .product(name: "Domain", package: "Domain")]),
        .executableTarget(name: "FollowReplay", dependencies: ["PraiseLineup"]),
        // The pretend server of two groups that the random orders play against, with nothing of the app in it but the list joins of `Domain`.
        .target(name: "PretendServer", dependencies: [.product(name: "Domain", package: "Domain")]),
        .executableTarget(
            name: "RandomOrders",
            dependencies: [
                "PraiseLineup", "PretendServer", .product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain"),
                .product(name: "StarterSongs", package: "Domain"),
            ]),
    ],
    swiftLanguageModes: [.v6]
)
