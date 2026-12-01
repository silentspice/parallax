//
//  ShipStatusReadout.swift
//  Parallax
//
//  The numbers and words behind the status panel (SSS-273, SSS-274), kept
//  apart from the SwiftUI views so they can be tested on their own: the
//  ship's limits, how many armies the player may carry, the three army pip
//  states, and the panel's text for the screen and for VoiceOver.
//

import Foundation
import NetrekProtocol

// MARK: - Panel sections

/// The status panel's rows, in the order they are drawn.
enum StatusRow: CaseIterable {
    case shields, hull, fuel, speedKills, armies, weaponHeat, engineHeat
}

/// Which rows a status panel shows. One panel (`all`) suits a screen whose
/// other top corner is taken, as on iPad. Where both corners are free (Mac,
/// Apple TV) the rows split into two panels so neither side looks crowded:
/// the ship's condition on the left, what it is doing on the right.
enum StatusPanelSection {
    /// Every row in one panel.
    case all
    /// Shields, hull and fuel: how much ship is left.
    case condition
    /// Speed and kills, armies, weapon and engine heat: what the ship is doing.
    case flight

    func shows(_ row: StatusRow) -> Bool {
        switch (self, row) {
        case (.all, _):
            return true
        case (.condition, .shields), (.condition, .hull), (.condition, .fuel):
            return true
        case (.flight, .speedKills), (.flight, .armies), (.flight, .weaponHeat), (.flight, .engineHeat):
            return true
        default:
            return false
        }
    }

    /// The panel's VoiceOver name.
    var accessibilityLabel: String {
        switch self {
        case .all: return "Ship status"
        case .condition: return "Ship condition"
        case .flight: return "Flight status"
        }
    }
}

// MARK: - Ship limits

/// The full values the status panel measures against: what a bar is "out
/// of". They come from the server's SP_SHIP_CAP when it sent one, else from
/// the game engine (NetrekServerLib), which uses the classic Netrek values.
/// Not every server sends SP_SHIP_CAP (the training server didn't before
/// NetrekServerLib #6), and without the engine fallback a Battleship would
/// show 14,000 fuel against a Cruiser's 10,000.
struct ShipLimits: Equatable {
    var maxShield: Int
    var maxDamage: Int
    var maxFuel: Int
    var maxSpeed: Int
    var maxArmies: Int
    var maxWeaponsTemp: Int
    var maxEngineTemp: Int

    /// A Cruiser's values, for a class neither the server nor the engine
    /// knows (the Battlecruiser).
    static let fallback = ShipLimits(maxShield: 100, maxDamage: 100, maxFuel: 10000, maxSpeed: 9,
                                     maxArmies: 10, maxWeaponsTemp: 1000, maxEngineTemp: 1000)

    init(maxShield: Int, maxDamage: Int, maxFuel: Int, maxSpeed: Int,
         maxArmies: Int, maxWeaponsTemp: Int, maxEngineTemp: Int) {
        self.maxShield = maxShield
        self.maxDamage = maxDamage
        self.maxFuel = maxFuel
        self.maxSpeed = maxSpeed
        self.maxArmies = maxArmies
        self.maxWeaponsTemp = maxWeaponsTemp
        self.maxEngineTemp = maxEngineTemp
    }

    init(_ info: ShipInfo) {
        self.init(maxShield: info.maxShield, maxDamage: info.maxDamage, maxFuel: info.maxFuel,
                  maxSpeed: info.maxSpeed, maxArmies: info.maxArmies,
                  maxWeaponsTemp: info.maxWpnTmp, maxEngineTemp: info.maxEngTmp)
    }

    /// The server's values when it sent them, else the engine's.
    static func of(_ ship: ShipType, serverInfo: ShipInfo?) -> ShipLimits {
        if let serverInfo { return ShipLimits(serverInfo) }
        return ShipClassStats.engineLimits(ship) ?? .fallback
    }

    /// The limits of a ship in this universe.
    static func of(_ ship: ShipType, in universe: Universe = .universe) -> ShipLimits {
        of(ship, serverInfo: universe.shipInfo[ship])
    }
}

// MARK: - Readout

enum ShipStatusReadout {

    // MARK: Armies

    /// How many armies a ship may carry now, as NetrekServerLib's
    /// Player.maxArmies: 2 per kill, 3 per kill in an Assault Ship, never
    /// more than the class holds. Kills count in whole armies, rounded down.
    static func armyCapacity(kills: Double, assault: Bool, classLimit: Int?) -> Int {
        let byKills = Int((assault ? 3.0 : 2.0) * Swift.max(0, kills))
        return classLimit.map { Swift.min(byKills, $0) } ?? byKills
    }

