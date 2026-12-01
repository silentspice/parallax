//
//  PlayerStatistics.swift
//  Parallax
//
//  What the Mac's Player Statistics sheet shows and when (SSS-287): the
//  rows, the columns with their full names, the empty message, and the two
//  small rules the menu and the Game Center access point follow. The numbers
//  are the classic SP_STATS ones, read from NetrekProtocol's Player.
//

import Foundation
import NetrekProtocol

/// One player's line in the table. A plain value, so the table can sort it
/// and tests can build it without a server.
struct PlayerStatsRow: Identifiable, Equatable {
    let id: Int
    let name: String
    let team: Team
    let isRobot: Bool
    /// Rank as its number, so sorting runs ensign to admiral, not A to Z.
    let rankValue: Int
    let rankName: String
    let kills: Double
    let maxKills: Double
    let tournamentKills: Int
    let tournamentLosses: Int
    let tournamentPlanets: Int
    let tournamentArmies: Int
    let overallKills: Int
    let overallLosses: Int
    let practicePlanets: Int
    let practiceArmies: Int
    let starbaseKills: Int
    let starbaseLosses: Int
    let starbaseMaxKills: Double

    init(id: Int, name: String, team: Team, isRobot: Bool = false, rank: Rank = .ensign,
         kills: Double = 0, maxKills: Double = 0,
         tournamentKills: Int = 0, tournamentLosses: Int = 0, tournamentPlanets: Int = 0, tournamentArmies: Int = 0,
         overallKills: Int = 0, overallLosses: Int = 0, practicePlanets: Int = 0, practiceArmies: Int = 0,
         starbaseKills: Int = 0, starbaseLosses: Int = 0, starbaseMaxKills: Double = 0) {
        self.id = id
        self.name = name
        self.team = team
        self.isRobot = isRobot
        self.rankValue = rank.rawValue
        self.rankName = rank.description
        self.kills = kills
        self.maxKills = maxKills
        self.tournamentKills = tournamentKills
        self.tournamentLosses = tournamentLosses
        self.tournamentPlanets = tournamentPlanets
        self.tournamentArmies = tournamentArmies
        self.overallKills = overallKills
        self.overallLosses = overallLosses
        self.practicePlanets = practicePlanets
        self.practiceArmies = practiceArmies
        self.starbaseKills = starbaseKills
        self.starbaseLosses = starbaseLosses
        self.starbaseMaxKills = starbaseMaxKills
    }

    init(player: Player) {
        self.init(id: player.playerId, name: player.name, team: player.team, isRobot: player.isRobot,
                  rank: player.rank, kills: player.kills, maxKills: player.maxKills,
                  tournamentKills: player.tournamentKills, tournamentLosses: player.tournamentLosses,
                  tournamentPlanets: player.tournamentPlanets, tournamentArmies: player.tournamentArmies,
                  overallKills: player.overallKills, overallLosses: player.overallLosses,
                  practicePlanets: player.practicePlanets, practiceArmies: player.practiceArmies,
                  starbaseKills: player.starbaseKills, starbaseLosses: player.starbaseLosses,
                  starbaseMaxKills: player.sbMaxKills)
    }
}

/// The table's columns, in order. The title is what the heading says; the
/// help is the tooltip that spells it out (T is tournament, SB is starbase).
enum PlayerStatsColumn: CaseIterable {
    case name, rank, kills, maxKills
    case tournamentKills, tournamentLosses, tournamentPlanets, tournamentArmies
    case overallKills, overallLosses, practicePlanets, practiceArmies
    case starbaseKills, starbaseLosses, starbaseMaxKills

    var title: String {
        switch self {
        case .name: return "Name"
        case .rank: return "Rank"
        case .kills: return "Kills"
        case .maxKills: return "Max Kills"
        case .tournamentKills: return "T Kills"
        case .tournamentLosses: return "T Losses"
        case .tournamentPlanets: return "T Planets"
        case .tournamentArmies: return "T Armies"
        case .overallKills: return "All Kills"
        case .overallLosses: return "All Losses"
        case .practicePlanets: return "Prac. Planets"
        case .practiceArmies: return "Prac. Armies"
        case .starbaseKills: return "SB Kills"
        case .starbaseLosses: return "SB Losses"
        case .starbaseMaxKills: return "SB Max Kills"
        }
    }

    var help: String {
        switch self {
        case .name: return "The player's name. A chip marks robots."
        case .rank: return "Rank, from Ensign up to Admiral."
        case .kills: return "Kills so far in this ship's current life."
        case .maxKills: return "The most kills this player has had in one life."
        case .tournamentKills: return "Kills in tournament (T-mode) games."
        case .tournamentLosses: return "Times killed in tournament (T-mode) games."
        case .tournamentPlanets: return "Planets taken in tournament (T-mode) games."
        case .tournamentArmies: return "Armies carried in tournament (T-mode) games."
        case .overallKills: return "Kills in all games, tournament or not."
        case .overallLosses: return "Times killed in all games, tournament or not."
        case .practicePlanets: return "Planets taken in practice games, outside tournament play."
        case .practiceArmies: return "Armies carried in practice games, outside tournament play."
        case .starbaseKills: return "Kills while flying a starbase (SB)."
        case .starbaseLosses: return "Times killed while flying a starbase (SB)."
        case .starbaseMaxKills: return "The most kills in one life while flying a starbase (SB)."
        }
    }
}

