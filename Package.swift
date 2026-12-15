// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WiFiRank",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "RankCore"),
        .executableTarget(name: "WiFiRank", dependencies: ["RankCore"]),
        .testTarget(name: "RankCoreTests", dependencies: ["RankCore"])
    ]
)
