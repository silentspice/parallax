//
//  MissionBadge.swift
//  SinglePlayerAPI
//
//  The 13 Game Center achievements as in-app badges (SSS-252). Which
//  mission leads to which badge is the content's to say (ClientMission.badge);
//  the app's MissionBadge+Earned has the rules.
//

import Foundation

public enum MissionBadge: String, CaseIterable, Identifiable, Sendable {
    case firstFlight = "first_flight"
    case survivor
    case liberator
    case graduate
    case starbaseCaptain = "starbase_captain"
    case speedDemon = "speed_demon"
    case perfectionist
    case basicTraining = "basic_training"
    case combatReady = "combat_ready"
    case acePilot = "ace_pilot"
    case expertTactician = "expert_tactician"
    case fleetCommander = "fleet_commander"
    case flawless

    public var id: String { rawValue }

    // The Game Center achievement id is the studio's prefix and `rawValue`
    // (the app's GameCenterIDs, SSS-392); this package names no studio.

    /// Image set name in the asset catalogs.
    public var assetName: String { "Badge-" + rawValue }

    public var title: String {
        switch self {
        case .firstFlight: return "First Flight"
        case .survivor: return "Survivor"
        case .liberator: return "Liberator"
        case .graduate: return "Graduate"
        case .starbaseCaptain: return "Starbase Captain"
        case .speedDemon: return "Speed Demon"
        case .perfectionist: return "Perfectionist"
        case .basicTraining: return "Basic Training"
        case .combatReady: return "Combat Ready"
        case .acePilot: return "Advanced Pilot"
        case .expertTactician: return "Expert Tactician"
        case .fleetCommander: return "Fleet Commander"
        case .flawless: return "Flawless"
        }
    }

    // MARK: - Rules shared with the Game Center reports

    // Which mission leads to which badge is the content's to say: each
    // ClientMission carries `badge`, and its difficulty and ship class do
    // the rest (SSS-334). No mission id is named here.

    /// Seconds under which a completion earns Speed Demon.
    public static let speedDemonLimit: TimeInterval = 60

    /// The ids of the missions of one difficulty, in ladder order.
    public static func missionIDs(_ missions: [ClientMission], difficulty: MissionDifficulty) -> [String] {
        missions.filter { $0.difficulty == difficulty }.map(\.id)
    }
}
