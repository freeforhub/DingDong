// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DingDong", platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Engine"),
        .executableTarget(name: "DingDong", dependencies: ["Engine"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine"]),
    ])