enum PlayerStatistics {
    static let title = "Player Statistics"

    static let emptyMessage = "Join an online game to see each player's statistics"

    /// The footnote that explains the short headings.
    static let legend = "T means tournament (T-mode) games, All means all games, Prac. means practice games and SB means starbase. Hover over a number for the full name of its column. Click a heading to sort."

    /// The line under the title: the server's name, or a plain fallback.
    static func subtitle(server: String?) -> String {
        guard let server, !server.isEmpty else { return "Everyone in this game" }
        return server
    }

    /// Game > Player Statistics is only for an online game. Training
    /// missions and Skirmish run on the built-in server and send no
    /// SP_STATS, so the statistics would be empty.
    nonisolated static func menuEnabled(gameState: GameState?, inTrainingMission: Bool) -> Bool {
        gameState == .gameActive && !inTrainingMission
    }

    /// The sheet shows rows only while an online game is on.
    nonisolated static func showsTable(gameState: GameState, inTrainingMission: Bool, rowCount: Int) -> Bool {
        menuEnabled(gameState: gameState, inTrainingMission: inTrainingMission) && rowCount > 0
    }
}

/// Game > Game Controller Help opens the shared Controls screen, from the
/// Play menu only, like How To Play.
enum MacMenuRules {
    nonisolated static func canOpenControls(gameState: GameState?) -> Bool {
        gameState == .noServerSelected
    }
}

/// The Game Center access point is a bubble drawn above every window of the
/// app, so it covers sheets and the game's own screen. It shows on the
/// menus and hides during a game and while any sheet is up.
enum AccessPointRule {
    nonisolated static func isVisible(gameState: GameState, sheetShowing: Bool) -> Bool {
        gameState != .gameActive && !sheetShowing
    }

    /// With `playMenuOnly` it shows on the Play menu and nowhere else.
    nonisolated static func isVisible(
        gameState: GameState,
        screen: GameScreen,
        sheetShowing: Bool,
        playMenuOnly: Bool
    ) -> Bool {
        guard isVisible(gameState: gameState, sheetShowing: sheetShowing) else { return false }
        guard playMenuOnly else { return true }
        if case .noServerSelected = screen { return true }
        return false
    }

    /// On Apple TV the bubble sits over mission rows and briefing text, so
    /// it shows on the Play menu only (SSS-367). iPad and Mac keep it on
    /// every menu.
    #if os(tvOS)
    nonisolated static let playMenuOnly = true
    #else
    nonisolated static let playMenuOnly = false
    #endif
}

#if DEBUG
extension PlayerStatsRow {
    /// Sample rows for a screenshot: `-seedPlayerStats` on the Mac build.
    static let samples: [PlayerStatsRow] = [
        PlayerStatsRow(id: 0, name: "Zephyr", team: .federation, rank: .captain, kills: 2.45, maxKills: 11.2,
                       tournamentKills: 412, tournamentLosses: 380, tournamentPlanets: 96, tournamentArmies: 540,
                       overallKills: 2210, overallLosses: 1984, practicePlanets: 310, practiceArmies: 1480,
                       starbaseKills: 33, starbaseLosses: 12, starbaseMaxKills: 6.4),
        PlayerStatsRow(id: 1, name: "Hawke", team: .roman, rank: .commodore, kills: 0, maxKills: 14.8,
                       tournamentKills: 1204, tournamentLosses: 901, tournamentPlanets: 240, tournamentArmies: 1730,
                       overallKills: 5120, overallLosses: 3877, practicePlanets: 620, practiceArmies: 3100,
                       starbaseKills: 80, starbaseLosses: 21, starbaseMaxKills: 9.1),
        PlayerStatsRow(id: 2, name: "Orbit", team: .kazari, rank: .lieutenant, kills: 1.1, maxKills: 5.3,
                       tournamentKills: 52, tournamentLosses: 77, tournamentPlanets: 11, tournamentArmies: 60,
                       overallKills: 301, overallLosses: 412, practicePlanets: 40, practiceArmies: 190),
        PlayerStatsRow(id: 3, name: "Vega", team: .orion, rank: .admiral, kills: 5.9, maxKills: 22.7,
                       tournamentKills: 3310, tournamentLosses: 1990, tournamentPlanets: 780, tournamentArmies: 5200,
                       overallKills: 9800, overallLosses: 5400, practicePlanets: 1300, practiceArmies: 7600,
                       starbaseKills: 210, starbaseLosses: 40, starbaseMaxKills: 12.5),
        PlayerStatsRow(id: 4, name: "Kathy", team: .independent, isRobot: true, rank: .ensign),
        PlayerStatsRow(id: 5, name: "Pre-T Bot", team: .roman, isRobot: true, rank: .ensign, kills: 0.2),
    ]
}
#endif
