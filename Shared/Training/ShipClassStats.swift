//
//  ShipClassStats.swift
//  Parallax
//
//  The numbers behind the ship cards (SSS-271) and the status panel's
//  limits, from the classic ship table below. The open build has no
//  engine, so the table lives here; ClassicShipTableTests holds it to the
//  engine so it can never drift from how the ships really fly (SSS-334).
//
//  Bars are relative: each stat is shown as a share of the best class's
//  value, so the strongest class fills its bar.
//

import Foundation
import NetrekProtocol

/// The five things a ship card shows, in order.
enum ShipStat: CaseIterable {
    case speed
    case hull
    case shields
    case firepower
    case armies

    var title: String {
        switch self {
        case .speed: return "Speed"
        case .hull: return "Hull"
        case .shields: return "Shields"
        case .firepower: return "Firepower"
        case .armies: return "Armies"
        }
    }
}

/// The classic values of one ship class, as the engine has them
/// (NetrekServerLib ShipType). The Battlecruiser is left out, as the
/// engine leaves it out.
struct ClassicShipValues: Equatable, Sendable {
    let maxSpeed: Double
    let maxDamage: Double
    let maxShield: Double
    let torpDamage: Double
    let laserDamage: Double
    let maxArmies: Int
    let maxFuel: Int
    let maxWeaponTemp: Int
    let maxEngineTemp: Int

    nonisolated static func of(_ ship: NetrekProtocol.ShipType) -> ClassicShipValues? {
        switch ship {
        case .scout:
            return ClassicShipValues(maxSpeed: 12, maxDamage: 75, maxShield: 75, torpDamage: 25, laserDamage: 75,
                                     maxArmies: 2, maxFuel: 5000, maxWeaponTemp: 1000, maxEngineTemp: 1000)
        case .destroyer:
            return ClassicShipValues(maxSpeed: 10, maxDamage: 85, maxShield: 85, torpDamage: 30, laserDamage: 85,
                                     maxArmies: 5, maxFuel: 7000, maxWeaponTemp: 1000, maxEngineTemp: 1000)
        case .cruiser:
            return ClassicShipValues(maxSpeed: 9, maxDamage: 100, maxShield: 100, torpDamage: 40, laserDamage: 100,
                                     maxArmies: 10, maxFuel: 10000, maxWeaponTemp: 1000, maxEngineTemp: 1000)
        case .battleship:
            return ClassicShipValues(maxSpeed: 8, maxDamage: 130, maxShield: 130, torpDamage: 40, laserDamage: 120,
                                     maxArmies: 6, maxFuel: 14000, maxWeaponTemp: 1000, maxEngineTemp: 1000)
        // Classic's limits: the assault ship's engines go to 1200 and the
        // starbase's weapons to 1300 (SSS-304).
        case .assault:
            return ClassicShipValues(maxSpeed: 8, maxDamage: 200, maxShield: 80, torpDamage: 30, laserDamage: 80,
                                     maxArmies: 20, maxFuel: 6000, maxWeaponTemp: 1000, maxEngineTemp: 1200)
        case .starbase:
            return ClassicShipValues(maxSpeed: 2, maxDamage: 600, maxShield: 500, torpDamage: 30, laserDamage: 120,
                                     maxArmies: 25, maxFuel: 60000, maxWeaponTemp: 1300, maxEngineTemp: 1000)
        default:
            return nil
        }
    }
}

/// One ship class's classic values. Main-actor bound, as the views that
/// read it are.
@MainActor
struct ShipClassStats {
    let ship: NetrekProtocol.ShipType
    /// Top speed (the engine's maxSpeed).
    let speed: Double
    /// The damage the hull takes before the ship explodes (maxDamage).
    let hull: Double
    /// Shield strength when fully charged (maxShield).
    let shields: Double
    /// Damage of one torpedo hit (torpDamage).
    let torpedoDamage: Double
    /// Damage of a laser hit at point-blank range (laserDamage).
    let phaserDamage: Double
    /// The most armies it can carry (maxArmies).
    let armies: Int

