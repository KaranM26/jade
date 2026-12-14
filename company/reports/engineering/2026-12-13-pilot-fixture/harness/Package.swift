// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "fixture", platforms: [.macOS(.v26)],
  dependencies: [.package(path: "JadeStore")],
  targets: [.target(name: "JadeCore", dependencies: [.product(name: "JadeStore", package: "JadeStore")]),
            .executableTarget(name: "fixture", dependencies: ["JadeCore"], swiftSettings: [.unsafeFlags(["-enable-testing"])])])
