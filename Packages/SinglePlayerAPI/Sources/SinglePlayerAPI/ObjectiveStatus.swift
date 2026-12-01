//
//  ObjectiveStatus.swift
//  SinglePlayerAPI
//
//  The current objective, for the HUD.
//

import Foundation

/// The current mission objective, as the embedded server reports it once a
/// second (the engine's ObjectiveProgress), for the HUD (SSS-22).
public struct ObjectiveStatus: Equatable, Sendable {
    public let index: Int
    public let count: Int
    public let description: String
    /// Seconds left on a timed objective whose clock is running.
    public let secondsRemaining: Int?
    /// A timed objective whose clock is stopped until the player acts.
    public let waiting: Bool
    /// The clock just went back to the start.
    public let restarted: Bool
    /// The planet the objective names, which the map marks (SSS-240); nil
    /// for an objective that names none.
    public var targetPlanet: Int?
    /// A counted objective's progress (SSS-275): kills so far of 8, armies
    /// delivered of 10; nil for one that isn't counted.
    public var tally: Tally?

    public struct Tally: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case kills, armiesDelivered }
        public let kind: Kind
        public let done: Int
        public let needed: Int

        public init(kind: Kind, done: Int, needed: Int) {
            self.kind = kind
            self.done = done
            self.needed = needed
        }
    }

    /// "1:12" while a timed objective's clock runs, "Clock stopped" while it
    /// waits, nil for an untimed objective.
    public var clockText: String? {
        if waiting { return "Clock stopped" }
        guard let seconds = secondsRemaining else { return nil }
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// "Kills 1 / 8" or "Armies delivered 3 / 10" for a counted objective.
    public var tallyText: String? {
        guard let tally else { return nil }
        let label = tally.kind == .kills ? "Kills" : "Armies delivered"
        return "\(label) \(tally.done) / \(tally.needed)"
    }

    /// What is still to do: "7 to go"; nil once none are left or uncounted.
    public var tallyRemainingText: String? {
        guard let tally, tally.needed > tally.done else { return nil }
        return "\(tally.needed - tally.done) to go"
    }

    /// "Objective 2 of 2", when the mission has more than one.
    public var stepText: String? {
        count > 1 ? "Objective \(index + 1) of \(count)" : nil
    }

    public init(index: Int, count: Int, description: String, secondsRemaining: Int?, waiting: Bool,
                restarted: Bool, targetPlanet: Int? = nil, tally: Tally? = nil) {
        self.index = index
        self.count = count
        self.description = description
        self.secondsRemaining = secondsRemaining
        self.waiting = waiting
        self.restarted = restarted
        self.targetPlanet = targetPlanet
        self.tally = tally
    }
}
