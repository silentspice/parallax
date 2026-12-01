//
//  AppDisplayNameTests.swift
//  ParallaxCoreTests
//
//  The name under the icon. Build 22 showed "ParallaxTVOS" on the Apple TV
//  home screen (SSS-397): the tvOS Info.plist had no CFBundleDisplayName, so
//  the label fell back to CFBundleName, which is the target name. The tvOS
//  target keeps PRODUCT_NAME = ParallaxTVOS (the scheme and archive use it),
//  so its plist must name the app itself.
//
//  On main the tvOS plist says "Parallax". On the open-source line every app
//  takes its name from PARALLAX_DISPLAY_NAME instead: the studio config sets
//  "Parallax" and the open placeholder is a neutral name. The archive guard in
//  ParallaxMissions checks the shipped name is "Parallax" on all three.
//

import XCTest

final class AppDisplayNameTests: XCTestCase {

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private func plist(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repoRoot.appendingPathComponent(path))
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testEveryAppTakesItsNameFromTheConfig() throws {
        for path in ["ParallaxTVOS/Info.plist", "ParallaxIPad/Info.plist", "ParallaxMacOS/Info.plist"] {
            let info = try plist(path)
            XCTAssertEqual(info["CFBundleDisplayName"] as? String, "$(PARALLAX_DISPLAY_NAME)", path)
        }
    }
}
