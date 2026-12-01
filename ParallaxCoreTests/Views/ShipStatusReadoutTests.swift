//
//  ShipStatusReadoutTests.swift
//  ParallaxCoreTests
//
//  The status panel's numbers (SSS-273, SSS-274): the armies you can carry
//  follow the engine's rule, the pips have three states, kills show one
//  decimal, fuel and speed read plainly, and every class's limits are the
//  engine's when the server sent none.
//

import XCTest
import NetrekServerLib
import NetrekProtocol
@testable import Parallax

@MainActor
final class ShipStatusReadoutTests: XCTestCase {

    private typealias Readout = ShipStatusReadout
    private typealias EngineShip = NetrekServerLib.ShipType

    // MARK: - Two panels

    func testSections_SplitEveryRowOnceBetweenConditionAndFlight() {
        for row in StatusRow.allCases {
            XCTAssertTrue(StatusPanelSection.all.shows(row), "\(row)")
            let inCondition = StatusPanelSection.condition.shows(row)
            let inFlight = StatusPanelSection.flight.shows(row)
            XCTAssertNotEqual(inCondition, inFlight, "\(row) must be in exactly one of the two panels")
        }
        XCTAssertEqual(StatusRow.allCases.filter(StatusPanelSection.condition.shows), [.shields, .hull, .fuel])
    }

    // MARK: - Armies you can carry

    func testArmyCapacity_IsTwoPerKill() {
        XCTAssertEqual(Readout.armyCapacity(kills: 0, assault: false, classLimit: 10), 0)
        XCTAssertEqual(Readout.armyCapacity(kills: 1, assault: false, classLimit: 10), 2)
        XCTAssertEqual(Readout.armyCapacity(kills: 1.4, assault: false, classLimit: 10), 2)
        XCTAssertEqual(Readout.armyCapacity(kills: 1.5, assault: false, classLimit: 10), 3)
    }

    func testArmyCapacity_IsThreePerKill_InAnAssault() {
        XCTAssertEqual(Readout.armyCapacity(kills: 1, assault: true, classLimit: 20), 3)
        XCTAssertEqual(Readout.armyCapacity(kills: 2.5, assault: true, classLimit: 20), 7)
    }

    func testArmyCapacity_StopsAtTheShipsLimit() {
        XCTAssertEqual(Readout.armyCapacity(kills: 9, assault: false, classLimit: 6), 6)
        XCTAssertEqual(Readout.armyCapacity(kills: 9, assault: true, classLimit: 20), 20)
        XCTAssertEqual(Readout.armyCapacity(kills: 2, assault: false, classLimit: nil), 4)
    }

    func testArmyCapacity_MatchesTheEngine_ForEveryClass() {
        for engineShip in EngineShip.allCases {
            for hundredths in stride(from: 0, through: 1500, by: 7) {
                let kills = Double(hundredths) / 100
                let expected = engineShip == .assault
                    ? min(Int(3.0 * kills), engineShip.maxArmies)
                    : min(Int(2.0 * kills), engineShip.maxArmies)
                XCTAssertEqual(Readout.armyCapacity(kills: kills, assault: engineShip == .assault,
                                                    classLimit: engineShip.maxArmies),
                               expected, "\(engineShip) at \(kills) kills")
            }
        }
    }

    func testPlanetActions_UseTheSameRule() {
        XCTAssertEqual(PlanetActions.armyCapacity(kills: 2, assault: true, classLimit: 20),
                       Readout.armyCapacity(kills: 2, assault: true, classLimit: 20))
    }

    // MARK: - Pips

    func testPips_FilledThenHollowThenDim() {
        XCTAssertEqual(Readout.pips(armies: 1, capacity: 3, shipMax: 6),
                       [.carried, .room, .room, .locked, .locked, .locked])
    }

    func testPips_NoKills_AllLocked() {
        XCTAssertEqual(Readout.pips(armies: 0, capacity: 0, shipMax: 2), [.locked, .locked])
    }

    func testPips_ArmiesBeyondCapacity_StillShowAsCarried() {
        XCTAssertEqual(Readout.pips(armies: 2, capacity: 0, shipMax: 3), [.carried, .carried, .locked])
    }

    func testPips_FullShip() {
        XCTAssertEqual(Readout.pips(armies: 6, capacity: 6, shipMax: 6), Array(repeating: .carried, count: 6))
    }

    func testArmiesText_IsCarriedOverCanCarryNow() {
        XCTAssertEqual(Readout.armiesText(armies: 3, capacity: 8), "3 / 8")
        XCTAssertEqual(Readout.armiesText(armies: 0, capacity: 0), "0 / 0")
        // Never says you carry more than you may.
        XCTAssertEqual(Readout.armiesText(armies: 2, capacity: 0), "2 / 2")
    }

    func testArmiesAccessibility_SaysWhatIsLocked() {
        XCTAssertEqual(Readout.armiesAccessibility(armies: 1, capacity: 2, shipMax: 6),
                       "1 army on board, room for 2 now, the ship holds 6, more kills unlock the rest")
        XCTAssertEqual(Readout.armiesAccessibility(armies: 6, capacity: 6, shipMax: 6),
                       "6 armies on board, the ship holds 6")
    }

    // MARK: - Kills

