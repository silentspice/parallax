//
//  PlayMenuTests.swift
//  ParallaxCoreTests
//
//  The entry screen leads with single-player play (plan §3.1): Tutorial,
//  Missions and Skirmish first, then Play online behind its own screen.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class PlayMenuTests: XCTestCase {

    private var gameStateManager: GameStateManager!
    private var catalog: MissionCatalog!

    override func setUp() {
        super.setUp()
        gameStateManager = GameStateManager()
        catalog = makeCatalog()
    }

    func testMenu_LeadsWithSinglePlayer_ThenPlayOnline() {
        XCTAssertEqual(PlayMenuItem.allCases, [.tutorial, .missions, .skirmish, .playOnline])
    }

    func testLeavingAGame_LandsOnThePlayMenu() {
        // .noServerSelected is the Play menu; every way out of a game ends there.
        gameStateManager.newGameState(.gameActive)
        gameStateManager.disconnect()
        XCTAssertEqual(gameStateManager.gameScreen, .noServerSelected)
    }

    func testTutorial_OpensTheControlsScreen() {
        PlayMenuItem.tutorial.choose(gameStateManager: gameStateManager, catalog: catalog)
        XCTAssertEqual(gameStateManager.gameScreen, .controls)
    }

    func testFlyTheFirstTutorialMission_OpensItsBriefing() {
        var firstTutorial = MissionFixtures.basicMission(id: "first-steps")
        firstTutorial.tutorialSteps = [MissionFixtures.tutorialStep]
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(missions: [firstTutorial]))
        PlayMenuItem.startFirstTutorialMission(gameStateManager: gameStateManager, catalog: catalog)

        XCTAssertEqual(catalog.activeMission?.id, "first-steps")
        XCTAssertEqual(gameStateManager.gameScreen, .missionBriefing)
    }

    /// The first tutorial mission is the provider's first mission with tutorial steps,
    /// whatever its id.
    func testFlyTheFirstTutorialMission_OpensTheProvidersFirstOne() {
        var first = MissionFixtures.basicMission(id: "first-hop")
        first.tutorialSteps = [MissionFixtures.tutorialStep]
        var second = MissionFixtures.basicMission(id: "second-hop")
        second.tutorialSteps = [MissionFixtures.tutorialStep]
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(
            missions: [MissionFixtures.basicMission(id: "raid"), first, second]))

        PlayMenuItem.startFirstTutorialMission(gameStateManager: gameStateManager, catalog: catalog)
        XCTAssertEqual(catalog.activeMission?.id, "first-hop")
        XCTAssertEqual(catalog.tutorialMissions.map(\.id), ["first-hop", "second-hop"])
        catalog.startMission(second)
        XCTAssertTrue(catalog.isLastTutorialMission)
    }

    func testMissions_OpensMissionSelect() {
        PlayMenuItem.missions.choose(gameStateManager: gameStateManager, catalog: catalog)
        XCTAssertEqual(gameStateManager.gameScreen, .missionSelect)
    }

    func testPlayOnline_OpensTheServerList() {
        PlayMenuItem.playOnline.choose(gameStateManager: gameStateManager, catalog: catalog)
        XCTAssertEqual(gameStateManager.gameScreen, .playOnline)
    }

    func testSkirmish_OpensItsSetup() {
        XCTAssertTrue(PlayMenuItem.skirmish.isAvailable)
        PlayMenuItem.skirmish.choose(gameStateManager: gameStateManager, catalog: catalog)
        XCTAssertEqual(gameStateManager.gameScreen, .skirmishSetup)
    }

    func testEveryAvailableItem_HasATitleAndAOneLineDescription() {
        for item in PlayMenuItem.allCases {
            XCTAssertFalse(item.title.isEmpty, "\(item)")
            XCTAssertFalse(item.subtitle(in: Self.ladder(15), about: Self.about).isEmpty, "\(item)")
            XCTAssertFalse(item.subtitle(in: Self.ladder(15), about: Self.about).contains("\n"), "\(item)")
        }
    }

    /// A ladder of `count` missions whose first is a tutorial mission called "First Hop" and whose last is
    /// "Long Haul".
    static func ladder(_ count: Int) -> [ClientMission] {
        (0..<count).map { index in
            var mission = MissionFixtures.basicMission(id: "m\(index)", title: index == 0 ? "First Hop"
                                                       : index == count - 1 ? "Long Haul" : "Mission \(index)")
            if index == 0 { mission.tutorialSteps = [MissionFixtures.tutorialStep] }
            return mission
        }
    }

    /// The studio's phrases come from its `appAbout` (the provider), so no title is changed by the app.
    static let about = AppAbout(summary: "s", body: "b", missionsSpan: "from First Hop to the long haul",
                                tutorialGoal: "your First Hop")

    /// The count comes from the provider's ladder and the phrase from its `appAbout` (SSS-334, SSS-401), so
    /// the open build never claims fifteen missions and names none. The studio's exact lines are held in
    /// StudioWordingTests.
    func testMissionsSubtitle_SaysHowManyMissionsThereAre_WithTheProvidersPhrase() {
        XCTAssertEqual(PlayMenuItem.missions.subtitle(in: Self.ladder(15), about: Self.about),
                       "Fifteen missions, from First Hop to the long haul.", "the phrase is used as written")
        XCTAssertEqual(PlayMenuItem.missions.subtitle(in: Self.ladder(12), about: nil), "Twelve missions.")
    }

    func testMissionsSubtitle_OneMissionIsSingular() {
        XCTAssertEqual(PlayMenuItem.missions.subtitle(in: Self.ladder(1), about: nil), "One mission.")
        XCTAssertEqual(PlayMenuItem.missions.subtitle(in: [], about: nil), "Zero missions.")
    }

    func testTutorialSubtitle_UsesTheProvidersPhrase() {
        XCTAssertEqual(PlayMenuItem.tutorial.subtitle(in: Self.ladder(3), about: Self.about),
                       "The controls for what you are holding, then your First Hop.")
        XCTAssertEqual(PlayMenuItem.tutorial.subtitle(in: Self.ladder(3), about: nil), "The controls for what you are holding.")
    }

    /// Apple TV focus runs top to bottom over the rows that are there, so
    /// the starfield nudge starts at the first row shown (SSS-249).
    func testFocusOrder_FollowsTheRowsShown() {
        let open = PlayMenuFocus(singlePlayerCount: 0)
        XCTAssertEqual(open.playOnline, 0)
        XCTAssertEqual(open.bottomRow, [1, 2, 3, 4])
        XCTAssertEqual(open.count, 5)

        let full = PlayMenuFocus(singlePlayerCount: 3)
        XCTAssertEqual(full.playOnline, 3)
        XCTAssertEqual(full.bottomRow, [4, 5, 6, 7])
        XCTAssertEqual(full.count, 8)
    }

    func testMissionsSubtitle_UsesTheCatalogsCount() {
        XCTAssertEqual(catalog.ladder.count, catalog.provider.missions.count)
    }
}
