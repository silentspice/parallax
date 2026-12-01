//
//  FixtureLadder.swift
//  ParallaxTestSupport
//
//  A made-up mission ladder with the same shape as the App Store build's (SSS-401): three Beginner
//  tutorial missions, four Intermediate, five Advanced and three Expert, each unlocked by the one before,
//  the Advanced and Expert ones paid. Tests of the open rules (locks, Next, the tutorial chain, the unlock)
//  use it, so they run with the open-source stub and name none of the real missions. The real ladder is
//  checked against the same shape in ParallaxMissions/AppTests.
//

import Foundation
import SinglePlayerAPI

enum FixtureLadder {
    static let tutorial = ["tut-one", "tut-two", "tut-three"]
    static let intermediate = ["mid-one", "mid-two", "mid-three", "mid-four"]
    static let advanced = ["adv-one", "adv-two", "adv-three", "adv-four", "adv-five"]
    static let expert = ["exp-one", "exp-two", "exp-three"]

    static var ids: [String] { tutorial + intermediate + advanced + expert }
    static var paid: [String] { advanced + expert }
    static var free: [String] { tutorial + intermediate }
    /// The first paid mission, which buying opens at once.
    static var firstPaid: String { advanced[0] }
    /// The last Intermediate mission, after which the unlock is offered.
    static var lastIntermediate: String { intermediate[intermediate.count - 1] }

    /// The missions in ladder order.
    @MainActor
    static func missions() -> [ClientMission] {
        var previous: String?
        return ids.map { id in
            let difficulty: MissionDifficulty = tutorial.contains(id) ? .beginner
                : intermediate.contains(id) ? .intermediate : advanced.contains(id) ? .advanced : .expert
            var mission = MissionFixtures.basicMission(id: id, title: "Fixture \(id)", difficulty: difficulty,
                                                       unlockRequirement: previous)
            if tutorial.contains(id) { mission.tutorialSteps = [MissionFixtures.tutorialStep] }
            mission.isPaid = paid.contains(id)
            previous = id
            return mission
        }
    }
}
