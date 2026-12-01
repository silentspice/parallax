//
//  SinglePlayerAPITests.swift
//  SinglePlayerAPITests
//
//  The seam's types on their own, with no app and no engine (SSS-334).
//  The app's own tests (ParallaxCoreTests) cover how it uses them.
//

import XCTest
import NetrekProtocol
@testable import SinglePlayerAPI

final class SinglePlayerAPITests: XCTestCase {

    private func mission(_ id: String = "m", _ difficulty: MissionDifficulty = .beginner) -> ClientMission {
        ClientMission(id: id, title: "T", briefing: "", debriefing: "", shipName: "Cruiser",
                      teamName: "Federation", shipType: .cruiser, team: .federation,
                      difficulty: difficulty, objectiveDescriptions: [], unlockRequirement: nil,
                      timeLimit: nil)
    }

    func testAMission_IsFreeWithNoContentUntilTheProviderSaysSo() {
        let plain = mission()
        XCTAssertFalse(plain.isPaid)
        XCTAssertNil(plain.badge)
        XCTAssertEqual(plain.tutorialSteps, [])
        XCTAssertEqual(plain.missionControls, [])
    }

    func testBriefingControls_TutorialFirstThenTheMissionsOwn() {
        var lesson = mission()
        lesson.tutorialSteps = [TutorialStep(prompt: "Fire", controls: [.aim, .torpedo], trigger: .firedTorpedo)]
        lesson.missionControls = [.torpedo, .plasma]
        XCTAssertEqual(lesson.tutorialControls, [.aim, .torpedo])
        XCTAssertEqual(lesson.briefingControls, [.aim, .torpedo, .plasma])
    }

    func testATrigger_IsMetByTheShip() {
        let start = ShipSnapshot()
        var now = ShipSnapshot()
        now.speed = 5
        XCTAssertTrue(TutorialTrigger.speedAtLeast(4).isMet(now: now, start: start, objectivesDone: 0))
        XCTAssertFalse(TutorialTrigger.shieldsUp.isMet(now: now, start: start, objectivesDone: 0))
        XCTAssertTrue(TutorialTrigger.objectivesDone(1).isMet(now: now, start: start, objectivesDone: 1))
    }

    func testObjectiveStatus_Words() {
        let status = ObjectiveStatus(index: 1, count: 2, description: "Hold", secondsRemaining: 72, waiting: false,
                                     restarted: false, targetPlanet: 3,
                                     tally: ObjectiveStatus.Tally(kind: .kills, done: 1, needed: 8))
        XCTAssertEqual(status.clockText, "1:12")
        XCTAssertEqual(status.tallyText, "Kills 1 / 8")
        XCTAssertEqual(status.tallyRemainingText, "7 to go")
        XCTAssertEqual(status.stepText, "Objective 2 of 2")
    }

    func testSkirmish_ClampsABadSetup() {
        var config = SkirmishConfig()
        config.team = .ogg
        config.ship = .starbase
        config.enemies = 9
        XCTAssertEqual(config.valid.team, .federation)
        XCTAssertEqual(config.valid.ship, .cruiser)
        XCTAssertEqual(config.valid.enemies, 4)
        XCTAssertEqual(SkirmishConfig().enemyTeam, .roman)
    }

    func testDifficulty_ReadsTheOldSkirmishNames() {
        XCTAssertEqual(MissionDifficulty(skirmishName: "Ace"), .expert)
        XCTAssertEqual(MissionDifficulty(skirmishName: "Intermediate"), .intermediate)
        XCTAssertNil(MissionDifficulty(skirmishName: "Nope"))
    }

    func testBadges_KeepTheirGameCenterNames() {
        XCTAssertEqual(MissionBadge.allCases.count, 13)
        XCTAssertEqual(MissionBadge.firstFlight.rawValue, "first_flight")
        XCTAssertEqual(MissionBadge.acePilot.title, "Advanced Pilot")
    }

    @MainActor
    func testTheEmptyProvider_HasNothing() {
        let provider = NoSinglePlayerProvider()
        XCTAssertTrue(provider.missions.isEmpty)
        XCTAssertFalse(provider.offersSkirmish)
        XCTAssertNil(provider.skirmishMission(SkirmishConfig()))
        // No sink and no extra packages: the open build sends nothing (SSS-402).
        XCTAssertNil(provider.analyticsSink)
        XCTAssertEqual(provider.packageNotices, [])
    }

    func testMissionDifficulties_ByID() {
        let missions = [mission("easy"), mission("hard", .expert)]
        XCTAssertEqual(MissionBadge.missionIDs(missions, difficulty: .expert), ["hard"])
    }
}
