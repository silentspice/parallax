//
//  GameListsTests.swift
//  ParallaxCoreTests
//
//  The in-game player list (SSS-350), the planet list and the rank window
//  (SSS-351): the rules each follows, written to match what a COW player
//  expects (playerlist.c, planetlist.c, ranklist.c), in our own words.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class GameListsTests: XCTestCase {

    // MARK: - Player list order (SSS-350)

    private func row(_ slot: Int, _ team: Team, login: String = "jimv") -> PlayerListRow {
        PlayerListRow(id: slot, team: team, shipName: "CA", rankName: "Ensign", name: "p\(slot)", kills: 0,
                      login: login)
    }

    func testPlayerList_PutsMyTeamFirst_ThenTheOthersInTeamOrder() {
        let rows = [row(0, .federation), row(1, .orion), row(2, .roman), row(3, .kazari), row(4, .roman)]
        let ordered = PlayerListOrder.sorted(rows, myTeam: .roman).map(\.id)
        XCTAssertEqual(ordered, [2, 4, 0, 3, 1])
    }

    func testPlayerList_KeepsSlotOrderInsideATeam() {
        let rows = [row(9, .orion), row(3, .orion), row(5, .orion)]
        XCTAssertEqual(PlayerListOrder.sorted(rows, myTeam: .orion).map(\.id), [3, 5, 9])
    }

    func testPlayerList_PutsPlayersWithNoTeamLast() {
        let rows = [row(0, .independent), row(1, .federation), row(2, .ogg), row(3, .kazari)]
        XCTAssertEqual(PlayerListOrder.sorted(rows, myTeam: .kazari).map(\.id), [3, 1, 0, 2])
    }

    func testPlayerList_WithNoTeamOfMyOwn_ListsTheTeamsInOrder() {
        let rows = [row(0, .orion), row(1, .federation), row(2, .independent)]
        XCTAssertEqual(PlayerListOrder.sorted(rows, myTeam: .independent).map(\.id), [1, 0, 2])
    }

    func testPlayerList_ShowsTheLogin_AndStillTagsRobots() {
        XCTAssertEqual(row(0, .federation, login: "jimv").login, "jimv")
        XCTAssertFalse(row(0, .federation, login: "jimv").isRobot)
        XCTAssertTrue(row(1, .roman, login: "Pre_T_Robot!").isRobot)
    }

    func testPlayerList_HasALoginColumn() {
        XCTAssertEqual(PlayerListRow.columnTitles, ["", "Ship", "Rank", "Name", "Kills", "Login"])
    }

    func testPlayerList_ShownSetting_StartsOn_AndLFlipsIt() {
        let defaults = makeScratchDefaults()
        XCTAssertTrue(PlayerListVisibility.isShown(defaults: defaults))
        PlayerListVisibility.toggle(defaults: defaults)
        XCTAssertFalse(PlayerListVisibility.isShown(defaults: defaults))
        PlayerListVisibility.toggle(defaults: defaults)
        XCTAssertTrue(PlayerListVisibility.isShown(defaults: defaults))
    }

    // MARK: - Planet list (SSS-351)

    func testPlanetList_KnownPlanet_ShowsOwnerArmiesResourcesAndWhoHasScanned() {
        let flags = PlanetFlags.repair.rawValue | PlanetFlags.agri.rawValue | PlanetListRow.coreFlag
        let row = PlanetListRow(id: 3, name: "Rigel", owner: .roman, armies: 7, flags: flags,
                                scannedBy: [.roman, .federation], myTeam: .federation)
        XCTAssertTrue(row.known)
        XCTAssertEqual(row.ownerName, "Roman")
        XCTAssertEqual(row.armies, 7)
        XCTAssertEqual(row.resources, "Repair Agri Core")
        XCTAssertEqual(row.scannedByLetters, "F R")
    }

    func testPlanetList_UnscannedPlanet_ShowsOnlyItsName() {
        let row = PlanetListRow(id: 4, name: "Altair", owner: .orion, armies: 12, flags: PlanetFlags.fuel.rawValue,
                                scannedBy: [.orion], myTeam: .federation)
        XCTAssertFalse(row.known)
        XCTAssertNil(row.armies)
        XCTAssertEqual(row.ownerName, "")
        XCTAssertEqual(row.resources, "")
        XCTAssertEqual(row.scannedByLetters, "")
    }

    func testPlanetList_SortsByArmies_WithUnscannedPlanetsAtTheEnd() {
        let rows = [
            PlanetListRow(id: 0, name: "A", owner: .roman, armies: 3, flags: 0, scannedBy: [.federation], myTeam: .federation),
            PlanetListRow(id: 1, name: "B", owner: .roman, armies: 30, flags: 0, scannedBy: [], myTeam: .federation),
            PlanetListRow(id: 2, name: "C", owner: .orion, armies: 12, flags: 0, scannedBy: [.federation], myTeam: .federation),
        ]
        let mostFirst = rows.sorted(using: KeyPathComparator(\PlanetListRow.armySortValue, order: .reverse))
        XCTAssertEqual(mostFirst.map(\.id), [2, 0, 1])
    }

    func testPlanetList_SortsByOwner_GroupingTheTeams() {
        let rows = [
            PlanetListRow(id: 0, name: "A", owner: .orion, armies: 3, flags: 0, scannedBy: [.roman], myTeam: .roman),
            PlanetListRow(id: 1, name: "B", owner: .federation, armies: 3, flags: 0, scannedBy: [.roman], myTeam: .roman),
            PlanetListRow(id: 2, name: "C", owner: .orion, armies: 3, flags: 0, scannedBy: [], myTeam: .roman),
            PlanetListRow(id: 3, name: "D", owner: .independent, armies: 0, flags: 0, scannedBy: [.roman], myTeam: .roman),
        ]
        let byOwner = rows.sorted(using: KeyPathComparator(\PlanetListRow.ownerSortValue))
        XCTAssertEqual(byOwner.map(\.id), [1, 0, 3, 2])
    }

    // MARK: - Rank window (SSS-351)

    func testRanks_ListAllNineInOrder() {
        XCTAssertEqual(RankTable.rows.map(\.rank), Rank.allCases)
    }

    func testRanks_DIIsRatingsTimesHours() {
        for row in RankTable.rows {
            XCTAssertEqual(row.di, row.hours * row.ratings, accuracy: 0.001, row.rank.description)
        }
    }

    func testRanks_MatchTheClassicServer() {
        // The DI the classic server (and NetrekServerLib's considerPromotion)
        // asks for each step up.
        XCTAssertEqual(RankTable.rows.map(\.di), [0, 2, 8, 24, 60, 100, 150, 210, 320])
        XCTAssertEqual(RankTable.rows.map(\.ratings), [0, 1, 2, 3, 4, 5, 6, 7, 8])
    }

    func testRanks_HoursPlayedComeFromTenthsOfASecond() {
        XCTAssertEqual(RankTable.hoursPlayed(tournamentTicks: 36000 * 3 / 2), 1.5, accuracy: 0.0001)
        XCTAssertEqual(RankTable.hoursPlayed(tournamentTicks: 0), 0)
    }

    func testRanks_ExplainedInPlainWords() {
        XCTAssertFalse(RankTable.explanation.isEmpty)
        for line in RankTable.explanation {
            XCTAssertFalse(line.contains("\u{2014}"), "no em dashes")
        }
    }
}