    /// The classic values for a class, or nil for the Battlecruiser, which
    /// the engine leaves out.
    init?(_ ship: NetrekProtocol.ShipType) {
        guard let values = ClassicShipValues.of(ship) else { return nil }
        self.ship = ship
        speed = values.maxSpeed
        hull = values.maxDamage
        shields = values.maxShield
        torpedoDamage = values.torpDamage
        phaserDamage = values.laserDamage
        armies = values.maxArmies
    }

    /// The six classes the cards show, smallest to largest. The
    /// Battlecruiser is commented out in the engine, so it is left off.
    static let classes: [NetrekProtocol.ShipType] = [.scout, .destroyer, .cruiser, .battleship, .assault, .starbase]

    static let all: [ShipClassStats] = classes.compactMap(ShipClassStats.init)

    /// Firepower counts both weapons equally. Torpedoes alone would rate
    /// the Cruiser level with the Battleship and the Starbase level with the
    /// Destroyer; lasers alone would rate the Starbase level with the
    /// Battleship. Each weapon is scored against the hardest-hitting class,
    /// and the two scores are averaged, which keeps every class in its place.
    private func firepowerScore(maxTorpedo: Double, maxPhaser: Double) -> Double {
        (torpedoDamage / maxTorpedo + phaserDamage / maxPhaser) / 2
    }

    /// The stat as a raw score, before it is compared across classes.
    /// `among` defaults to the six classes.
    func score(_ stat: ShipStat, among classes: [ShipClassStats]? = nil) -> Double {
        let others = classes ?? Self.all
        switch stat {
        case .speed: return speed
        case .hull: return hull
        case .shields: return shields
        case .armies: return Double(armies)
        case .firepower:
            let maxTorpedo = others.map(\.torpedoDamage).max() ?? torpedoDamage
            let maxPhaser = others.map(\.phaserDamage).max() ?? phaserDamage
            return firepowerScore(maxTorpedo: max(maxTorpedo, 1), maxPhaser: max(maxPhaser, 1))
        }
    }

    /// The bar's length, from 0 to 1: this class's score over the best
    /// class's score.
    func fraction(_ stat: ShipStat, among classes: [ShipClassStats]? = nil) -> Double {
        let others = classes ?? Self.all
        let best = others.map { $0.score(stat, among: others) }.max() ?? 0
        guard best > 0 else { return 0 }
        return min(1, score(stat, among: others) / best)
    }

    /// The real number, in words, for VoiceOver and the Mac tooltip.
    func valueText(_ stat: ShipStat) -> String {
        switch stat {
        case .speed: return "Top speed \(Self.number(speed))"
        case .hull: return "Takes \(Self.number(hull)) damage"
        case .shields: return "Shield strength \(Self.number(shields))"
        case .firepower: return "Torpedo hit \(Self.number(torpedoDamage)), laser hit \(Self.number(phaserDamage))"
        case .armies: return armies == 1 ? "Carries 1 army" : "Carries \(armies) armies"
        }
    }

    private static func number(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
    }
}

// MARK: - Status panel limits

extension ShipClassStats {
    /// The engine's full values for a class, for the status panel when the
    /// server sent no SP_SHIP_CAP. Nil
    /// for the Battlecruiser, which the engine leaves out.
    nonisolated static func engineLimits(_ ship: NetrekProtocol.ShipType) -> ShipLimits? {
        guard let values = ClassicShipValues.of(ship) else { return nil }
        return ShipLimits(maxShield: Int(values.maxShield), maxDamage: Int(values.maxDamage),
                          maxFuel: values.maxFuel, maxSpeed: Int(values.maxSpeed),
                          maxArmies: values.maxArmies,
                          // Classic's limits: the starbase's weapons go to 1300 and
                          // the assault ship's engines to 1200 (SSS-304).
                          maxWeaponsTemp: values.maxWeaponTemp, maxEngineTemp: values.maxEngineTemp)
    }
}
