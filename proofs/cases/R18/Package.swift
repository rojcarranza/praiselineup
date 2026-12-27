// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "R18",
    platforms: [.macOS("27.0")],
    dependencies: [.package(path: "../../../ios/Packages/ChordKit"), .package(path: "../../../ios/Packages/Domain")],
    targets: [.executableTarget(name: "R18", dependencies: [.product(name: "ChordKit", package: "ChordKit"), .product(name: "Domain", package: "Domain")])],
    swiftLanguageModes: [.v6]
)
