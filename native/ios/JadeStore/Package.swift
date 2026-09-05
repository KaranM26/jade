// swift-tools-version: 6.2
import PackageDescription

// Jade's encrypted on-device store, as a standalone package.
//
// Deliberately NOT part of an app target yet: the SwiftUI-vs-UIKit shell decision and the
// minimum-iOS-version decision are both still open (PLAN_2026-08-12_native_ios.md §7), and
// neither of them affects this layer. Keeping it standalone also means its tests run on the
// Mac with no simulator, no device and no Apple Developer account.
//
// macOS is listed so `swift test` works from the command line. iOS 26 is the floor the app
// will need for FoundationModels; nothing in this target requires it.
let package = Package(
    name: "JadeStore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "JadeStore", targets: ["JadeStore"]),
    ],
    targets: [
        .target(name: "JadeStore"),
        .testTarget(
            name: "JadeStoreTests",
            dependencies: ["JadeStore"],
            resources: [.copy("migration_vectors.json")]
        ),
    ]
)
