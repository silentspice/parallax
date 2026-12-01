//
//  StudioConfigTests.swift
//  ParallaxCoreTests
//
//  The studio's identity (Game Center IDs, keychain service,
//  report address) reaches the app as build settings baked into Info.plist
//  (SSS-392). With no studio config the values are neutral placeholders.
//

import XCTest
import SinglePlayerAPI
@testable import Parallax

final class StudioConfigTests: XCTestCase {
    private let studio: [String: Any] = [
        "GameCenterIDPrefix": "org.example.app",
        "KeychainService": "org.example.app.name",
        "ChatReportAddress": "reports@example.org",
        "UnlockProductID": "org.example.app.advanced",
        "SupportEmail": "help@example.org",
        "WebsiteAddress": "example.org/app",
        "PrivacyPageAddress": "example.org/app/privacy.html",
    ]

    func testPlaceholders_AreEmptyOrNeutral() {
        let config = StudioConfig(info: [:], bundleID: "org.example.netrek-client")
        XCTAssertEqual(config.gameCenterIDPrefix, "")
        XCTAssertEqual(config.chatReportAddress, "")
        XCTAssertEqual(config.keychainService, "org.example.netrek-client.netrek-name")
        XCTAssertEqual(config.unlockProductID, "org.example.netrek-client.advanced")
        // No studio contact: nothing to link to or show (SSS-398)
        XCTAssertEqual(config.supportEmail, "")
        XCTAssertNil(config.supportURL)
        XCTAssertNil(config.websiteURL)
        XCTAssertNil(config.privacyURL)
        XCTAssertNil(config.contactFooter)
        XCTAssertNil(config.privacyPageDisplay)
        XCTAssertNil(config.privacyPage)
    }

    func testStudioContact_BuildsTheLinksAndTheFooter() {
        let config = StudioConfig(info: studio, bundleID: "ignored")
        XCTAssertEqual(config.supportURL?.absoluteString, "mailto:help@example.org?subject=Parallax")
        XCTAssertEqual(config.websiteURL?.absoluteString, "https://example.org/app/?utm_source=parallax-app&utm_medium=credits")
        XCTAssertEqual(config.privacyURL?.absoluteString, "https://example.org/app/privacy.html")
        XCTAssertEqual(config.contactFooter, "example.org/app  \u{00B7}  help@example.org")
        XCTAssertEqual(config.privacyPageDisplay, "example.org/app/privacy.html")
        XCTAssertEqual(config.privacyPage, WebLink(display: "example.org/app/privacy.html",
                                                   url: URL(string: "https://example.org/app/privacy.html")!))
    }

    /// Addresses are written without a scheme, but a value that has one or ends in a slash still works.
    func testStudioAddresses_AreNormalised() throws {
        for written in ["silentspice.example/parallax", "silentspice.example/parallax/", "https://silentspice.example/parallax/",
                        "http://silentspice.example/parallax", " silentspice.example/parallax// "] {
            let config = StudioConfig(info: ["WebsiteAddress": written, "PrivacyPageAddress": written], bundleID: "x")
            XCTAssertEqual(config.websiteAddress, "silentspice.example/parallax", written)
            XCTAssertEqual(config.websiteURL?.absoluteString,
                           "https://silentspice.example/parallax/?utm_source=parallax-app&utm_medium=credits", written)
            XCTAssertEqual(config.privacyURL?.absoluteString, "https://silentspice.example/parallax", written)
        }
    }

    func testAnyNonEmptyWebAddress_YieldsAURL() {
        for written in ["example.org", "example.org/a b", "example.org/\u{00E9}t\u{00E9}", "exa mple.org/p?q=1"] {
            let config = StudioConfig(info: ["WebsiteAddress": written, "PrivacyPageAddress": written], bundleID: "x")
            XCTAssertNotNil(config.websiteURL, written)
            XCTAssertNotNil(config.privacyURL, written)
            XCTAssertFalse(config.websiteURL!.absoluteString.dropFirst(8).contains("//"), written)
        }
    }

