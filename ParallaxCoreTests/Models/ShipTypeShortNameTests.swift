//
//  ShipTypeShortNameTests.swift
//  ParallaxCoreTests
//
//  The Skirmish ship picker uses one-word names so they fit on Apple TV (SSS-243).
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class ShipTypeShortNameTests: XCTestCase {

    func testAssault_ShortNameIsOneWord() {
        XCTAssertEqual(ShipType.assault.shortName, "Assault")
    }

    func testEveryShip_ShortNameIsASingleWord() {
        for ship in SkirmishConfig.ships {
            XCTAssertFalse(ship.shortName.contains(" "), ship.name)
        }
    }

    func testOtherShips_KeepTheirFullName() {
        XCTAssertEqual(ShipType.cruiser.shortName, ShipType.cruiser.name)
        XCTAssertEqual(ShipType.battleship.shortName, ShipType.battleship.name)
    }

    func testAssault_FullNameStaysForSentences() {
        XCTAssertEqual(ShipType.assault.name, "Assault Ship")
    }
}
