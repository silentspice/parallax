//
//  MissionFixtures.swift
//  ParallaxTestSupport
//
//  Test helpers for creating ClientMission instances. No engine. Shared by
//  ParallaxCoreTests and ParallaxMissionsAppTests (the folder is in both).
//  The no-argument makeCatalog() is each target's own: the open tests use a
//  fake built-in server, the app-with-real-content tests the real engine.
//

import Foundation
import XCTest
@testable import Parallax
import NetrekProtocol
import SinglePlayerAPI

@MainActor
enum MissionFixtures {

    /// One tutorial step, for a mission the tests mark as the tutorial.
    static let tutorialStep = TutorialStep(prompt: "Turn the ship", controls: [], trigger: .turned)

    /// Creates a basic ClientMission with sensible defaults for testing.
    static func basicMission(
        id: String = "test-mission",
        title: String = "Test Mission",
        briefing: String = "Test briefing",
        debriefing: String = "Test debriefing",
        shipType: NetrekProtocol.ShipType = .cruiser,
        team: NetrekProtocol.Team = .federation,
        difficulty: MissionDifficulty = .beginner,
        unlockRequirement: String? = nil,
        timeLimit: TimeInterval? = nil
    ) -> ClientMission {
        ClientMission(
            id: id,
            title: title,
            briefing: briefing,
            debriefing: debriefing,
            shipName: shipType.description,
            teamName: team.description,
            shipType: shipType,
            team: team,
            difficulty: difficulty,
            objectiveDescriptions: ["Test objective"],
            unlockRequirement: unlockRequirement,
            timeLimit: timeLimit
        )
    }
}

extension XCTestCase {

    /// A `UserDefaults` suite of its own, removed when the test ends, so a test
    /// never reads or writes the progress saved by playing the app (SSS-217).
    func makeScratchDefaults() -> UserDefaults {
        let name = "ParallaxTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    /// A catalog with its own single-player provider (SSS-334).
    @MainActor
    func makeCatalog(provider: any SinglePlayerProvider) -> MissionCatalog {
        MissionCatalog(defaults: makeScratchDefaults(), provider: provider)
    }
}
