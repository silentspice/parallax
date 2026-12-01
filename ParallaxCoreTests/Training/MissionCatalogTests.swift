//
//  MissionCatalogTests.swift
//  ParallaxCoreTests
//
//  Tests for MissionCatalog — mission state management and progression.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class MissionCatalogTests: XCTestCase {

    // MARK: - Initial State

    @MainActor
    func testInitialState_NoActiveMission() {
        let catalog = makeCatalog()

        XCTAssertNil(catalog.activeMission)
    }

    @MainActor
    func testInitialState_NoMissionStartTime() {
        let catalog = makeCatalog()

        XCTAssertNil(catalog.missionStartTime)
    }

    @MainActor
    func testInitialState_EmptyMissions() {
        let catalog = makeCatalog()

        XCTAssertTrue(catalog.missions.isEmpty)
    }

    @MainActor
    func testInitialState_LastMissionCompletedFalse() {
        let catalog = makeCatalog()

        XCTAssertFalse(catalog.lastMissionCompleted)
    }

    @MainActor
    func testInitialState_NoBannerText() {
        let catalog = makeCatalog()

        XCTAssertNil(catalog.missionBannerText)
    }

    // MARK: - startMission

    @MainActor
    func testStartMission_SetsActiveMission() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "test-1")

        catalog.startMission(mission)

        XCTAssertEqual(catalog.activeMission?.id, "test-1")
    }

    @MainActor
    func testStartMission_SetsMissionStartTime() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission()

        catalog.startMission(mission)

        XCTAssertNotNil(catalog.missionStartTime)
    }

    // MARK: - completeMission

    @MainActor
    func testCompleteMission_RecordsProgress() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "complete-test")
        catalog.startMission(mission)

        catalog.completeMission(deaths: 1)

        XCTAssertTrue(catalog.progress.completedMissions.contains("complete-test"))
    }

    @MainActor
    func testCompleteMission_SetsLastMissionCompletedTrue() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.completeMission(deaths: 0)

        XCTAssertTrue(catalog.lastMissionCompleted)
    }

    @MainActor
    func testCompleteMission_RecordsDeathCount() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.completeMission(deaths: 3)

        XCTAssertEqual(catalog.lastDeathCount, 3)
    }

    @MainActor
    func testCompleteMission_RecordsCompletionTime() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.completeMission(deaths: 0)

        XCTAssertGreaterThanOrEqual(catalog.lastCompletionTime, 0)
    }

    @MainActor
    func testCompleteMission_WithNoActiveMission_DoesNothing() {
        let catalog = makeCatalog()

        catalog.completeMission(deaths: 0)

        XCTAssertFalse(catalog.lastMissionCompleted,
                       "Should not mark completed without active mission")
    }

    // MARK: - failMission

    @MainActor
    func testFailMission_SetsLastMissionCompletedFalse() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.failMission(deaths: 2)

        XCTAssertFalse(catalog.lastMissionCompleted)
    }

    @MainActor
    func testFailMission_DoesNotRecordInProgress() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "fail-test")
        catalog.startMission(mission)

        catalog.failMission(deaths: 2)

        XCTAssertFalse(catalog.progress.completedMissions.contains("fail-test"),
                       "Failed mission should not be recorded as completed")
    }

    @MainActor
    func testFailMission_RecordsDeathCount() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.failMission(deaths: 5)

        XCTAssertEqual(catalog.lastDeathCount, 5)
    }

    // MARK: - endMission

    @MainActor
    func testEndMission_ClearsActiveMission() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.endMission()

        XCTAssertNil(catalog.activeMission)
    }

    @MainActor
    func testEndMission_ClearsMissionStartTime() {
        let catalog = makeCatalog()
        catalog.startMission(MissionFixtures.basicMission())

        catalog.endMission()

        XCTAssertNil(catalog.missionStartTime)
    }

    // MARK: - Ladder unlock (through completionStatus)

    @MainActor
    func testLadder_NoRequirement_IsOpen() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(unlockRequirement: nil)

        XCTAssertEqual(catalog.completionStatus(mission), .available)
    }

    @MainActor
    func testLadder_RequirementMet_IsOpen() {
        let catalog = makeCatalog()
        catalog.progress.completedMissions.insert("prereq")
        let mission = MissionFixtures.basicMission(unlockRequirement: "prereq")

        XCTAssertEqual(catalog.completionStatus(mission), .available)
    }

    @MainActor
    func testLadder_RequirementNotMet_IsLocked() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(unlockRequirement: "missing-prereq")

        XCTAssertEqual(catalog.completionStatus(mission), .locked)
    }

    // MARK: - completionStatus

    @MainActor
    func testCompletionStatus_Locked() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(unlockRequirement: "not-done")

        let status = catalog.completionStatus(mission)

        if case .locked = status {
            // Expected
        } else {
            XCTFail("Expected .locked, got \(status)")
        }
    }

    @MainActor
    func testCompletionStatus_Available() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(unlockRequirement: nil)

        let status = catalog.completionStatus(mission)

        if case .available = status {
            // Expected
        } else {
            XCTFail("Expected .available, got \(status)")
        }
    }

    @MainActor
    func testCompletionStatus_Completed() {
        let catalog = makeCatalog()
        catalog.progress.completedMissions.insert("done-mission")
        catalog.progress.bestDeathCounts["done-mission"] = 0
        let mission = MissionFixtures.basicMission(id: "done-mission")

        let status = catalog.completionStatus(mission)

        if case .completed(let stars) = status {
            XCTAssertEqual(stars, 3, "0 deaths should give 3 stars")
        } else {
            XCTFail("Expected .completed, got \(status)")
        }
    }

    // MARK: - launchMission

    @MainActor
    func testLaunchMission_SetsPreferredShip() {
        let catalog = makeCatalog()
        let gsm = GameStateManager()
        catalog.gameStateManager = gsm
        let mission = MissionFixtures.basicMission(shipType: .battleship)

        catalog.launchMission(mission)

        XCTAssertEqual(gsm.preferredShip, .battleship)
    }

    @MainActor
    func testLaunchMission_SetsPreferredTeam() {
        let catalog = makeCatalog()
        let gsm = GameStateManager()
        catalog.gameStateManager = gsm
        let mission = MissionFixtures.basicMission(team: .roman)

        catalog.launchMission(mission)

        XCTAssertEqual(gsm.preferredTeam, .roman)
    }

    // MARK: - Dependencies

    @MainActor
    func testGameStateManager_InitiallyNil() {
        let catalog = makeCatalog()

        XCTAssertNil(catalog.gameStateManager)
    }

    @MainActor
    func testConnectionManager_InitiallyNil() {
        let catalog = makeCatalog()

        XCTAssertNil(catalog.connectionManager)
    }
}

