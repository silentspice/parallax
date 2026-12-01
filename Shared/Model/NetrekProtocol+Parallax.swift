//
//  NetrekProtocol+Parallax.swift
//  Parallax
//
//  What Parallax adds on top of the NetrekProtocol package: colours,
//  sizes on screen, and the names of its ship and planet pictures. The
//  package itself stays free of SwiftUI and art (SSS-281).
//

import SwiftUI
import NetrekProtocol

extension NetrekMath {
    /// "R3": the team letter and slot, as Netrek players name a ship. The
    /// one place this label is built (SSS-310).
    static func slotLabel(team: Team, slot: Int) -> String {
        teamLetter(team: team) + playerLetter(playerId: slot)
    }

    // Sizes on screen, in game units.
    static let planetDiameter = 112
    static let playerSize = 80
    static let torpedoSize = 10
    static let plasmaSize = 25

    static func color(team: Team) -> Color {
        switch team {
        case .independent:
            return Color.gray
        case .federation:
            return Color.yellow
        case .roman:
            return Color.red
        case .kazari:
            return Color.green
        case .orion:
            return Color.blue
        case .ogg:
            return Color.gray
        }
    }
}

extension AlertCondition {
    var color: Color {
        switch self {
        case .green:
            return Color.green
        case .yellow:
            return Color.yellow
        case .red:
            return Color.red
        }
    }
}

extension Torpedo {
    /// Red if the torpedo is hostile to my team, green if not.
    var color: Color {
        let universe = self.universe ?? Universe.universe
        let myTeam = universe.players[universe.me].team
        return war[myTeam] == true ? Color.red : Color.green
    }
}

extension Plasma {
    /// Red if the plasma is hostile to my team, green if not.
    var color: Color {
        let universe = self.universe ?? Universe.universe
        let myTeam = universe.players[universe.me].team
        return war[myTeam] == true ? Color.red : Color.green
    }
}

extension Player {
    /// The texture-atlas key for this team and ship, the same in every
    /// ship art set (ShipArt.swift). A player with no ship yet shows as a
    /// Cruiser.
    var imageName: String {
        ShipArtKey.name(team: self.team, ship: self.ship ?? .cruiser)
    }
}

extension Planet {
    /// The planet picture: unknown until my team has scanned it, then by
    /// repair, fuel and more than four armies.
    func imageName(myTeam: Team) -> String {
        if !isSeen(by: myTeam) {
            return "planet-unknown"
        }
        switch (repair, fuel, armies > 4) {
        case (false, false, false):
            return "planet-empty"
        case (false, false, true):
            return "planet-army"
        case (false, true, false):
            return "planet-fuel"
        case (false, true, true):
            return "planet-fuel-army"
        case (true, false, false):
            return "planet-repair"
        case (true, false, true):
            return "planet-repair-army"
        case (true, true, false):
            return "planet-repair-fuel"
        case (true, true, true):
            return "planet-repair-fuel-army"
        }
    }
}
