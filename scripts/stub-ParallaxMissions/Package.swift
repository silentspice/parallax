// swift-tools-version:5.9

// The open-source stand-in for the private ParallaxMissions package
// (SSS-391). scripts/bootstrap.sh copies this folder to ../ParallaxMissions
// when you have no real checkout.
//
// It has the real package's name, product, module and entry point, so the
// same Xcode project builds with either. Its provider has no missions, no
// tutorial and no Skirmish, so the build plays online only. The file
// `.parallax-missions-stub` marks it, and the App Store archive refuses a
// package that has that file.

import PackageDescription

let package = Package(
    name: "ParallaxMissions",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
        .tvOS(.v17),
    ],
    products: [
        .library(name: "ParallaxMissions", targets: ["ParallaxMissions"]),
    ],
    dependencies: [
        // bootstrap.sh writes your clone's folder name in place of PARALLAX_DIR.
        .package(path: "../PARALLAX_DIR/Packages/SinglePlayerAPI"),
    ],
    targets: [
        .target(name: "ParallaxMissions", dependencies: [
            .product(name: "SinglePlayerAPI", package: "SinglePlayerAPI"),
        ]),
    ]
)