    func testKills_OneDecimal() {
        XCTAssertEqual(Readout.killsText(0), "0.0")
        XCTAssertEqual(Readout.killsText(1.4), "1.4")
        XCTAssertEqual(Readout.killsText(12.5), "12.5")
        XCTAssertEqual(Readout.killsText(3), "3.0")
    }

    func testKills_RoundDown_SoAKillIsNeverShownEarly() {
        XCTAssertEqual(Readout.killsText(0.99), "0.9")
        XCTAssertEqual(Readout.killsText(2.37), "2.3")
    }

    func testKills_FromTheWire_InHundredths() {
        // SP_KILLS carries hundredths; float noise must not cost a tenth.
        for hundredths in [10, 30, 70, 140, 230, 290, 1010] {
            let kills = Double(hundredths) / 100.0
            XCTAssertEqual(Readout.killsText(kills), "\(hundredths / 100).\((hundredths / 10) % 10)")
        }
    }

    // MARK: - Fuel and speed

    func testFuelText_IsTheRawValue() {
        XCTAssertEqual(Readout.fuelText(14000), "14000")
        XCTAssertEqual(Readout.fuelText(-5), "0")
    }

    func testFuelAccessibility() {
        XCTAssertEqual(Readout.fuelAccessibility(fuel: 9800, maxFuel: 14000), "70%, 9800 of 14000")
    }

    func testSpeedText() {
        XCTAssertEqual(Readout.speedText(speed: 6, maxSpeed: 9), "Warp 6 / 9")
        XCTAssertEqual(Readout.speedText(speed: 0, maxSpeed: 2), "Warp 0 / 2")
        XCTAssertEqual(Readout.speedAccessibility(speed: 6, maxSpeed: 9), "Speed warp 6 of 9")
    }

    func testPercentAndFraction_Clamp() {
        XCTAssertEqual(Readout.percent(500, of: 1000), "50%")
        XCTAssertEqual(Readout.percent(1200, of: 1000), "100%")
        XCTAssertEqual(Readout.percent(5, of: 0), "0%")
        XCTAssertEqual(Readout.fraction(15000, of: 14000), 1)
        XCTAssertEqual(Readout.fraction(7000, of: 14000), 0.5, accuracy: 1e-9)
        XCTAssertEqual(Readout.fraction(1, of: 0), 0)
    }

    // MARK: - Ship limits

    func testLimits_WithoutServerInfo_AreTheEnginesForEveryClass() throws {
        for ship in ShipClassStats.classes {
            let engine = try XCTUnwrap(EngineShip(rawValue: ship.rawValue))
            let limits = ShipLimits.of(ship, serverInfo: nil)
            XCTAssertEqual(limits.maxFuel, engine.maxFuel, "\(ship) fuel")
            XCTAssertEqual(limits.maxSpeed, Int(engine.maxSpeed), "\(ship) speed")
            XCTAssertEqual(limits.maxShield, Int(engine.maxShield), "\(ship) shields")
            XCTAssertEqual(limits.maxDamage, Int(engine.maxDamage), "\(ship) hull")
            XCTAssertEqual(limits.maxArmies, engine.maxArmies, "\(ship) armies")
        }
    }

    func testLimits_Battleship_Has14000Fuel() {
        let limits = ShipLimits.of(.battleship, serverInfo: nil)
        XCTAssertEqual(limits.maxFuel, 14000)
        XCTAssertEqual(limits.maxSpeed, 8)
        XCTAssertEqual(limits.maxArmies, 6)
    }

    func testLimits_Starbase() {
        let limits = ShipLimits.of(.starbase, serverInfo: nil)
        XCTAssertEqual(limits.maxFuel, 60000)
        XCTAssertEqual(limits.maxSpeed, 2)
        XCTAssertEqual(limits.maxArmies, 25)
    }

    func testLimits_PreferTheServersShipCap() {
        let info = ShipInfo(shipType: .battleship, torpSpeed: 12, phaserRange: 6000, maxSpeed: 7,
                            maxFuel: 12000, maxShield: 120, maxDamage: 140, maxWpnTmp: 900,
                            maxEngTmp: 1100, width: 20, height: 20, maxArmies: 5)
        XCTAssertEqual(ShipLimits.of(.battleship, serverInfo: info),
                       ShipLimits(maxShield: 120, maxDamage: 140, maxFuel: 12000, maxSpeed: 7,
                                  maxArmies: 5, maxWeaponsTemp: 900, maxEngineTemp: 1100))
    }

    func testLimits_Battlecruiser_FallsBackToACruisersValues() {
        XCTAssertEqual(ShipLimits.of(.battlecruiser, serverInfo: nil), .fallback)
    }

    func testHeatLimit_IsTheEnginesOverheatPoint() throws {
        let limits = try XCTUnwrap(ShipClassStats.engineLimits(.cruiser))
        XCTAssertEqual(limits.maxWeaponsTemp, 1000)
        XCTAssertEqual(limits.maxEngineTemp, 1000)
        XCTAssertEqual(ShipClassStats.engineLimits(.starbase)?.maxWeaponsTemp, 1300)
        XCTAssertEqual(ShipClassStats.engineLimits(.assault)?.maxEngineTemp, 1200)
    }
}
