//
//  MissionBadgeRuleTests.swift
//  ParallaxCoreTests
//
//  The badge rules on missions of our own (SSS-334): a mission's badge,
//  difficulty and ship class say what it earns, so the open code names no
//  mission.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class MissionBadgeRuleTests: XCTestCase {

    private func mission(_ id: String, _ difficulty: MissionDifficulty = .beginner,
                         ship: ShipType = .cruiser, badge: MissionBadge? = nil) -> ClientMission {
        var mission = MissionFixtures.basicMission(id: id, shipType: ship, difficulty: difficulty)
        mission.badge = badge
        return mission
    }

    private func earned(after ids: [String], in missions: [ClientMission]) -> Set<MissionBadge> {
        var progress = ClientMissionProgress()
        for id in ids { progress.recordCompletion(missionID: id, time: 100, deaths: 1) }
        return MissionBadge.earned(in: progress, missions: missions)
    }

    func testAMissionsOwnBadge_IsEarnedByFinishingIt() {
        let missions = [mission("a", badge: .survivor), mission("b")]
        XCTAssertEqual(earned(after: ["a"], in: missions), [.survivor])
        XCTAssertEqual(earned(after: ["b"], in: missions), [])
    }

    func testAnyStarbaseMission_EarnsStarbaseCaptain() {
        let missions = [mission("a", ship: .starbase, badge: .starbaseCaptain), mission("b", ship: .starbase)]
        XCTAssertEqual(earned(after: ["b"], in: missions), [.starbaseCaptain])
    }

    func testATier_IsEarnedWhenAllItsMissionsAreDone() {
        let missions = [mission("a", .advanced), mission("b", .advanced), mission("c", .expert)]
        XCTAssertEqual(earned(after: ["a"], in: missions), [])
        XCTAssertEqual(earned(after: ["a", "b"], in: missions), [.acePilot])
    }

    func testAnEmptyTier_IsNeverEarned() {
        let missions = [mission("a", .beginner)]
        XCTAssertEqual(earned(after: ["a"], in: missions), [.basicTraining, .fleetCommander])
    }

    func testFleetCommander_CountsTheProvidersMissions() {
        let missions = [mission("a", .advanced), mission("b", .expert)]
        XCTAssertFalse(earned(after: ["a"], in: missions).contains(.fleetCommander))
        XCTAssertTrue(earned(after: ["a", "b"], in: missions).contains(.fleetCommander))
    }

    func testFlawless_NeedsThreeStarsOnEveryMission() {
        let missions = [mission("a", .advanced), mission("b", .expert)]
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "a", time: 100, deaths: 0)
        XCTAssertFalse(MissionBadge.earned(in: progress, missions: missions).contains(.flawless))
        progress.recordCompletion(missionID: "b", time: 100, deaths: 0)
        XCTAssertTrue(MissionBadge.earned(in: progress, missions: missions).contains(.flawless))
    }

    /// Saved progress can hold a mission the provider no longer lists; it
    /// never stands in for one that is still there.
    func testFleetCommanderAndFlawless_CountOnlyTheMissionsInTheList() {
        let missions = [mission("a", .advanced), mission("b", .expert)]
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "a", time: 100, deaths: 0)
        progress.recordCompletion(missionID: "gone", time: 100, deaths: 0)
        let earned = MissionBadge.earned(in: progress, missions: missions)
        XCTAssertFalse(earned.contains(.fleetCommander))
        XCTAssertFalse(earned.contains(.flawless))
    }

    func testWithNoMissions_OnlyTheAnyMissionBadgesCanBeEarned() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "gone", time: 10, deaths: 0)
        XCTAssertEqual(MissionBadge.earned(in: progress, missions: []), [.speedDemon, .perfectionist])
    }
}