    /// One army pip.
    enum Pip: Equatable {
        /// An army on board.
        case carried
        /// Room you have earned with kills.
        case room
        /// Locked until you get more kills.
        case locked
    }

    /// The pips for a class that holds `shipMax` armies: filled for the ones
    /// on board, hollow for the room earned, dim for the rest.
    static func pips(armies: Int, capacity: Int, shipMax: Int) -> [Pip] {
        (0..<Swift.max(shipMax, 0)).map { i in
            if i < armies { return .carried }
            if i < capacity { return .room }
            return .locked
        }
    }

    /// "carried / can carry now", e.g. "2 / 4".
    static func armiesText(armies: Int, capacity: Int) -> String {
        "\(armies) / \(Swift.max(capacity, armies))"
    }

    static func armiesAccessibility(armies: Int, capacity: Int, shipMax: Int) -> String {
        let onBoard = armies == 1 ? "1 army on board" : "\(armies) armies on board"
        let canCarry = Swift.max(capacity, armies)
        if canCarry >= shipMax {
            return "\(onBoard), the ship holds \(shipMax)"
        }
        return "\(onBoard), room for \(canCarry) now, the ship holds \(shipMax), more kills unlock the rest"
    }

    // MARK: Kills

    /// Kills with one decimal, as Netrek shows them. Rounded down, so the
    /// panel never claims a kill (and the room for armies that comes with
    /// it) before the server counts it: 0.99 kills shows as 0.9.
    static func killsText(_ kills: Double) -> String {
        let hundredths = Int((Swift.max(0, kills) * 100).rounded())
        let tenths = hundredths / 10
        return "\(tenths / 10).\(tenths % 10)"
    }

    static func killsAccessibility(_ kills: Double) -> String {
        "Kills \(killsText(kills))"
    }

    // MARK: Fuel

    static func fuelText(_ fuel: Int) -> String {
        "\(Swift.max(0, fuel))"
    }

    /// The fuel row's VoiceOver value, e.g. "70%, 9800 of 14000".
    static func fuelAccessibility(fuel: Int, maxFuel: Int) -> String {
        "\(percent(fuel, of: maxFuel)), \(Swift.max(0, fuel)) of \(maxFuel)"
    }

    // MARK: Speed

    /// "Warp 6 / 9": the speed the ship is doing, over its top speed. Only
    /// the real speed is shown; the speed asked for is not, because a label
    /// that changes on every speed key is distracting.
    static func speedText(speed: Int, maxSpeed: Int) -> String {
        "Warp \(Swift.max(0, speed)) / \(maxSpeed)"
    }

    /// The speed row's VoiceOver value, e.g. "Speed warp 6 of 9".
    static func speedAccessibility(speed: Int, maxSpeed: Int) -> String {
        "Speed warp \(Swift.max(0, speed)) of \(maxSpeed)"
    }

    // MARK: Shared

    /// "40%", clamped to 0...100.
    static func percent(_ value: Int, of max: Int) -> String {
        guard max > 0 else { return "0%" }
        let pct = Int((Double(value) / Double(max) * 100).rounded())
        return "\(Swift.min(100, Swift.max(0, pct)))%"
    }

    /// The share of a bar to fill, in 0...1.
    static func fraction(_ value: Int, of max: Int) -> Double {
        guard max > 0 else { return 0 }
        return Swift.min(1.0, Swift.max(0.0, Double(value) / Double(max)))
    }
}

// MARK: - Bottom of the Apple TV screen (SSS-306)

/// One line in the stack at the bottom of the Apple TV's tactical screen.
enum TacticalBottomLine: Equatable, Hashable {
    case cloaked
    case repairing
    case message(String)
}

extension ShipStatusReadout {
    /// The lines at the bottom of the Apple TV screen, top to bottom: the
    /// status words, then the server's last message (the tutorial prompt
    /// goes below them). They share one stack, so the words never draw over
    /// the message. Before, CLOAKED and REPAIRING sat in a separate overlay
    /// on the message's line, and repairing sends "Damage control parties
    /// to all decks!" just as REPAIRING comes on (SSS-306).
    static func bottomLines(cloaked: Bool, repairing: Bool, message: String) -> [TacticalBottomLine] {
        var lines: [TacticalBottomLine] = []
        if cloaked { lines.append(.cloaked) }
        if repairing { lines.append(.repairing) }
        if !message.isEmpty { lines.append(.message(message)) }
        return lines
    }
}
