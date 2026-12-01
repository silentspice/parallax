//
//  MissionCatalogProviderTests.swift
//  ParallaxCoreTests
//
//  The catalog gets its missions, Skirmish and tutorial from the
//  single-player provider, never from the content directly (SSS-334 B2).
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class MissionCatalogProviderTests: XCTestCase {

    private func mission(_ id: String, after requirement: String? = nil) -> ClientMission {
        MissionFixtures.basicMission(id: id, unlockRequirement: requirement)
    }

    func testLoadMissions_TakesTheProvidersMissions() {
        let provider = FakeSinglePlayerProvider(missions: [mission("one"), mission("two", after: "one")])
        let catalog = makeCatalog(provider: provider)
        catalog.loadMissions()
        XCTAssertEqual(catalog.missions.map(\.id), ["one", "two"])
    }

    func testLoadMissions_KeepsMissionsAlreadyLoaded() {
        let provider = FakeSinglePlayerProvider(missions: [mission("one")])
        let catalog = makeCatalog(provider: provider)
        catalog.missions = [mission("mine")]
        catalog.loadMissions()
        XCTAssertEqual(catalog.missions.map(\.id), ["mine"])
    }

    func testLoadMissions_WithNoProviderMissions_StaysEmpty() {
        let catalog = makeCatalog(provider: NoSinglePlayerProvider())
        catalog.loadMissions()
        XCTAssertTrue(catalog.missions.isEmpty)
    }

    func testLaunchSkirmish_AsksTheProvider() {
        let provider = FakeSinglePlayerProvider(skirmish: mission(SkirmishConfig.missionID))
        let catalog = makeCatalog(provider: provider)
        var config = SkirmishConfig()
        config.enemies = 3
        catalog.launchSkirmish(config)
        XCTAssertEqual(provider.skirmishConfigs, [config.valid])
        XCTAssertEqual(catalog.activeMission?.id, SkirmishConfig.missionID)
    }

    func testLaunchSkirmish_WithoutSkirmish_StartsNothing() {
        let catalog = makeCatalog(provider: NoSinglePlayerProvider())
        catalog.launchSkirmish(SkirmishConfig())
        XCTAssertNil(catalog.activeMission)
    }

    func testTutorial_ComesFromTheMission() {
        var tutorial = mission("lesson")
        tutorial.tutorialSteps = [TutorialStep(prompt: "Turn", controls: [.steer], trigger: .turned)]
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(missions: [tutorial]))
        catalog.launchMission(tutorial)
        XCTAssertEqual(catalog.tutorial?.steps.map(\.prompt), ["Turn"])
    }

    func testBriefingControls_AddTheMissionsOwnAfterTheTutorials() {
        var lesson = mission("lesson")
        lesson.tutorialSteps = [TutorialStep(prompt: "Fire", controls: [.aim, .torpedo], trigger: .firedTorpedo)]
        lesson.missionControls = [.torpedo, .plasma]
        XCTAssertEqual(lesson.briefingControls, [.aim, .torpedo, .plasma])
    }

    func testNextMission_FollowsTheProvidersLadder() {
        let provider = FakeSinglePlayerProvider(missions: [mission("one"), mission("two", after: "one")])
        let catalog = makeCatalog(provider: provider)
        catalog.startMission(provider.missions[0])
        XCTAssertEqual(catalog.nextMission?.id, "two")
    }

    // MARK: - Today's content fills the new fields
}
