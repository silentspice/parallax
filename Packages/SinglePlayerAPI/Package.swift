// swift-tools-version:5.9

// The single-player seam (SSS-334):
// the types and protocols between the open app and the closed mission
// content. It depends on NetrekProtocol only, never on the game engine, so
// the public repo builds it as it is.

import PackageDescription

let package = Package(
    name: "SinglePlayerAPI",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .tvOS(.v17),
    ],
    products: [
        .library(name: "SinglePlayerAPI", targets: ["SinglePlayerAPI"]),
    ],
    dependencies: [
        // By URL, as the engine and ParallaxMissions take it, so SwiftPM sees one package (SSS-401).
        // 0.4.x only: NetrekProtocol is 0.x, so a new minor may change its API.
        .package(url: "https://github.com/silentspice/NetrekProtocol.git", .upToNextMinor(from: "0.4.0")),
    ],
    targets: [
        .target(name: "SinglePlayerAPI", dependencies: [.product(name: "NetrekProtocol", package: "NetrekProtocol")]),
        .testTarget(name: "SinglePlayerAPITests", dependencies: ["SinglePlayerAPI"]),
    ]
)
