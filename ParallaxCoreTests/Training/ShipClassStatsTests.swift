//
//  ShipClassStatsTests.swift
//  ParallaxCoreTests
//
//  The ship cards (SSS-271) show the engine's numbers, never typed-in ones,
//  as bars relative to the best class; and the briefing's New ship card
//  shows once per class.
//

import XCTest
import NetrekServerLib
import NetrekProtocol
@testable import Parallax

@MainActor
final class ShipClassStatsTests: XCTestCase {

    private typealias EngineShip = NetrekServerLib.ShipType

    // MARK: - Engine values

    func testEveryShownStat_IsTheEnginesValue() throws {
        for ship in ShipClassStats.classes {
            let stats = try XCTUnwrap(ShipClassStats(ship), "\(ship)")
            let engine = try XCTUnwrap(EngineShip(rawValue: ship.rawValue), "\(ship)")
            XCTAssertEqual(stats.speed, engine.maxSpeed, "\(ship) speed")
            XCTAssertEqual(stats.hull, engine.maxDamage, "\(ship) hull")
            XCTAssertEqual(stats.shields, engine.maxShield, "\(ship) shields")
            XCTAssertEqual(stats.torpedoDamage, engine.torpDamage, "\(ship) torpedo")
            XCTAssertEqual(stats.phaserDamage, engine.laserDamage, "\(ship) phaser")
            XCTAssertEqual(stats.armies, engine.maxArmies, "\(ship) armies")
        }
    }

    func testTheSixClasses_MatchTheEngine_WithoutTheBattlecruiser() {
        XCTAssertEqual(ShipClassStats.classes.map(\.rawValue), EngineShip.allCases.map(\.rawValue))
        XCTAssertEqual(ShipClassStats.all.count, 6)
        XCTAssertNil(ShipClassStats(.battlecruiser))
    }

    func testValueText_SaysTheRealNumber() throws {
        let cruiser = try XCTUnwrap(ShipClassStats(.cruiser))
        let engine = EngineShip.cruiser
        XCTAssertEqual(cruiser.valueText(.speed), "Top speed \(Int(engine.maxSpeed))")
        XCTAssertEqual(cruiser.valueText(.hull), "Takes \(Int(engine.maxDamage)) damage")
        XCTAssertEqual(cruiser.valueText(.armies), "Carries \(engine.maxArmies) armies")
        XCTAssertEqual(cruiser.valueText(.firepower),
                       "Torpedo hit \(Int(engine.torpDamage)), laser hit \(Int(engine.laserDamage))")
    }

    // MARK: - Bars

    func testEachBar_IsTheClassValueOverTheBestClass() throws {
        let all = ShipClassStats.all
        let maxSpeed = try XCTUnwrap(all.map(\.speed).max())
        let maxHull = try XCTUnwrap(all.map(\.hull).max())
        let maxShields = try XCTUnwrap(all.map(\.shields).max())
        let maxArmies = Double(try XCTUnwrap(all.map(\.armies).max()))
        for stats in all {
            XCTAssertEqual(stats.fraction(.speed), stats.speed / maxSpeed, accuracy: 1e-9)
            XCTAssertEqual(stats.fraction(.hull), stats.hull / maxHull, accuracy: 1e-9)
            XCTAssertEqual(stats.fraction(.shields), stats.shields / maxShields, accuracy: 1e-9)
            XCTAssertEqual(stats.fraction(.armies), Double(stats.armies) / maxArmies, accuracy: 1e-9)
        }
    }

    func testEveryBar_IsFullForTheBestClass_AndNeverEmpty() {
        for stat in ShipStat.allCases {
            let fractions = ShipClassStats.all.map { $0.fraction(stat) }
            XCTAssertEqual(fractions.max() ?? 0, 1, accuracy: 1e-9, "\(stat)")
            for fraction in fractions {
                XCTAssertGreaterThan(fraction, 0, "\(stat)")
                XCTAssertLessThanOrEqual(fraction, 1, "\(stat)")
            }
        }
    }

    func testFirepower_AveragesTorpedoAndPhaser() throws {
        let all = ShipClassStats.all
        let maxTorpedo = try XCTUnwrap(all.map(\.torpedoDamage).max())
        let maxPhaser = try XCTUnwrap(all.map(\.phaserDamage).max())
        let scores = all.map { ($0.torpedoDamage / maxTorpedo + $0.phaserDamage / maxPhaser) / 2 }
        let best = try XCTUnwrap(scores.max())
        for (stats, score) in zip(all, scores) {
            XCTAssertEqual(stats.fraction(.firepower), score / best, accuracy: 1e-9, "\(stats.ship)")
        }
    }

    func testTheRoleLines_MatchTheNumbers() throws {
        // The claims the cards make in words.
        let all = ShipClassStats.all
        func stats(_ ship: NetrekProtocol.ShipType) throws -> ShipClassStats { try XCTUnwrap(ShipClassStats(ship)) }
        XCTAssertEqual(all.max { $0.speed < $1.speed }?.ship, .scout)           // the fastest
        XCTAssertEqual(all.min { $0.hull < $1.hull }?.ship, .scout)             // easiest to destroy
        XCTAssertEqual(all.min { $0.speed < $1.speed }?.ship, .starbase)        // slow and the toughest
        XCTAssertEqual(all.max { $0.hull < $1.hull }?.ship, .starbase)
        XCTAssertEqual(all.max { $0.shields < $1.shields }?.ship, .starbase)
        XCTAssertEqual(all.max { $0.armies < $1.armies }?.ship, .starbase)
        XCTAssertEqual(all.max { $0.fraction(.firepower) < $1.fraction(.firepower) }?.ship, .battleship)
        XCTAssertEqual(try stats(.scout).armies, 2)
        XCTAssertEqual(try stats(.destroyer).armies, 5)
        XCTAssertEqual(try stats(.cruiser).armies, 10)
        XCTAssertEqual(try stats(.assault).armies, 20)
        // Second only to the Starbase: Battleship shields, Assault hull and armies.
        let notStarbase = all.filter { $0.ship != .starbase }
        XCTAssertEqual(notStarbase.max { $0.shields < $1.shields }?.ship, .battleship)
        XCTAssertEqual(notStarbase.max { $0.hull < $1.hull }?.ship, .assault)
        XCTAssertEqual(notStarbase.max { $0.armies < $1.armies }?.ship, .assault)
    }

    // MARK: - Introductions

    private func freshDefaults() -> UserDefaults {
        let name = "ShipIntroductionsTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    func testAClass_IsNewTheFirstTime_ThenNot() {
        let store = ShipIntroductions(defaults: freshDefaults())
        XCTAssertTrue(store.isNew(.destroyer))
        XCTAssertTrue(store.markIntroduced(.destroyer))
        XCTAssertFalse(store.isNew(.destroyer))
        XCTAssertFalse(store.markIntroduced(.destroyer))
        XCTAssertTrue(store.isNew(.cruiser), "other classes stay new")
    }

    func testIntroductions_Persist() {
        let defaults = freshDefaults()
        ShipIntroductions(defaults: defaults).markIntroduced(.assault)
        XCTAssertFalse(ShipIntroductions(defaults: defaults).isNew(.assault))
    }

    func testReset_MakesEveryClassNewAgain() {
        let store = ShipIntroductions(defaults: freshDefaults())
        store.markIntroduced(.scout)
        store.markIntroduced(.starbase)
        store.reset()
        XCTAssertTrue(store.isNew(.scout))
        XCTAssertTrue(store.isNew(.starbase))
        XCTAssertTrue(store.markIntroduced(.scout))
    }
}
