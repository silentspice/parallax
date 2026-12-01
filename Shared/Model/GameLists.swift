//
//  GameLists.swift
//  Parallax
//
//  The rules behind the Mac's in-game lists, kept out of SwiftUI so tests
//  can check them without a server: the player list (SSS-350), the planet
//  list and the rank list (SSS-351). Veterans know these from COW's L, P
//  and U windows; this is our own code and wording.
//

import Foundation
import NetrekProtocol

/// The lists the L, P and U keys open or close.
enum GameList: String, CaseIterable {
    case players, planets, ranks
}

extension Notification.Name {
    /// L, P or U was pressed; the object is the `GameList`. The Mac's game
    /// window shows or hides it.
    static let gameListRequested = Notification.Name("ParallaxGameListRequested")
}

// MARK: - Player list (SSS-350)

/// One line of the in-game player list.
struct PlayerListRow: Identifiable, Equatable {
    /// The slot number.
    let id: Int
    let team: Team
    let shipName: String
    let rankName: String
    let name: String
    let kills: Double
    /// The account name the player logged in with, which veterans use to
    /// tell who is who.
    let login: String

    /// Robots keep their tag (SSS-267).
    var isRobot: Bool { RobotRule.isRobot(login: login) }

    /// Team letter and slot, as every client shows it ("F3").
    var slotLabel: String { NetrekMath.teamLetter(team: team) + NetrekMath.playerLetter(playerId: id) }

    /// The headings, in column order. The first column is the slot.
    static let columnTitles = ["", "Ship", "Rank", "Name", "Kills", "Login"]
}

extension PlayerListRow {
    init(player: Player) {
        self.init(id: player.playerId,
                  team: player.team,
                  shipName: player.ship?.shortName ?? "",
                  rankName: player.rank.description,
                  name: player.name,
                  kills: player.kills,
                  login: player.login)
    }
}

/// The list's order: my team first, then the other teams in their usual
/// order (Federation, Roman, Kazari, Orion), then anyone with no team yet.
/// Inside a team, by slot.
enum PlayerListOrder {
    private static let teamOrder: [Team] = [.federation, .roman, .kazari, .orion]

    static func sorted(_ rows: [PlayerListRow], myTeam: Team) -> [PlayerListRow] {
        rows.sorted { lhs, rhs in
            let left = place(lhs.team, myTeam: myTeam)
            let right = place(rhs.team, myTeam: myTeam)
            return left != right ? left < right : lhs.id < rhs.id
        }
    }

    private static func place(_ team: Team, myTeam: Team) -> Int {
        if team == myTeam, teamOrder.contains(team) { return 0 }
        if let index = teamOrder.firstIndex(of: team) { return index + 1 }
        return teamOrder.count + 1
    }
}

/// Whether the player list shows, kept between games. L flips it.
enum PlayerListVisibility {
    static let key = "macPlayerListShown"

    static func isShown(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }

    static func toggle(defaults: UserDefaults = .standard) {
        defaults.set(!isShown(defaults: defaults), forKey: key)
    }
}

// MARK: - Planet list (SSS-351)

/// One planet in the planet list. A planet my team has not scanned shows
/// only its name, as in every classic client: the server doesn't tell us
/// more, and what it last said may be old.
struct PlanetListRow: Identifiable, Equatable {
    /// The classic server's core planet flag (PLCORE). NetrekProtocol keeps
    /// the raw flags but names only repair, fuel and agri.
    static let coreFlag: UInt16 = 0x800

    let id: Int
    let name: String
    let owner: Team
    let known: Bool
    private let rawArmies: Int
    let repair: Bool
    let fuel: Bool
    let agri: Bool
    let core: Bool
    /// The teams that have scanned the planet, in team order.
    let scannedBy: [Team]

    init(id: Int, name: String, owner: Team, armies: Int, flags: UInt16, scannedBy: [Team], myTeam: Team) {
        self.id = id
        self.name = name
        self.owner = owner
        self.known = scannedBy.contains(myTeam)
        self.rawArmies = armies
        self.repair = flags & PlanetFlags.repair.rawValue != 0
        self.fuel = flags & PlanetFlags.fuel.rawValue != 0
        self.agri = flags & PlanetFlags.agri.rawValue != 0
        self.core = flags & Self.coreFlag != 0
        let order: [Team] = [.federation, .roman, .kazari, .orion]
        self.scannedBy = order.filter { scannedBy.contains($0) }
    }

    /// Armies, for a planet my team has scanned.
    var armies: Int? { known ? rawArmies : nil }

    var ownerName: String { known ? owner.description : "" }

    /// What the planet offers, in words: "Repair Fuel Agri Core".
    var resources: String {
        guard known else { return "" }
        return [(repair, "Repair"), (fuel, "Fuel"), (agri, "Agri"), (core, "Core")]
            .filter(\.0).map(\.1).joined(separator: " ")
    }

    /// Which teams have scanned it, as team letters: "F R".
    var scannedByLetters: String {
        known ? scannedBy.map(\.letter).joined(separator: " ") : ""
    }

    /// Sorts unscanned planets below every scanned one, most armies first
    /// or last.
    var armySortValue: Int { known ? rawArmies : -1 }

    /// Groups planets by owner in team order, unscanned ones last.
    var ownerSortValue: Int {
        guard known else { return 100 }
        switch owner {
        case .federation: return 1
        case .roman: return 2
        case .kazari: return 3
        case .orion: return 4
        default: return 5
        }
    }
}

extension PlanetListRow {
    init(planet: Planet, myTeam: Team) {
        self.init(id: planet.planetId,
                  name: planet.name,
                  owner: planet.owner,
                  armies: planet.armies,
                  flags: planet.flags,
                  scannedBy: Team.allCases.filter { planet.isSeen(by: $0) },
                  myTeam: myTeam)
    }
}

// MARK: - Rank list (SSS-351)

/// What each rank takes on a classic server: the hours and the ratings,
/// and DI, which is the two multiplied. These are the classic server's
/// numbers, which NetrekServerLib's promotions follow too. A server can
/// set its own; NetrekProtocol doesn't ask for them (SP_RANK).
enum RankTable {
    struct Row: Identifiable, Equatable {
        let rank: Rank
        let hours: Double
        let ratings: Double
        var di: Double { hours * ratings }
        var id: Int { rank.rawValue }
    }

    static let rows: [Row] = [
        Row(rank: .ensign, hours: 0, ratings: 0),
        Row(rank: .lieutenant, hours: 2, ratings: 1),
        Row(rank: .ltCmdr, hours: 4, ratings: 2),
        Row(rank: .commander, hours: 8, ratings: 3),
        Row(rank: .captain, hours: 15, ratings: 4),
        Row(rank: .fleetCapt, hours: 20, ratings: 5),
        Row(rank: .commodore, hours: 25, ratings: 6),
        Row(rank: .rearAdm, hours: 30, ratings: 7),
        Row(rank: .admiral, hours: 40, ratings: 8),
    ]

    /// Tournament play time, from SP_STATS ticks (tenths of a second).
    static func hoursPlayed(tournamentTicks: Int) -> Double {
        Double(tournamentTicks) / 36000
    }

    /// Under the table, in plain words.
    static let explanation = [
        "Your ratings add up how well you attack, bomb and take planets, compared with everyone on the server.",
        "DI is your ratings times your hours of tournament play.",
        "To go up a rank, reach its DI with ratings at least as high as its own.",
        "With lower ratings you can still go up, with more DI: twice as much for ratings one lower, "
            + "four times for two lower, eight times for three lower.",
        "These are the usual numbers. Some servers use their own.",
    ]
}
