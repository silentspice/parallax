//
//  MissionDifficulty.swift
//  SinglePlayerAPI
//
//  The four tiers of the training ladder, also Skirmish's robot skill.
//  Their colours are the app's (MissionDifficulty+Color).
//

import Foundation

public enum MissionDifficulty: String, CaseIterable, Codable, Sendable {
    case beginner = "Beginner"
    case intermediate = "Intermediate"
    case advanced = "Advanced"
    case expert = "Expert"
}

extension MissionDifficulty {
    /// Skirmish once named its tiers Easy, Medium, Hard and Ace. Skirmish now
    /// uses the mission names (SSS-245), so a setup saved under the old names
    /// still loads.
    public init?(skirmishName: String) {
        if let difficulty = MissionDifficulty(rawValue: skirmishName) {
            self = difficulty
            return
        }
        switch skirmishName {
        case "Easy": self = .beginner
        case "Medium": self = .intermediate
        case "Hard": self = .advanced
        case "Ace": self = .expert
        default: return nil
        }
    }
}
