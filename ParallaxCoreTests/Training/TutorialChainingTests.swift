//
//  TutorialChainingTests.swift
//  ParallaxCoreTests
//
//  From a mission's results, "Next" goes to the briefing of the mission it
//  unlocks, so the three tutorial missions run one after another without a
//  trip through the list (SSS-196). On the made-up FixtureLadder (SSS-401).
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class TutorialChainingTests: XCTestCase {

    private func catalog(on missionID: String) -> MissionCatalog {
        let catalog = makeCatalog()
        catalog.missions = FixtureLadder.missions()
        catalog.startMission(catalog.missions.first { $0.id == missionID }!)
        return catalog
    }

    func testTheTutorial_ChainsInOrder() {
        XCTAssertEqual(catalog(on: "tut-one").nextMission?.id, "tut-two")
        XCTAssertEqual(catalog(on: "tut-two").nextMission?.id, "tut-three")
    }

    func testTheLastTutorialMission_EndsTheTutorial_AndLeadsOnUpTheLadder() {
        let last = catalog(on: "tut-three")
        XCTAssertTrue(last.isLastTutorialMission)
        XCTAssertNotNil(last.nextMission, "the missions carry on after the tutorial")
        XCTAssertFalse(catalog(on: "tut-two").isLastTutorialMission)
    }

    func testTheTutorialMissions_AreTheFirstThreeRungs() {
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(missions: FixtureLadder.missions()))
        let ids = catalog.tutorialMissions.map(\.id)
        XCTAssertEqual(ids, FixtureLadder.tutorial)
    }

    func testNoMission_HasNoNext() {
        XCTAssertNil(makeCatalog().nextMission)
    }

    // MARK: - Going on

    func testNext_OpensTheNextBriefing() {
        let stateManager = GameStateManager()
        let connectionManager = ServerConnectionManager()
        connectionManager.gameStateManager = stateManager
        stateManager.connectionManager = connectionManager
        let catalog = catalog(on: "tut-one")
        catalog.gameStateManager = stateManager
        catalog.connectionManager = connectionManager
        catalog.launchMission(catalog.activeMission!)
        spin(until: { [.loginAccepted, .gameActive].contains(stateManager.gameState) })

        catalog.goToNextMission()

        spin(until: { stateManager.gameScreen == .missionBriefing })
        XCTAssertEqual(stateManager.gameScreen, .missionBriefing)
        XCTAssertEqual(catalog.activeMission?.id, "tut-two")
        XCTAssertFalse(stateManager.inTrainingMission)
        XCTAssertFalse(connectionManager.isLocalConnection)
    }

    private func spin(until done: () -> Bool) {
        let deadline = Date().addingTimeInterval(2)
        while !done() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }
}
