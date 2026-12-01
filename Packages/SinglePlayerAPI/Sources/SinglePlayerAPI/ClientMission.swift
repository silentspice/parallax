//
//  ClientMission.swift
//  SinglePlayerAPI
//
//  A mission as the app shows it. The provider fills in its tutorial,
//  briefing controls, paid flag and badge (SSS-334); no engine type here.
//

import Foundation
import NetrekProtocol

public struct ClientMission: Identifiable {
    public let id: String
    public let title: String
    public let briefing: String
    public let debriefing: String
    public let shipName: String
    public let teamName: String
    public let shipType: ShipType
    public let team: Team
    public let difficulty: MissionDifficulty
    public let objectiveDescriptions: [String]
    public let unlockRequirement: String?
    public let timeLimit: TimeInterval?

    /// The prompts shown during this mission; empty for all but the
    /// tutorial (SSS-195). Set by the single-player provider.
    public var tutorialSteps: [TutorialStep] = []
    /// Controls the briefing names beyond the tutorial's (SSS-276). Set by
    /// the single-player provider.
    public var missionControls: [ControlAction] = []
    /// The mission needs the one-time unlock (SSS-328). Set by the provider,
    /// so the open code names no paid mission.
    public var isPaid = false
    /// The badge the mission list shows beside it (SSS-252), and the one
    /// finishing it earns, Starbase Captain aside (any starbase mission
    /// earns that). Set by the provider.
    public var badge: MissionBadge?

    public init(id: String, title: String, briefing: String, debriefing: String,
                shipName: String, teamName: String, shipType: ShipType, team: Team,
                difficulty: MissionDifficulty, objectiveDescriptions: [String],
                unlockRequirement: String?, timeLimit: TimeInterval?,
                tutorialSteps: [TutorialStep] = [], missionControls: [ControlAction] = [],
                isPaid: Bool = false, badge: MissionBadge? = nil) {
        self.id = id
        self.title = title
        self.briefing = briefing
        self.debriefing = debriefing
        self.shipName = shipName
        self.teamName = teamName
        self.shipType = shipType
        self.team = team
        self.difficulty = difficulty
        self.objectiveDescriptions = objectiveDescriptions
        self.unlockRequirement = unlockRequirement
        self.timeLimit = timeLimit
        self.tutorialSteps = tutorialSteps
        self.missionControls = missionControls
        self.isPaid = isPaid
        self.badge = badge
    }
}

extension ClientMission {
    /// A tutorial mission: the provider gave it tutorial steps. The open
    /// app finds the tutorial this way, never by id.
    public var isTutorial: Bool { !tutorialSteps.isEmpty }

    /// Every control the tutorial names, in the order it first comes up,
    /// for the briefing.
    public var tutorialControls: [ControlAction] {
        var seen: [ControlAction] = []
        for control in tutorialSteps.flatMap(\.controls) where !seen.contains(control) {
            seen.append(control)
        }
        return seen
    }

    /// Every control the briefing lists, tutorial controls first.
    public var briefingControls: [ControlAction] {
        tutorialControls + missionControls.filter { !tutorialControls.contains($0) }
    }
}