    func testDisplayName_IsTheConfiguredOne() {
        XCTAssertEqual(StudioConfig(info: ["CFBundleDisplayName": "Netrek Client"], bundleID: "x").displayName, "Netrek Client")
        XCTAssertEqual(StudioConfig(info: ["CFBundleDisplayName": "$(PARALLAX_DISPLAY_NAME)"], bundleID: "x").displayName, "Parallax")
        XCTAssertEqual(StudioConfig(info: nil, bundleID: "x").displayName, "Parallax")
    }

    func testStudioContact_WithOnlySomeParts_ShowsOnlyThose() {
        let onlyEmail = StudioConfig(info: ["SupportEmail": "help@example.org"], bundleID: "x")
        XCTAssertEqual(onlyEmail.contactFooter, "help@example.org")
        XCTAssertNil(onlyEmail.websiteURL)
        let onlySite = StudioConfig(info: ["WebsiteAddress": "example.org/app"], bundleID: "x")
        XCTAssertEqual(onlySite.contactFooter, "example.org/app")
    }

    func testNoInfoAtAll_IsTheSameAsEmpty() {
        XCTAssertEqual(StudioConfig(info: nil, bundleID: "x.y"), StudioConfig(info: [:], bundleID: "x.y"))
    }

    func testValuesFromInfo_AreUsed() {
        let config = StudioConfig(info: studio, bundleID: "ignored")
        XCTAssertEqual(config.gameCenterIDPrefix, "org.example.app")
        XCTAssertEqual(config.keychainService, "org.example.app.name")
        XCTAssertEqual(config.chatReportAddress, "reports@example.org")
        XCTAssertEqual(config.unlockProductID, "org.example.app.advanced")
    }

    func testAnUnexpandedBuildSetting_CountsAsEmpty() {
        let config = StudioConfig(info: ["GameCenterIDPrefix": "$(PARALLAX_GAME_CENTER_PREFIX)",
                                         "ChatReportAddress": "  "], bundleID: "x.y")
        XCTAssertEqual(config.gameCenterIDPrefix, "")
        XCTAssertEqual(config.chatReportAddress, "")
    }

    // MARK: - Game Center

    func testGameCenterIDs_AreThePrefixAndTheName() {
        let ids = GameCenterIDs(prefix: "org.example.client")
        XCTAssertEqual(ids.achievement(.firstFlight), "org.example.client.first_flight")
        XCTAssertEqual(ids.achievement(.expertTactician), "org.example.client.expert_tactician")
        XCTAssertEqual(ids.missionsCompletedLeaderboard, "org.example.client.missions_completed")
        XCTAssertEqual(ids.totalStarsLeaderboard, "org.example.client.total_stars")
    }

    func testGameCenterIDs_Are13AchievementsAnd2Leaderboards() {
        let ids = GameCenterIDs(prefix: "p")
        let all = MissionBadge.allCases.compactMap { ids.achievement($0) }
            + [ids.missionsCompletedLeaderboard, ids.totalStarsLeaderboard].compactMap { $0 }
        XCTAssertEqual(Set(all).count, 15)
    }

    func testGameCenterIDs_WithNoPrefix_AreNil() {
        let ids = GameCenterIDs(prefix: "")
        XCTAssertNil(ids.achievement(.flawless))
        XCTAssertNil(ids.missionsCompletedLeaderboard)
        XCTAssertNil(ids.totalStarsLeaderboard)
    }

    // MARK: - The chat report address

    func testChatReport_WithNoAddress_HasNoMailLink() {
        let report = ChatReport(playerName: "Rude", server: "s", time: Date(), messages: [], address: "")
        XCTAssertNil(report.mailtoURL)
    }

