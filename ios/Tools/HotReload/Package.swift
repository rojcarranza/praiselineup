// swift-tools-version:5.9
// The hot reload dylib for the simulator (ios/Tools/hot_reload.sh): InjectionLite and a small shim, built from source into one
// dynamic library that the launcher inserts with SIMCTL_CHILD_DYLD_INSERT_LIBRARIES. No app target links it.
import PackageDescription

let package = Package(
    name: "PLHotReload",
    platforms: [.iOS(.v17)],
    products: [.library(name: "PLHotReload", type: .dynamic, targets: ["PLHotReloadBoot"])],
    dependencies: [
        // Exactly one release, with Package.resolved pinning it and its three packages: InjectionLite follows Xcode closely, so a new
        // release is taken on purpose, never picked up by a build.
        .package(url: "https://github.com/johnno1962/InjectionLite", exact: "3.0.3"),
        // The symbol tables of loaded images, for the shape check; the version InjectionLite 3.0.3 resolves to.
        .package(url: "https://github.com/johnno1962/DLKit", exact: "3.6.1"),
    ],
    targets: [
        .target(
            name: "PLHotReload",
            dependencies: [
                .product(name: "InjectionLite", package: "InjectionLite"), .product(name: "DLKitD", package: "DLKit"),
            ]),
        // Objective-C, because only a C constructor runs when dyld inserts the library; Swift has none.
        .target(name: "PLHotReloadBoot", dependencies: ["PLHotReload"]),
    ]
)
