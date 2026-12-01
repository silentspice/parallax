//
//  PlayerStatisticsTests.swift
//  ParallaxCoreTests
//
//  SSS-287: the Player Statistics sheet, its menu rule, and the Game Center
//  access point staying out from under sheets.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class PlayerStatisticsTests: XCTestCase {

    // MARK: - Menu rule

    func testMenu_OnlyDuringAnOnlineGame() {
        XCTAssertTrue(PlayerStatistics.menuEnabled(gameState: .gameActive, inTrainingMission: false))
        XCTAssertFalse(PlayerStatistics.menuEnabled(gameState: .gameActive, inTrainingMission: true))
        XCTAssertFalse(PlayerStatistics.menuEnabled(gameState: nil, inTrainingMission: false))
        for state in [GameState.noServerSelected, .serverSelected, .serverConnected, .serverSlotFound, .loginAccepted] {
            XCTAssertFalse(PlayerStatistics.menuEnabled(gameState: state, inTrainingMission: false), "\(state)")
        }
    }

    func testControlsHelp_OnlyFromThePlayMenu() {
        XCTAssertTrue(MacMenuRules.canOpenControls(gameState: .noServerSelected))
        XCTAssertFalse(MacMenuRules.canOpenControls(gameState: .gameActive))
        XCTAssertFalse(MacMenuRules.canOpenControls(gameState: nil))
    }

    // MARK: - Empty state

    func testEmptyState_ShowsNoTableWithoutAnOnlineGameOrPlayers() {
        XCTAssertFalse(PlayerStatistics.showsTable(gameState: .noServerSelected, inTrainingMission: false, rowCount: 5))
        XCTAssertFalse(PlayerStatistics.showsTable(gameState: .gameActive, inTrainingMission: true, rowCount: 5))
        XCTAssertFalse(PlayerStatistics.showsTable(gameState: .gameActive, inTrainingMission: false, rowCount: 0))
        XCTAssertTrue(PlayerStatistics.showsTable(gameState: .gameActive, inTrainingMission: false, rowCount: 1))
    }

    func testEmptyMessage_IsPlain() {
        XCTAssertEqual(PlayerStatistics.emptyMessage, "Join an online game to see each player's statistics")
    }

    func testTitleAndSubtitle() {
        XCTAssertEqual(PlayerStatistics.title, "Player Statistics")
        XCTAssertEqual(PlayerStatistics.subtitle(server: "pickled.netrek.org"), "pickled.netrek.org")
        XCTAssertEqual(PlayerStatistics.subtitle(server: nil), "Everyone in this game")
        XCTAssertEqual(PlayerStatistics.subtitle(server: ""), "Everyone in this game")
    }

    // MARK: - Columns

    func testColumns_AreTheClassicFifteen() {
        XCTAssertEqual(PlayerStatsColumn.allCases.count, 15)
    }

    func testEveryColumn_HasATitleAndHelp() {
        for column in PlayerStatsColumn.allCases {
            XCTAssertFalse(column.title.isEmpty)
            XCTAssertGreaterThan(column.help.count, 15, "\(column.title) needs a real tooltip")
        }
    }

    func testTitlesAreUnique() {
        let titles = PlayerStatsColumn.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
    }

    func testAbbreviations_AreSpelledOutInHelp() {
        let tournament: [PlayerStatsColumn] = [.tournamentKills, .tournamentLosses, .tournamentPlanets, .tournamentArmies]
        for column in tournament {
            XCTAssertTrue(column.title.hasPrefix("T "))
            XCTAssertTrue(column.help.contains("tournament"), column.title)
        }
        for column in [PlayerStatsColumn.starbaseKills, .starbaseLosses, .starbaseMaxKills] {
            XCTAssertTrue(column.title.hasPrefix("SB "))
            XCTAssertTrue(column.help.contains("starbase"), column.title)
        }
        XCTAssertTrue(PlayerStatistics.legend.contains("tournament"))
        XCTAssertTrue(PlayerStatistics.legend.contains("starbase"))
    }

    func testRankSortsByRankNotByLetter() {
        let admiral = PlayerStatsRow(id: 0, name: "A", team: .federation, rank: .admiral)
        let ensign = PlayerStatsRow(id: 1, name: "B", team: .federation, rank: .ensign)
        XCTAssertGreaterThan(admiral.rankValue, ensign.rankValue)
        XCTAssertEqual(admiral.rankName, "Admiral")
    }

    func testRowFromPlayer_CarriesTheSPStatsNumbers() {
        let player = Player(playerId: 3)
        player.update(rank: Rank.captain.rawValue, name: "Zed", login: "pre_t_robo")
        player.updatePlayer(playerId: 3, tournamentKills: 4, tournamentLosses: 5, overallKills: 6, overallLosses: 7,
                            tournamentTicks: 8, tournamentPlanets: 9, tournamentArmies: 10, starbaseKills: 11,
                            starbaseLosses: 12, practiceArmies: 13, practicePlanets: 14, maxKills: 1.5, sbMaxKills: 2.5)
        let row = PlayerStatsRow(player: player)
        XCTAssertEqual(row.id, 3)
        XCTAssertEqual(row.name, "Zed")
        XCTAssertTrue(row.isRobot)
        XCTAssertEqual(row.rankName, "Captain")
        XCTAssertEqual([row.tournamentKills, row.tournamentLosses, row.overallKills, row.overallLosses], [4, 5, 6, 7])
        XCTAssertEqual([row.tournamentPlanets, row.tournamentArmies, row.starbaseKills, row.starbaseLosses], [9, 10, 11, 12])
        XCTAssertEqual([row.practiceArmies, row.practicePlanets], [13, 14])
        XCTAssertEqual(row.maxKills, 1.5)
        XCTAssertEqual(row.starbaseMaxKills, 2.5)
    }

    // MARK: - Game Center access point

    func testAccessPoint_ShowsOnMenusHidesInGameAndUnderSheets() {
        XCTAssertTrue(AccessPointRule.isVisible(gameState: .noServerSelected, sheetShowing: false))
        XCTAssertFalse(AccessPointRule.isVisible(gameState: .noServerSelected, sheetShowing: true))
        XCTAssertFalse(AccessPointRule.isVisible(gameState: .gameActive, sheetShowing: false))
        XCTAssertFalse(AccessPointRule.isVisible(gameState: .gameActive, sheetShowing: true))
        XCTAssertTrue(AccessPointRule.isVisible(gameState: .serverConnected, sheetShowing: false))
    }

    /// On Apple TV the bubble covered mission rows and briefing text, so
    /// there it shows on the Play menu only (SSS-367).
    func testAccessPoint_PlayMenuOnly_HidesOnEveryOtherScreen() {
        XCTAssertTrue(AccessPointRule.isVisible(gameState: .noServerSelected, screen: .noServerSelected,
                                                sheetShowing: false, playMenuOnly: true))
        for screen in GameScreen.allCases where screen != .noServerSelected {
            XCTAssertFalse(AccessPointRule.isVisible(gameState: .noServerSelected, screen: screen,
                                                     sheetShowing: false, playMenuOnly: true), "\(screen)")
        }
        XCTAssertFalse(AccessPointRule.isVisible(gameState: .noServerSelected, screen: .noServerSelected,
                                                 sheetShowing: true, playMenuOnly: true))
        XCTAssertFalse(AccessPointRule.isVisible(gameState: .gameActive, screen: .noServerSelected,
                                                 sheetShowing: false, playMenuOnly: true))
    }

    /// iPad and Mac keep it on every menu.
    func testAccessPoint_EveryMenu_ShowsOffThePlayMenu() {
        XCTAssertTrue(AccessPointRule.isVisible(gameState: .noServerSelected, screen: .missionSelect,
                                                sheetShowing: false, playMenuOnly: false))
        XCTAssertFalse(AccessPointRule.isVisible(gameState: .gameActive, screen: .gameActive,
                                                 sheetShowing: false, playMenuOnly: false))
    }

    func testAnySheetOnTheMacCountsAsOneShowing() {
        let manager = WindowManager()
        XCTAssertFalse(manager.otherSheetShowing)
        manager.showingStatistics = true
        XCTAssertTrue(manager.otherSheetShowing)
        manager.showingStatistics = false
        manager.showingPreferences = true
        XCTAssertTrue(manager.otherSheetShowing)
    }
}
