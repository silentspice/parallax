//
//  ClassicShipTableTests.swift
//  ParallaxCoreTests
//
//  The classic ship values the Ships guide and the status panel read
//  (SSS-334). They are a fixed table in open code, since online play needs
//  them and the open build has no engine. The drift test holds the table
//  to the engine; it imports the engine, so it moves with the closed code
//  in B4 (or runs where the engine is present).
//

import XCTest
import NetrekProtocol
import NetrekServerLib
@testable import Parallax

final class ClassicShipTableTests: XCTestCase {

    func testTheTable_HasTheSixClassesAndNoBattlecruiser() {
        for ship in ShipClassStats.classes {
            XCTAssertNotNil(ClassicShipValues.of(ship), "\(ship)")
        }
        XCTAssertNil(ClassicShipValues.of(.battlecruiser))
    }

    func testTheCruiser_IsTheClassicCruiser() throws {
        let cruiser = try XCTUnwrap(ClassicShipValues.of(.cruiser))
        XCTAssertEqual(cruiser.maxSpeed, 9)
        XCTAssertEqual(cruiser.maxShield, 100)
        XCTAssertEqual(cruiser.maxDamage, 100)
        XCTAssertEqual(cruiser.maxFuel, 10000)
        XCTAssertEqual(cruiser.maxArmies, 10)
    }

    // MARK: - Drift: the table against the engine

    func testEveryValue_MatchesTheEngine() throws {
        for ship in ShipClassStats.classes {
            let table = try XCTUnwrap(ClassicShipValues.of(ship), "\(ship)")
            let engine = try XCTUnwrap(NetrekServerLib.ShipType(rawValue: ship.rawValue), "\(ship)")
            XCTAssertEqual(table.maxSpeed, engine.maxSpeed, "\(ship) speed")
            XCTAssertEqual(table.maxDamage, engine.maxDamage, "\(ship) hull")
            XCTAssertEqual(table.maxShield, engine.maxShield, "\(ship) shields")
            XCTAssertEqual(table.torpDamage, engine.torpDamage, "\(ship) torpedo")
            XCTAssertEqual(table.laserDamage, engine.laserDamage, "\(ship) laser")
            XCTAssertEqual(table.maxArmies, engine.maxArmies, "\(ship) armies")
            XCTAssertEqual(table.maxFuel, engine.maxFuel, "\(ship) fuel")
            XCTAssertEqual(table.maxWeaponTemp, engine.maxWeaponTemp, "\(ship) weapons heat")
            XCTAssertEqual(table.maxEngineTemp, engine.maxEngineTemp, "\(ship) engine heat")
        }
    }
}
