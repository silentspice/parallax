//
//  HowToPlayTextTests.swift
//  ParallaxCoreTests
//
//  How To Play is the guide to the game on every platform. These tests keep
//  its sections, links and rows sound, keep the controls out of it (they
//  live on the Controls screen), and check the Mac no longer ships the old
//  Help book it replaced.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class HowToPlayTextTests: XCTestCase {

    private var sections: [GuideSection] { HowToPlayText.sections }
    private var rows: [HowToPlayRow] { HowToPlayText.groups.flatMap(\.rows) }

    // MARK: - Sections and rows

    func testSectionIDs_AreUnique() {
        let ids = rows.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertFalse(ids.isEmpty)
    }

    func testEveryGroup_HasATitleAndRows() {
        for group in HowToPlayText.groups {
            XCTAssertFalse(group.title.isEmpty, group.id)
            XCTAssertFalse(group.rows.isEmpty, group.id)
        }
    }

    func testTheGuide_CoversTheGame() {
        let ids = sections.map(\.id)
        for expected in ["goal", "armies", "planets", "map", "name", "robots", "chat", "manners", "learn"] {
            XCTAssertTrue(ids.contains(expected), expected)
        }
        XCTAssertEqual(HowToPlayText.firstOpen, "goal")
        XCTAssertNotNil(HowToPlayText.section("goal"))
        XCTAssertNil(HowToPlayText.section("ships"), "Ships is a row to another screen, not a section")
    }

    func testEverySection_HasASummaryAndBody() {
        for section in sections {
            XCTAssertFalse(section.summary.isEmpty, section.id)
            XCTAssertFalse(section.body.isEmpty, section.id)
            XCTAssertFalse(section.title.isEmpty, section.id)
        }
    }

    func testTheShipsAndControlsRows_OpenTheirScreens() {
        XCTAssertEqual(HowToPlayText.screenRow("ships")?.screen, .ships)
        XCTAssertEqual(HowToPlayText.screenRow("controls")?.screen, .controls)
        XCTAssertEqual(HowToPlayText.screenRow("credits")?.screen, .credits)
        XCTAssertNil(HowToPlayText.screenRow("goal"))
    }

    func testTheShipsRow_SitsWithTheGameAndControlsAfterIt() throws {
        let ids = rows.map(\.id)
        let map = try XCTUnwrap(ids.firstIndex(of: "map"))
        let ships = try XCTUnwrap(ids.firstIndex(of: "ships"))
        let online = try XCTUnwrap(ids.firstIndex(of: "name"))
        let controls = try XCTUnwrap(ids.firstIndex(of: "controls"))
        XCTAssertLessThan(map, ships)
        XCTAssertLessThan(ships, online)
        XCTAssertLessThan(online, controls)
    }

    // MARK: - Links

    func testEveryInScreenLink_OpensASectionThatExists() {
        let link = /\]\(parallax-howtoplay:\/\/([^)]+)\)/
        for section in sections {
            for match in section.body.matches(of: link) {
                let target = String(match.output.1)
                XCTAssertNotNil(HowToPlayText.section(target), "\(section.id) -> \(target)")
                XCTAssertEqual(HowToPlayText.sectionID(for: URL(string: "parallax-howtoplay://\(target)")!), target)
            }
        }
    }

    func testEveryWebLink_IsAWholeTaggedURL() {
        let link = /\]\(([^)]+)\)/
        var webLinks = 0
        for section in sections {
            for match in section.body.matches(of: link) {
                let target = String(match.output.1)
                guard !target.hasPrefix("parallax-howtoplay:") else { continue }
                XCTAssertTrue(target.hasPrefix("https://"), "\(section.id): \(target)")
                XCTAssertNotNil(URL(string: target), target)
                XCTAssertTrue(target.contains("utm_source=parallax-app"), "\(section.id): \(target)")
                XCTAssertTrue(target.contains("utm_medium=how-to-play"), "\(section.id): \(target)")
                webLinks += 1
            }
        }
        XCTAssertGreaterThanOrEqual(webLinks, 1)
    }

    func testLearnMore_PointsAtNetrekOrg() {
        let learn = HowToPlayText.section("learn")?.body ?? ""
        XCTAssertTrue(learn.contains("https://www.netrek.org/?utm_source=parallax-app&utm_medium=how-to-play"))
    }

    func testOnAppleTV_LinksReadAsWordsAndAddress() {
        let learn = HowToPlayText.section("learn")?.body ?? ""
        let plain = GuideText.plain(learn, showAddresses: true)
        XCTAssertFalse(plain.contains("]("))
        XCTAssertFalse(plain.contains("utm_"))
        XCTAssertTrue(plain.contains("netrek.org"))
        // A section link reads as its words alone.
        XCTAssertEqual(GuideText.plain("see [armies](parallax-howtoplay://armies) first", showAddresses: true),
                       "see armies first")
    }

    func testWebLinks_AreNotOurInScreenLinks() {
        XCTAssertNil(HowToPlayText.sectionID(for: URL(string: "https://www.netrek.org/")!))
        XCTAssertNil(HowToPlayText.sectionID(for: URL(string: "parallax-credits://parallax")!))
    }

    // MARK: - Wording

    func testProse_HasNoEmDashesOrDoubleSpaces() {
        for section in sections {
            for text in [section.title, section.summary, section.body] {
                XCTAssertFalse(text.contains("—"), section.id)
                XCTAssertFalse(text.contains("  "), section.id)
                XCTAssertFalse(text.contains("phaser"), section.id)
                XCTAssertFalse(text.lowercased().contains("clever"), section.id)
                XCTAssertFalse(text.lowercased().contains("elided"), section.id)
            }
        }
        XCTAssertFalse(HowToPlayText.intro.contains("—"))
    }

    func testTheGuide_ListsNoControls() {
        // Controls live on the Controls screen alone, so they can't go stale here.
        let forbidden = ["Left stick", "left stick", "Right stick", "right stick", "A fires", "B fires",
                         "shoulder", "D-pad", "trigger", "Pinch", "Command-", "Cmd-", "key ", "Tap the"]
        let everything = (sections.map(\.body) + sections.map(\.summary) + [HowToPlayText.intro]).joined(separator: "\n")
        for word in forbidden {
            XCTAssertFalse(everything.contains(word), word)
        }
    }

    func testTheMapSection_ReadsForEachPlatform() {
        for platform in ControlsPlatform.allCases {
            let body = HowToPlayText.mapBody(for: platform)
            XCTAssertTrue(body.contains("more than 4 armies"), "\(platform)")
            XCTAssertTrue(body.contains("??"), "\(platform)")
        }
        // iPad and Apple TV ring the map with markers; the Mac has the galaxy window.
        XCTAssertTrue(HowToPlayText.mapBody(for: .iPad).contains("2 or more kills"))
        XCTAssertTrue(HowToPlayText.mapBody(for: .tv).contains("2 or more kills"))
        XCTAssertTrue(HowToPlayText.mapBody(for: .mac).contains("galaxy"))
    }

    /// The Mac galactic map draws markers and ship dots (SSS-313).
    func testTheMacMapSection_DescribesMarkersAndShipDots() {
        let body = HowToPlayText.mapBody(for: .mac)
        XCTAssertTrue(body.contains("marker in its owner's color"))
        XCTAssertTrue(body.contains("hollow gray"))
        XCTAssertTrue(body.contains("a dot with its team letter and slot"))
        XCTAssertTrue(body.contains("Only ships in play"))
        XCTAssertFalse(body.contains("\u{2014}"), "No em dashes in player-facing text")
    }

    func testTheGameFacts_MatchTheEngine() {
        let armies = HowToPlayText.section("armies")?.body ?? ""
        // Player.armiesPerKill and ShipType.maxArmies in NetrekServerLib.
        XCTAssertTrue(armies.contains("2 armies"))
        XCTAssertTrue(armies.contains("Assault ship carries 3"))
        XCTAssertTrue(armies.contains("Scout holds 2, a Destroyer 5, a Battleship 6, a Cruiser 10 and an Assault 20"))
        let goal = HowToPlayText.section("goal")?.body ?? ""
        XCTAssertTrue(goal.contains("40 planets"))
        let planets = HowToPlayText.section("planets")?.body ?? ""
        XCTAssertTrue(planets.contains("twice as fast"))
    }

    // MARK: - Back from the screens it opens

    @MainActor
    func testShipsAndControls_ReturnToWhereTheyOpenedFrom() {
        let manager = GameStateManager()
        XCTAssertEqual(manager.guideReturnScreen, .noServerSelected)

        manager.gameScreen = .howToPlay
        manager.gameScreen = .ships
        XCTAssertEqual(manager.guideReturnScreen, .howToPlay)

        manager.gameScreen = .howToPlay
        manager.gameScreen = .controls
        XCTAssertEqual(manager.guideReturnScreen, .howToPlay)

        manager.gameScreen = .noServerSelected
        manager.gameScreen = .controls
        XCTAssertEqual(manager.guideReturnScreen, .noServerSelected)

        manager.gameScreen = .noServerSelected
        manager.gameScreen = .ships
        XCTAssertEqual(manager.guideReturnScreen, .noServerSelected)
    }

    // MARK: - The Mac Help book is gone

    private var repoRoot: URL {
        // ParallaxCoreTests/Views/HowToPlayTextTests.swift -> the repo
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    func testMacInfoPlist_NamesNoHelpBook() throws {
        let data = try Data(contentsOf: repoRoot.appendingPathComponent("ParallaxMacOS/Info.plist"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertNil(plist["CFBundleHelpBookFolder"])
        XCTAssertNil(plist["CFBundleHelpBookName"])
    }

    func testMacTarget_CarriesNoHelpBook() throws {
        let helpBook = repoRoot.appendingPathComponent("ParallaxMacOS/Resources/Netrek.help")
        XCTAssertFalse(FileManager.default.fileExists(atPath: helpBook.path))
        let project = try String(contentsOf: repoRoot.appendingPathComponent("Parallax.xcodeproj/project.pbxproj"), encoding: .utf8)
        XCTAssertFalse(project.contains("Netrek.help"))
        // One HowToPlayView.swift, the shared one; the old iPad file is gone.
        let fileReferences = project.components(separatedBy: "HowToPlayView.swift */ = {isa = PBXFileReference").count - 1
        XCTAssertEqual(fileReferences, 1)
    }
}
