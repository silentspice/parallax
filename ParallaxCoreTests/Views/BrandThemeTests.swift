//
//  BrandThemeTests.swift
//  ParallaxCoreTests
//
//  The colour values and the wordmark are the studio build's (SSS-399). The open build has
//  the token names with neutral values and a plain title. Which values the studio uses are
//  held in ParallaxMissionsAppTests (StudioBrandTests, in ParallaxMissions/AppTests), because the open tree names none.
//

import XCTest
import SwiftUI
import NetrekProtocol
import SinglePlayerAPI
@testable import Parallax

@MainActor
final class BrandThemeTests: XCTestCase {
    func testTheTokensTakeTheirValuesFromTheTheme() {
        let theme = BrandTheme.current
        XCTAssertEqual(BrandColors.Hex.navy, theme.navy)
        XCTAssertEqual(BrandColors.Hex.navyDeep, theme.navyDeep)
        XCTAssertEqual(BrandColors.Hex.cyan, theme.cyan)
        XCTAssertEqual(BrandColors.Hex.white, theme.white)
        XCTAssertEqual(BrandColors.Hex.gold, theme.gold)
        XCTAssertEqual(BrandColors.Hex.orange, theme.orange)
        XCTAssertEqual(BrandColors.Hex.red, theme.red)
        XCTAssertEqual(BrandColors.Hex.bronze, theme.bronze)
        XCTAssertEqual(BrandColors.Hex.silver, theme.silver)
        XCTAssertEqual(BrandColors.Hex.violet, theme.violet)
        XCTAssertEqual(BrandColors.Hex.goldHighlight, theme.goldHighlight)
        XCTAssertEqual(BrandColors.Hex.goldDeep, theme.goldDeep)
        XCTAssertEqual(BrandColors.cyan, Color(hex: theme.cyan))
        XCTAssertEqual(BrandColors.hull, Color(hex: theme.hull))
        XCTAssertEqual(BrandColors.stripe, Color(hex: theme.stripe))
    }

    func testTheDifficultyLadderFollowsTheTheme() {
        let theme = BrandTheme.current
        XCTAssertEqual(MissionDifficulty.beginner.metalHex, theme.bronze)
        XCTAssertEqual(MissionDifficulty.intermediate.metalHex, theme.silver)
        XCTAssertEqual(MissionDifficulty.advanced.metalHex, theme.gold)
        XCTAssertEqual(MissionDifficulty.expert.metalHex, theme.violet)
    }

    func testTheNeutralPaletteHasEveryTokenAndTheLadderMetalsDiffer() {
        let neutral = BrandPalette.neutral
        let metals = [neutral.bronze, neutral.silver, neutral.gold, neutral.violet]
        XCTAssertEqual(Set(metals).count, 4, "each ladder tier keeps its own colour")
        XCTAssertNotEqual(neutral.navy, neutral.navyDeep)
        XCTAssertNotEqual(neutral.goldHighlight, neutral.gold, "the star's light edge differs from its body")
        XCTAssertNotEqual(neutral.goldDeep, neutral.gold, "and so does its dark edge")
        XCTAssertNotEqual(neutral.cyan, neutral.white)
    }

    func testRGBFromHexReadsRedGreenBlue() {
        let rgb = BrandRGB(hex: 0x2A7FD0)
        XCTAssertEqual(rgb.red, Double(0x2A) / 255)
        XCTAssertEqual(rgb.green, Double(0x7F) / 255)
        XCTAssertEqual(rgb.blue, Double(0xD0) / 255)
    }

    // MARK: - The title

    func testWithNoWordmark_TheTitleIsPlainAndNamesTheApp() {
        let content = AppTitleContent.resolve(provider: NoSinglePlayerProvider(), name: "Netrek Client", still: false, showsTagline: true)
        guard case .plain(let text) = content else { return XCTFail("expected the plain title") }
        XCTAssertEqual(text, "Netrek Client")
    }

    func testWithAWordmark_TheStudiosIsUsed() {
        let content = AppTitleContent.resolve(provider: WordmarkProvider(), name: "Netrek Client", still: true, showsTagline: false)
        guard case .studio = content else { return XCTFail("expected the provider's wordmark") }
    }

    func testTheWordmarkIsAskedForWithTheOpenLogoShip() {
        let provider = WordmarkProvider()
        _ = AppTitleContent.resolve(provider: provider, name: "x", still: true, showsTagline: false)
        XCTAssertEqual(provider.asked?.aspectRatio, ParallaxShip.aspectRatio)
        XCTAssertEqual(provider.asked?.still, true)
        XCTAssertEqual(provider.asked?.showsTagline, false)
    }

    @MainActor
    private final class WordmarkProvider: SinglePlayerProvider {
        var asked: (aspectRatio: CGFloat, still: Bool, showsTagline: Bool)?
        var missions: [ClientMission] { [] }
        var offersSkirmish: Bool { false }
        func skirmishMission(_ config: SkirmishConfig) -> ClientMission? { nil }
        func brandWordmark(ship: BrandShip, still: Bool, showsTagline: Bool) -> AnyView? {
            asked = (ship.aspectRatio, still, showsTagline)
            return AnyView(Text("studio"))
        }
        func startGame(_ request: GameRequest, connection: any NetworkDelegateExtended, events: MissionEvents) -> (any LocalGameSession)? { nil }
    }
}
