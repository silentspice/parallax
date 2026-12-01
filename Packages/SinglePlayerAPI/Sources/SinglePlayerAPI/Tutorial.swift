//
//  Tutorial.swift
//  SinglePlayerAPI
//
//  What a tutorial step is (SSS-195): the control it names and what the
//  ship must do. The steps themselves are content, from the provider.
//  Steps watch the ship, not the input, so the same step works with a
//  keyboard, the on-screen controls or a controller.
//

import Foundation

/// A control a prompt can name; ControlsGuide says what it is called for
/// each scheme.
public enum ControlAction: CaseIterable, Sendable {
    case steer, faster, slower, aim, torpedo, phaser, shields, lock, orbit
    /// Named in mission briefings, not tutorial steps (SSS-276).
    case bomb, beamUp, beamDown, plasma
    /// The starbase missions' tractor, and letting go (SSS-21).
    case tractor, beamsOff
}

/// What the tutorial watches, read from the client's universe.
public struct ShipSnapshot: Equatable, Sendable {
    public var direction: Double = 0
    public var speed = 0
    public var shieldsUp = false
    public var orbiting = false
    public var planetLock = false
    public var torpedoesInFlight = 0
    public var phaserFiring = false
    /// Planets within `TutorialTrigger.nearDistance`, by name.
    public var nearPlanets: Set<String> = []

    public init(direction: Double = 0, speed: Int = 0, shieldsUp: Bool = false, orbiting: Bool = false,
                planetLock: Bool = false, torpedoesInFlight: Int = 0, phaserFiring: Bool = false,
                nearPlanets: Set<String> = []) {
        self.direction = direction
        self.speed = speed
        self.shieldsUp = shieldsUp
        self.orbiting = orbiting
        self.planetLock = planetLock
        self.torpedoesInFlight = torpedoesInFlight
        self.phaserFiring = phaserFiring
        self.nearPlanets = nearPlanets
    }
}

public indirect enum TutorialTrigger: Equatable, Sendable {
    /// More than about 20° from the heading when the step began.
    case turned
    /// At this warp or faster.
    case speedAtLeast(Int)
    case shieldsUp
    case orbiting
    case lockedOnPlanet
    case firedTorpedo
    case firedPhaser
    case nearPlanet(String)
    /// The mission's objectives done so far reached this count.
    case objectivesDone(Int)
    case any([TutorialTrigger])

    /// In the client's coordinates, a tenth of the engine's: 8000 there.
    public static let nearDistance = 800
    public static let turnRadians = 0.35

    /// Whether the player has done it. `start` is the ship when the step
    /// began, so "turned" is measured from there.
    public func isMet(now: ShipSnapshot, start: ShipSnapshot, objectivesDone done: Int) -> Bool {
        switch self {
        case .turned:
            let turn = abs(remainder(now.direction - start.direction, 2 * Double.pi))
            return turn > Self.turnRadians
        case .speedAtLeast(let warp):
            return now.speed >= warp
        case .shieldsUp:
            return now.shieldsUp
        case .orbiting:
            return now.orbiting
        case .lockedOnPlanet:
            return now.planetLock
        case .firedTorpedo:
            return now.torpedoesInFlight > 0
        case .firedPhaser:
            return now.phaserFiring
        case .nearPlanet(let name):
            return now.nearPlanets.contains(name)
        case .objectivesDone(let count):
            return done >= count
        case .any(let triggers):
            return triggers.contains { $0.isMet(now: now, start: start, objectivesDone: done) }
        }
    }
}

public struct TutorialStep: Equatable, Sendable {
    /// What to do, in a few words: "Speed up".
    public let prompt: String
    /// The controls to name under it.
    public let controls: [ControlAction]
    public let trigger: TutorialTrigger
    /// The control the step can't be done without. A scheme that lacks it
    /// skips the step rather than stalling on it. (A standard controller
    /// had no Lock until the RT quick menu came to the Mac and iPad, SSS-21.)
    public var needs: ControlAction?

    public init(prompt: String, controls: [ControlAction], trigger: TutorialTrigger, needs: ControlAction? = nil) {
        self.prompt = prompt
        self.controls = controls
        self.trigger = trigger
        self.needs = needs
    }
}