    func testChatReport_UsesTheGivenAddress() throws {
        let report = ChatReport(playerName: "Rude", server: "s", time: Date(), messages: [], address: "reports@example.org")
        let url = try XCTUnwrap(report.mailtoURL)
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.path, "reports@example.org")
    }

    // MARK: - The files that carry the config

    private var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8)
    }

    func testEachAppInfoPlist_BakesInTheStudioKeys() throws {
        for plist in ["ParallaxMacOS/Info.plist", "ParallaxiPad/Info.plist", "ParallaxTVOS/Info.plist"] {
            let body = try text(plist)
            for (key, setting) in [("GameCenterIDPrefix", "PARALLAX_GAME_CENTER_PREFIX"),
                                   ("KeychainService", "PARALLAX_KEYCHAIN_SERVICE"),
                                   ("ChatReportAddress", "PARALLAX_CHAT_REPORT_ADDRESS"),
                                   ("UnlockProductID", "PARALLAX_UNLOCK_PRODUCT_ID"),
                                   ("SupportEmail", "PARALLAX_SUPPORT_EMAIL"),
                                   ("WebsiteAddress", "PARALLAX_WEBSITE"),
                                   ("PrivacyPageAddress", "PARALLAX_PRIVACY_PAGE")] {
                XCTAssertTrue(body.contains("<key>\(key)</key>\n\t<string>$(\(setting))</string>"),
                              "\(plist) lacks \(key) = $(\(setting))")
            }
        }
        // All three apps show the studio's display name; tvOS used to show its product name.
        for plist in ["ParallaxMacOS/Info.plist", "ParallaxiPad/Info.plist", "ParallaxTVOS/Info.plist"] {
            XCTAssertTrue(try text(plist).contains("<key>CFBundleDisplayName</key>\n\t<string>$(PARALLAX_DISPLAY_NAME)</string>"),
                          "\(plist) lacks the display name")
        }
    }

    func testSharedXcconfig_HasPlaceholdersAndAnOptionalStudioInclude() throws {
        let config = try text("Config/Shared.xcconfig")
        XCTAssertTrue(config.contains("PARALLAX_BUNDLE_ID = org.example.netrek-client"))
        XCTAssertTrue(config.contains("PARALLAX_TEAM_ID =\n"), "no team by default")
        for key in ["PARALLAX_SUPPORT_EMAIL", "PARALLAX_WEBSITE", "PARALLAX_PRIVACY_PAGE"] {
            XCTAssertTrue(config.contains("\(key) =\n"), "no \(key) by default")
        }
        // No team means ad hoc signing; the project names no signing style of its own.
        XCTAssertTrue(config.contains("PARALLAX_CODE_SIGN_STYLE = Manual"))
        XCTAssertTrue(config.contains("PARALLAX_MAC_SIGN_IDENTITY = -"))
        let project = try text("Parallax.xcodeproj/project.pbxproj")
        XCTAssertFalse(project.contains("CODE_SIGN_STYLE = Automatic"))
        XCTAssertFalse(project.contains("= \"Apple Development\""))
        XCTAssertTrue(config.contains("#include? \"../../ParallaxMissions/Config/Studio.xcconfig\""))
        // The include comes last, so the studio's values replace the placeholders.
        let include = try XCTUnwrap(config.range(of: "#include?"))
        let placeholder = try XCTUnwrap(config.range(of: "PARALLAX_BUNDLE_ID ="))
        XCTAssertLessThan(placeholder.lowerBound, include.lowerBound)
    }

    // The scan that the open tree names no studio identity is the export check now (SSS-401):
    // scripts/export/check_export.py reads every file that goes public, tests and docs included, for the
    // terms in ParallaxMissions/export/closed-terms.txt, so this tree holds none of the values itself.
    // The studio's merge check runs it.

    func testTheStoreKitFileAndStudioEntitlementsAreNotInTheOpenTree() throws {
        XCTAssertFalse(FileManager.default.fileExists(atPath: repo.appendingPathComponent("Config/Parallax.storekit").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: repo.appendingPathComponent("PRIVACY").path),
                       "the studio's privacy summary lives in ParallaxMissions")
        for entitlements in ["ParallaxMacOS/Parallax.entitlements", "ParallaxiPad/ParallaxIPad.entitlements",
                             "ParallaxTVOS/ParallaxTVOS.entitlements"] {
            let body = try text(entitlements)
            XCTAssertFalse(body.contains("game-center"), "\(entitlements) holds a studio entitlement")
            XCTAssertFalse(body.contains("ubiquity-kvstore"), "\(entitlements) holds a studio entitlement")
        }
    }
}