// MARK: - Unlock hint (locked rows)

@MainActor
final class MissionUnlockHintTests: XCTestCase {

    private func ladderCatalog() -> MissionCatalog {
        let catalog = makeCatalog()
        catalog.missions = [
            MissionFixtures.basicMission(id: "a", title: "Alpha"),
            MissionFixtures.basicMission(id: "b", title: "Bravo", unlockRequirement: "a"),
            MissionFixtures.basicMission(id: "c", title: "Charlie", unlockRequirement: "b")
        ]
        return catalog
    }

    func testHint_OnlyOnFirstLockedMission() {
        let catalog = ladderCatalog()

        XCTAssertNil(catalog.unlockHint(for: catalog.missions[0]))
        XCTAssertEqual(catalog.unlockHint(for: catalog.missions[1]), "Finish Alpha to unlock")
        XCTAssertNil(catalog.unlockHint(for: catalog.missions[2]))
    }

    func testHint_MovesOnAfterACompletion() {
        let catalog = ladderCatalog()
        catalog.progress.recordCompletion(missionID: "a", time: 60, deaths: 0)

        XCTAssertNil(catalog.unlockHint(for: catalog.missions[1]))
        XCTAssertEqual(catalog.unlockHint(for: catalog.missions[2]), "Finish Bravo to unlock")
    }

    func testHint_NoneWhenEverythingIsOpen() {
        let catalog = ladderCatalog()
        for id in ["a", "b", "c"] { catalog.progress.recordCompletion(missionID: id, time: 60, deaths: 0) }

        XCTAssertTrue(catalog.missions.allSatisfy { catalog.unlockHint(for: $0) == nil })
    }
}