/// L, P and U, as in COW (SSS-350, SSS-351).
final class GameListKeysTests: XCTestCase {

    private var keymap: KeymapController!
    private var state: MockGameStateProvider!

    override func setUp() {
        super.setUp()
        state = MockGameStateProvider(gameState: .gameActive)
        keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.gameStateProvider = state
    }

    override func tearDown() {
        keymap = nil
        state = nil
        super.tearDown()
    }

    func testDefaultKeys_LPU() {
        XCTAssertEqual(keymap.keymap[.LKey], .playerList)
        XCTAssertEqual(keymap.keymap[.PKey], .planetList)
        XCTAssertEqual(keymap.keymap[.UKey], .rankList)
        XCTAssertEqual(keymap.keymap[.lKey], .lockDestination, "l still locks")
        XCTAssertEqual(keymap.keymap[.pKey], .fireLaser, "p still fires the laser")
        XCTAssertEqual(keymap.keymap[.uKey], .toggleShields, "u still works the shields")
    }

    func testDefaultKeys_SurviveAReset() {
        keymap.resetKeymaps()
        XCTAssertEqual(keymap.keymap[.PKey], .planetList)
    }

    private func expectList(_ list: GameList) -> XCTestExpectation {
        expectation(forNotification: .gameListRequested, object: nil) { note in
            (note.object as? GameList) == list
        }
    }

    func testKeys_AskForTheirList() {
        let asked = [expectList(.players), expectList(.planets), expectList(.ranks)]
        keymap.execute(.LKey, location: nil)
        keymap.execute(.PKey, location: nil)
        keymap.execute(.UKey, location: nil)
        wait(for: asked, timeout: 2)
    }

    func testKeys_WorkWhilePaused() {
        state.isPaused = true
        let asked = expectList(.planets)
        keymap.execute(.PKey, location: nil)
        wait(for: [asked], timeout: 2)
    }

    func testHelp_ListsTheThreeKeys() {
        let rows = KeyboardControlsList.groups(keymap: keymap.keymap).flatMap(\.rows)
        func input(_ action: String) -> String? { rows.first { $0.action == action }?.input }
        XCTAssertEqual(input("Show or hide the player list"), "Shift-L")
        XCTAssertEqual(input("Open or close the planet list"), "Shift-P")
        XCTAssertEqual(input("Open or close the rank list"), "Shift-U")
    }
}
