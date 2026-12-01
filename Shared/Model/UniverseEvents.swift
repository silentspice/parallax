//
//  UniverseEvents.swift
//  Parallax
//
//  Turns NetrekProtocol's universe events into Parallax's sounds and game
//  state changes. Before the package (SSS-281) the model did this itself.
//

import Foundation
import NetrekProtocol

/// NetrekProtocol reports these on the main queue (PacketAnalyzer runs on
/// the main actor), which the @preconcurrency conformance checks.
@MainActor
final class UniverseEvents: @preconcurrency UniverseEventDelegate {
    static let shared = UniverseEvents()

    weak var gameStateManager: GameStateManager?

    func universeServerReadyForOutfit(_ universe: Universe) {
        gameStateManager?.serverReadyForOutfit()
    }

    func universeMyShipDestroyed(_ universe: Universe) {
        guard gameStateManager?.inTrainingMission != true else { return }
        // Read now: the killer's slot may hold someone else later (SSS-310).
        gameStateManager?.shipDied(reason: DeathReason.read(from: universe))
        // The reason comes in SP_YOU, which the server sends after the
        // status change and which can land in a later read. Read it again
        // once it has surely arrived; the server sends many updates a second.
        if let count = gameStateManager?.deathCount {
            DispatchQueue.main.asyncAfter(deadline: .now() + DeathReason.rereadDelay) { [weak self] in
                self?.gameStateManager?.updateDeathReason(DeathReason.read(from: universe), forDeath: count)
            }
        }
        gameStateManager?.newGameState(.loginAccepted)
    }

    func universe(_ universe: Universe, playerExploded player: Player, distance: Int) {
        let volume = 1 - (Float(distance) / NetrekMath.displayDistanceFloat)
        if volume > 0 {
            SoundController.soundController.play(sound: .explosion, volume: volume)
        }
    }

    func universe(_ universe: Universe, torpedoNearby torpedo: Torpedo, distance: Int) {
        let volume = 1.0 - (4.0 * Float(distance) / NetrekMath.displayDistanceFloat)
        SoundController.soundController.play(sound: .torpedo, volume: volume)
    }

    func universe(_ universe: Universe, plasmaNearby plasma: Plasma, distance: Int) {
        let volume = 1.0 - (3.0 * Float(distance) / NetrekMath.displayDistanceFloat)
        SoundController.soundController.play(sound: .plasma, volume: volume)
    }

    func universe(_ universe: Universe, laserFired laser: Laser, distance: Int) {
        let volume = 1.0 - (2.0 * Float(distance) / NetrekMath.displayDistanceFloat)
        SoundController.soundController.play(sound: .laser, volume: volume)
    }

    /// The message sound (SSS-360): GameSounds decides which messages sound.
    func universe(_ universe: Universe, receivedMessage message: ReceivedMessage) {
        let isLocalGame = gameStateManager?.isLocalGame ?? false
        GameSounds.shared.received(message, me: universe.me, isLocalGame: isLocalGame)
    }

    /// A distress call in Parallax's own words (SSS-349).
    func universe(_ universe: Universe, receivedDistress distress: Distress, message: ReceivedMessage) {
        ChatSafety.shared.showDistress(distress, message: message, in: universe)
    }
}

@MainActor
extension Universe {
    /// Routes this universe's events to the game state manager and to sound.
    func wireGameStateManager(_ manager: GameStateManager) {
        UniverseEvents.shared.gameStateManager = manager
        eventDelegate = UniverseEvents.shared
    }
}

/// MessagesController asks the game state before sending a MAYDAY or an
/// escort request. Its callers are on the main actor.
extension GameStateManager: @preconcurrency GameStateSource {}

// MARK: - Why the ship died (SSS-310)

/// The plain sentence for a classic `whydead` code, so a death online never
/// looks like a dropped connection. Codes and wording follow
/// docs/server-reasons.md, read against the classic server.
enum DeathReason {

    /// How long after a death the reason is read again.
    static let rereadDelay: TimeInterval = 0.5

    /// The sentence for my own last death, from the universe as it is now.
    @MainActor
    static func read(from universe: Universe) -> String? {
        let me = universe.players[universe.me]
        return sentence(whyDead: me.whyDead ?? 0, whoDead: me.whoDead ?? -1, universe: universe)
    }

    /// Who `whoDead` names, read from the universe at the moment of death.
    @MainActor
    static func sentence(whyDead: Int, whoDead: Int, universe: Universe) -> String? {
        let player = universe.players.indices.contains(whoDead) ? universe.players[whoDead] : nil
        let planet = universe.planets.indices.contains(whoDead) ? universe.planets[whoDead] : nil
        let killer = player.flatMap {
            killerName(name: $0.name, team: $0.team, slot: $0.playerId, slotInUse: $0.slotStatus != .free)
        }
        return sentence(whyDead: whyDead, killer: killer, planet: planet?.name,
                        winningTeam: player?.team.description)
    }

    /// "Lismond (R3)": the name with the classic team letter and slot. Nil
    /// when the killer has already left (a free slot or no name), so the
    /// sentence leaves them out rather than reading "from  (I3)".
    static func killerName(name: String, team: Team, slot: Int, slotInUse: Bool = true) -> String? {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard slotInUse, !name.isEmpty else { return nil }
        return "\(name) (\(NetrekMath.slotLabel(team: team, slot: slot)))"
    }

    /// Nil for KLOGIN (0): no death yet.
    static func sentence(whyDead: Int, killer: String?, planet: String?, winningTeam: String?) -> String? {
        let by = killer.map { " from \($0)" } ?? ""
        switch whyDead {
        case 0:
            return nil
        case 1:
            return "The server removed you from the game."
        case 2, 16:
            return "A torpedo\(by) destroyed your ship."
        case 3:
            return "A laser\(by) destroyed your ship."
        case 4:
            if let planet { return "The defenses of \(planet) destroyed your ship." }
            return "Planet defenses destroyed your ship."
        case 5, 17:
            if let killer { return "The explosion of \(killer)'s ship destroyed yours." }
            return "A nearby ship exploded and destroyed yours."
        case 6:
            return "The server shut down."
        case 7:
            if let winningTeam { return "\(winningTeam) conquered the galaxy. The game has restarted." }
            return "A team conquered the galaxy. The game has restarted."
        case 8:
            return "Ghostbusted: the server lost contact with this app."
        case 9:
            return "Your team lost its last planet. Choose a team to keep playing."
        case 10:
            return "The server reset your ship."
        case 11, 18:
            return "A plasma torpedo\(by) destroyed your ship."
        case 12:
            return "The tournament game has ended."
        case 13:
            return "The game is over."
        case 14:
            return "A new game is starting. Your ship has been reset."
        case 15:
            return "This server does not accept the Parallax app."
        default:
            return "Your ship was destroyed (reason \(whyDead))."
        }
    }
}
