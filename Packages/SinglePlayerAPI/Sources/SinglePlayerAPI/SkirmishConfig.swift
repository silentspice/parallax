//
//  SkirmishConfig.swift
//  SinglePlayerAPI
//
//  Skirmish (SSS-198): a battle against robots that goes on until you
//  leave. You pick a team, a ship, how many enemies and how good they are;
//  the enemies fly the same ship for the opposing team and respawn.
//

import Foundation
import NetrekProtocol

public struct SkirmishConfig: Equatable, Codable, Sendable {
    public var team: Team = .federation
    public var ship: ShipType = .cruiser
    public var enemies: Int = 2
    public var difficulty: MissionDifficulty = .intermediate

    public static let missionID = "skirmish"
    public static let teams: [Team] = [.federation, .roman, .kazari, .orion]
    /// The engine has no battlecruiser, and a starbase is not a dogfighter.
    public static let ships: [ShipType] = [.scout, .destroyer, .cruiser, .battleship, .assault]
    public static let enemyCounts = Array(1...4)

    /// The traditional rival: Federation against Roman, Kazari against Orion.
    public var enemyTeam: Team {
        switch team {
        case .federation: return .roman
        case .roman: return .federation
        case .kazari: return .orion
        case .orion: return .kazari
        case .independent, .ogg: return .roman
        }
    }

    public var briefing: String {
        let them = enemies == 1 ? "one \(enemyTeam.description) \(ship.name)" :
            "\(enemies) \(enemyTeam.description) \(ship.name)s"
        let article = "AEIOU".contains(team.description.prefix(1)) ? "an" : "a"
        return "You fly \(article) \(team.description) \(ship.name) against \(them). " +
            "They come back when you destroy them, and so do you. Leave when you've had enough."
    }

    /// Clamps anything a stored or hand-made config got wrong.
    public var valid: SkirmishConfig {
        var config = self
        if !Self.teams.contains(config.team) { config.team = .federation }
        if !Self.ships.contains(config.ship) { config.ship = .cruiser }
        config.enemies = min(max(config.enemies, Self.enemyCounts.first!), Self.enemyCounts.last!)
        return config
    }

    // MARK: - The last setup, remembered

    private enum CodingKeys: String, CodingKey {
        case team, ship, enemies, difficulty
    }

    public init() {}

    /// Reads a saved setup, including one saved before Skirmish used the
    /// mission difficulty names.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        team = try container.decode(Team.self, forKey: .team)
        ship = try container.decode(ShipType.self, forKey: .ship)
        enemies = try container.decode(Int.self, forKey: .enemies)
        let name = try container.decode(String.self, forKey: .difficulty)
        difficulty = MissionDifficulty(skirmishName: name) ?? .intermediate
    }

    private static let defaultsKey = "skirmishConfig"

    public static func load(from defaults: UserDefaults = .standard) -> SkirmishConfig {
        guard let data = defaults.data(forKey: defaultsKey),
              let config = try? JSONDecoder().decode(SkirmishConfig.self, from: data) else {
            return SkirmishConfig()
        }
        return config.valid
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }
}
