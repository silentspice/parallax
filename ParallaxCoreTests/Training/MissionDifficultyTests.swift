//
//  MissionDifficultyTests.swift
//  ParallaxCoreTests
//
//  Tests for MissionDifficulty enum.
//

import XCTest
import SwiftUI
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class MissionDifficultyTests: XCTestCase {

    func testRawValues() {
        XCTAssertEqual(MissionDifficulty.beginner.rawValue, "Beginner")
        XCTAssertEqual(MissionDifficulty.intermediate.rawValue, "Intermediate")
        XCTAssertEqual(MissionDifficulty.advanced.rawValue, "Advanced")
        XCTAssertEqual(MissionDifficulty.expert.rawValue, "Expert")
    }

    func testAllCases_HasFourEntries() {
        XCTAssertEqual(MissionDifficulty.allCases.count, 4)
    }

    func testCodable_RoundTrip() {
        for difficulty in MissionDifficulty.allCases {
            let data = try! JSONEncoder().encode(difficulty)
            let decoded = try! JSONDecoder().decode(MissionDifficulty.self, from: data)
            XCTAssertEqual(decoded, difficulty)
        }
    }

    func testInitFromRawValue() {
        XCTAssertEqual(MissionDifficulty(rawValue: "Beginner"), .beginner)
        XCTAssertEqual(MissionDifficulty(rawValue: "Advanced"), .advanced)
        XCTAssertNil(MissionDifficulty(rawValue: "invalid"),
                     "Invalid raw value should return nil")
    }

    // MARK: - Ladder metals (SSS-251)

    /// Which metal is which value is the theme's (BrandThemeTests, and StudioBrandTests for the studio's).
    func testEachTier_IsItsLadderMetal() {
        XCTAssertEqual(MissionDifficulty.beginner.metalHex, BrandColors.Hex.bronze, "bronze")
        XCTAssertEqual(MissionDifficulty.intermediate.metalHex, BrandColors.Hex.silver, "silver")
        XCTAssertEqual(MissionDifficulty.advanced.metalHex, BrandColors.Hex.gold, "gold")
        XCTAssertEqual(MissionDifficulty.expert.metalHex, BrandColors.Hex.violet, "violet")
    }

    func testAdvanced_IsTheHonoursGold() {
        XCTAssertEqual(MissionDifficulty.advanced.metalHex, BrandColors.Hex.gold)
    }

    func testEveryTier_HasItsOwnColour() {
        let metals = Set(MissionDifficulty.allCases.map(\.metalHex))
        XCTAssertEqual(metals.count, MissionDifficulty.allCases.count)
    }

    func testTheColour_IsBuiltFromTheMetal() {
        for difficulty in MissionDifficulty.allCases {
            XCTAssertEqual(difficulty.color, Color(hex: difficulty.metalHex))
        }
    }

    func testHexColour_ReadsRedGreenBlue() throws {
        #if os(macOS)
        let color = try XCTUnwrap(NSColor(Color(hex: 0x2A7FD0)).usingColorSpace(.sRGB))
        XCTAssertEqual(color.redComponent, 0x2A / 255, accuracy: 0.001)
        XCTAssertEqual(color.greenComponent, 0x7F / 255, accuracy: 0.001)
        XCTAssertEqual(color.blueComponent, 0xD0 / 255, accuracy: 0.001)
        #endif
    }

    // MARK: - Skirmish uses the same names (SSS-245)

    func testSkirmishNames_AreTheMissionNames() {
        for difficulty in MissionDifficulty.allCases {
            XCTAssertEqual(MissionDifficulty(skirmishName: difficulty.rawValue), difficulty)
        }
    }

    func testOldSkirmishNames_StillRead() {
        XCTAssertEqual(MissionDifficulty(skirmishName: "Easy"), .beginner)
        XCTAssertEqual(MissionDifficulty(skirmishName: "Medium"), .intermediate)
        XCTAssertEqual(MissionDifficulty(skirmishName: "Hard"), .advanced)
        XCTAssertEqual(MissionDifficulty(skirmishName: "Ace"), .expert)
        XCTAssertNil(MissionDifficulty(skirmishName: "Impossible"))
    }
}
