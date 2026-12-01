//
//  MissionRestartTests.swift
//  ParallaxCoreTests
//
//  When the embedded server reports a mission complete, the app must show
//  the results. completeMission needs the mission's start time, which was
//  set only when a mission was picked from the list: Restart Mission
//  (back to the briefing, then Launch) cleared it, so the mission could
//  never complete. Found in an Intermediate mission, 2026-10-11.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class MissionRestartTests: XCTestCase {

    func testLaunchingFromTheList_ThenCompleting_Completes() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "restart-test-1")

        catalog.startMission(mission)
        catalog.launchMission(mission)
        catalog.completeMission(deaths: 0)

        XCTAssertTrue(catalog.lastMissionCompleted)
    }

    func testRestartingFromTheBriefing_ThenCompleting_Completes() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "restart-test-2")

        catalog.startMission(mission)
        catalog.launchMission(mission)
        catalog.returnToMissionBriefing()     // Restart Mission
        catalog.launchMission(mission)        // Launch from the briefing
        catalog.completeMission(deaths: 1)

        XCTAssertTrue(catalog.lastMissionCompleted)
        XCTAssertEqual(catalog.lastDeathCount, 1)
    }

    func testTheCompletionTime_CountsFromLaunch_NotFromPickingTheMission() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "restart-test-3")

        catalog.startMission(mission)
        Thread.sleep(forTimeInterval: 0.3)    // reading the briefing
        catalog.launchMission(mission)
        catalog.completeMission(deaths: 0)

        XCTAssertLessThan(catalog.lastCompletionTime, 0.2)
    }
}
