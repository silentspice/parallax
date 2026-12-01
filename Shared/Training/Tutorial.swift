//
//  Tutorial.swift
//  Parallax
//
//  The in-mission prompts for the three tutorial missions (SSS-195). Each
//  step names a control and waits until the player has used it, or until an
//  objective is done. The steps themselves are content, in
//  TutorialScript.swift (SSS-334). The Controls screen shows the controls
//  once; these teach them again in the moment.
//
//  Steps watch the ship, not the input, so the same step works with a
//  keyboard, the on-screen controls or a controller: the ship turned, sped up, raised its
//  shields, fired. Input names come from ControlsGuide, so a prompt and the
//  Controls screen always agree.
//

import Foundation
import SinglePlayerAPI

// ControlAction, ShipSnapshot, TutorialTrigger and TutorialStep live in the
// SinglePlayerAPI package (SSS-334); the player's place in the steps is here.

/// Where the player is in a mission's steps.
struct TutorialProgress: Equatable {
    let steps: [TutorialStep]
    private(set) var index = 0
    /// The ship when the current step began; nil until the first look.
    private(set) var start: ShipSnapshot?

    init(steps: [TutorialStep]) {
        self.steps = steps
    }

    var current: TutorialStep? { steps.indices.contains(index) ? steps[index] : nil }
    var isFinished: Bool { current == nil }

    /// Look at the ship; move past every step whose trigger is met, and
    /// skip any step that needs a control the player doesn't have.
    /// Returns whether a step was done (not just skipped).
    @discardableResult
    mutating func update(_ ship: ShipSnapshot, objectivesDone: Int,
                         available: (ControlAction) -> Bool = { _ in true }) -> Bool {
        guard start != nil else {
            start = ship
            return false
        }
        var done = false
        while let step = current, let begun = start {
            if let needed = step.needs, !available(needed) {
                index += 1
            } else if step.trigger.isMet(now: ship, start: begun, objectivesDone: objectivesDone) {
                index += 1
                done = true
            } else {
                break
            }
            start = ship
        }
        return done
    }
}
