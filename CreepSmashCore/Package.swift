// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CreepSmashCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CreepSmashCore", targets: ["CreepSmashCore"])
    ],
    targets: [
        // Continuing a saved game replays it, which takes about 13 times longer without optimization.
        // So build.sh tests with `-c release` and builds the app with SWIFT_OPTIMIZATION_LEVEL=-O
        // (no unsafe flags here: they would keep other packages from depending on this one).
        .target(name: "CreepSmashCore"),
        .testTarget(name: "CreepSmashCoreTests", dependencies: ["CreepSmashCore"], exclude: ["ReferenceGames.json", "MessageFormat.json"])
    ]
)
