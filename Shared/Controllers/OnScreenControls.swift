//
//  OnScreenControls.swift
//  Parallax
//
//  The decisions behind the iPad's in-game controls (SSS-216, SSS-215),
//  kept free of UIKit so they can be tested:
//
//  - when the on-screen controller (two sticks and four buttons) shows,
//  - which planet actions the tray offers: Orbit near a planet, and
//    Beam Up, Beam Down or Bomb once in orbit,
//  - what the next map tap does after picking Tractor, Pressor or Lock
//    from the More menu.
//

import Foundation
import NetrekProtocol

enum OnScreenController {
    /// The on-screen controller shows during a game unless a real
    /// controller is connected; it never shows in menus.
    static func shows(inGame: Bool, physicalControllerConnected: Bool) -> Bool {
        inGame && !physicalControllerConnected
    }
}

/// An action that only makes sense near or around a planet.
enum PlanetAction: Equatable, Hashable {
    case orbit(String)
    case beamUp
    case beamDown
    case bomb

    var title: String {
        switch self {
        case .orbit(let planet): return "Orbit \(planet)"
        case .beamUp: return "Beam Up"
        case .beamDown: return "Beam Down"
        case .bomb: return "Bomb"
        }
    }

    var systemImage: String {
        switch self {
        case .orbit: return "circle.circle"
        case .beamUp: return "arrow.up"
        case .beamDown: return "arrow.down"
        case .bomb: return "flame"
        }
    }

    var command: Command {
        switch self {
        case .orbit: return .orbit
        case .beamUp: return .beamUp
        case .beamDown: return .beamDown
        case .bomb: return .bomb
        }
    }
}

/// What the tray needs to know about the ship and the planet nearest it.
struct PlanetContext: Equatable {
    var orbiting = false
    var myTeam: Team = .federation
    var armiesAboard = 0
    /// The nearest planet, if any is within `PlanetActions.offerOrbitWithin`.
    var planetName: String?
    var planetOwner: Team = .independent
    var planetArmies = 0
    /// Beaming and bombing are toggles (the engine stops a transporter when
    /// asked for the same direction again); one that is on stays offered so
    /// it can be turned off.
    var beamingUp = false
    var beamingDown = false
    var bombing = false
    /// The ship can take another army aboard. A ship carries 2 per kill (3
    /// in an assault ship) up to its class's limit, so none with no kills.
    var roomForArmies = true
}

enum PlanetActions {
    /// Close enough to offer Orbit, in the client's coordinates (a tenth of
    /// the engine's): 3000 engine units, a little past its orbit range of
    /// 900, so the button is there as the player slows on approach.
    static let offerOrbitWithin = 300

    static func available(_ context: PlanetContext) -> [PlanetAction] {
        guard let planet = context.planetName else { return [] }
        guard context.orbiting else { return [.orbit(planet)] }

        let friendly = context.planetOwner == context.myTeam
        // The engine refuses to beam up or bomb at 4 armies or fewer.
        let spare = context.planetArmies > minimumArmies
        var actions: [PlanetAction] = []
        if context.beamingUp || (friendly && spare && context.roomForArmies) {
            actions.append(.beamUp)
        }
        if context.beamingDown || context.armiesAboard > 0 {
            actions.append(.beamDown)
        }
        if context.bombing || (!friendly && spare) {
            actions.append(.bomb)
        }
        return actions
    }

    /// NetrekServerLib's floor for beaming up and bombing.
    static let minimumArmies = 4

    /// How many armies a ship may carry, as NetrekServerLib's
    /// Player.maxArmies: 2 per kill, 3 in an assault ship, up to the class's
    /// limit when the client knows it. The status panel uses the same rule.
    static func armyCapacity(kills: Double, assault: Bool, classLimit: Int?) -> Int {
        ShipStatusReadout.armyCapacity(kills: kills, assault: assault, classLimit: classLimit)
    }

    /// Whether the action's toggle is on, for the tray's highlight.
    static func isOn(_ action: PlanetAction, in context: PlanetContext) -> Bool {
        switch action {
        case .orbit: return false
        case .beamUp: return context.beamingUp
        case .beamDown: return context.beamingDown
        case .bomb: return context.bombing
        }
    }
}

/// What the next tap on the map does. Normally it steers; after picking a
/// targeted command from the More menu it aims that command instead, once.
enum MapTapMode: Equatable {
    case steer
    case target(Command)

    /// The commands that wait for a tap to pick their target.
    static let targeted: [Command] = [.tractorBeam, .pressorBeam, .lockDestination, .firePlasma]

    /// "Tap a ship to tractor", shown while the map waits for the tap.
    var prompt: String? {
        switch self {
        case .steer: return nil
        case .target(.tractorBeam): return "Tap a ship to tractor"
        case .target(.pressorBeam): return "Tap a ship to push away"
        case .target(.lockDestination): return "Tap a ship or planet to lock onto"
        case .target(.firePlasma): return "Tap where to fire plasma"
        case .target: return "Tap a target"
        }
    }
}

extension PlanetActions {
    /// The planet nearest `ship` within `offerOrbitWithin`, if any. In orbit
    /// it is the planet orbited: planets sit far further apart than that.
    /// The orbit tray and Refit (SSS-288) both ask this.
    static func nearestPlanet(to ship: Player, in universe: Universe) -> Planet? {
        let range = Double(offerOrbitWithin)
        return universe.planets
            .map { planet -> (Planet, Double) in
                let dx = Double(planet.positionX - ship.positionX), dy = Double(planet.positionY - ship.positionY)
                return (planet, (dx * dx + dy * dy).squareRoot())
            }
            .filter { $0.1 <= range }
            .min { $0.1 < $1.1 }?.0
    }
}

extension PlanetContext {
    /// The player's ship and the nearest planet, as the client's universe
    /// has them now.
    static func current(in universe: Universe = .universe) -> PlanetContext {
        guard let ship = universe.players[safe: universe.me] else { return PlanetContext() }
        var context = PlanetContext(orbiting: ship.orbit, myTeam: ship.team, armiesAboard: ship.armies,
                                    beamingUp: ship.beamUp, beamingDown: ship.beamDown, bombing: ship.bomb)
        context.roomForArmies = ship.armies < PlanetActions.armyCapacity(
            kills: ship.kills, assault: ship.ship == .assault,
            classLimit: ship.ship.map { ShipLimits.of($0, in: universe).maxArmies })
        if let planet = PlanetActions.nearestPlanet(to: ship, in: universe) {
            context.planetName = planet.name
            context.planetOwner = planet.owner
            context.planetArmies = planet.armies
        }
        return context
    }
}
