//
//  TutorialTests.swift
//  ParallaxCoreTests
//
//  The tutorial prompts (SSS-195): each step waits for the ship to do what
//  it asks, skips what the player's controls can't do, and names controls
//  the same way the Controls screen does. The real script's steps are checked in
//  ParallaxMissions/AppTests (TutorialScriptTests, SSS-401).
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class TutorialTests: XCTestCase {

    private let still = ShipSnapshot()

    // MARK: - Triggers

    func testTurned_NeedsMoreThanASmallNudge() {
        var turned = still
        turned.direction = 0.2
        XCTAssertFalse(TutorialTrigger.turned.isMet(now: turned, start: still, objectivesDone: 0))
        turned.direction = 0.6
        XCTAssertTrue(TutorialTrigger.turned.isMet(now: turned, start: still, objectivesDone: 0))
    }

    func testTurned_CountsTheShortWayRound() {
        var start = still, now = still
        start.direction = 0.1
        now.direction = 2 * Double.pi - 0.1
        XCTAssertFalse(TutorialTrigger.turned.isMet(now: now, start: start, objectivesDone: 0),
                       "0.1 to 6.18 radians is a 0.2 radian turn, not a full circle")
    }

    func testEachShipTrigger_ReadsItsState() {
        var ship = still
        ship.speed = 4
        ship.shieldsUp = true
        ship.orbiting = true
        ship.planetLock = true
        ship.torpedoesInFlight = 1
        ship.phaserFiring = true
        ship.nearPlanets = ["Altair"]
        let triggers: [TutorialTrigger] = [.speedAtLeast(4), .shieldsUp, .orbiting, .lockedOnPlanet,
                                           .firedTorpedo, .firedPhaser, .nearPlanet("Altair")]
        for trigger in triggers {
            XCTAssertTrue(trigger.isMet(now: ship, start: still, objectivesDone: 0), "\(trigger)")
            XCTAssertFalse(trigger.isMet(now: still, start: still, objectivesDone: 0), "\(trigger)")
        }
    }

    func testObjectivesDone_AndAny() {
        XCTAssertFalse(TutorialTrigger.objectivesDone(1).isMet(now: still, start: still, objectivesDone: 0))
        XCTAssertTrue(TutorialTrigger.objectivesDone(1).isMet(now: still, start: still, objectivesDone: 1))
        XCTAssertTrue(TutorialTrigger.any([.shieldsUp, .objectivesDone(1)])
            .isMet(now: still, start: still, objectivesDone: 1))
    }

    // MARK: - Progress

    private let steps = [
        TutorialStep(prompt: "Turn", controls: [.steer], trigger: .turned, needs: .steer),
        TutorialStep(prompt: "Phaser", controls: [.phaser], trigger: .firedPhaser, needs: .phaser),
        TutorialStep(prompt: "Arrive", controls: [], trigger: .objectivesDone(1)),
    ]

    func testTheFirstLook_OnlyRecordsWhereTheShipStarts() {
        var progress = TutorialProgress(steps: steps)
        var turned = still
        turned.direction = 1

        XCTAssertFalse(progress.update(turned, objectivesDone: 0))
        XCTAssertEqual(progress.current?.prompt, "Turn", "turning is measured from the first look")
    }

    func testAStep_FinishesWhenItsTriggerIsMet() {
        var progress = TutorialProgress(steps: steps)
        progress.update(still, objectivesDone: 0)
        var turned = still
        turned.direction = 1

        XCTAssertTrue(progress.update(turned, objectivesDone: 0))
        XCTAssertEqual(progress.current?.prompt, "Phaser")
    }

    func testAStepTheControlsCantDo_IsSkipped() {
        var progress = TutorialProgress(steps: Array(steps.dropFirst()))
        progress.update(still, objectivesDone: 0)

        let done = progress.update(still, objectivesDone: 0, available: { $0 != .phaser })

        XCTAssertFalse(done, "a skipped step isn't a done step")
        XCTAssertEqual(progress.current?.prompt, "Arrive")
    }

    func testTheLastStep_FinishesTheTutorial() {
        var progress = TutorialProgress(steps: [steps[2]])
        progress.update(still, objectivesDone: 0)

        progress.update(still, objectivesDone: 1)

        XCTAssertTrue(progress.isFinished)
        XCTAssertNil(progress.current)
    }

    // MARK: - Same words as the Controls screen

    func testTheControlsScreen_UsesTheSameNames() {
        for scheme in [ControlScheme.controller(.onScreen), .controller(.standard), .controller(.tv)] {
            let screen = ControlsGuide.essentials(for: scheme, keymap: [:])
            for action in [ControlAction.steer, .torpedo, .shields] {
                let hint = ControlsGuide.hint(action, scheme: scheme, keymap: [:])
                XCTAssertTrue(screen.contains { $0 == hint }, "\(scheme) \(action)")
            }
        }
    }

    // MARK: - Helpers

    private func defaultKeymap() -> [Control: Command] {
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.setDefaults()
        return keymap.keymap
    }
}
