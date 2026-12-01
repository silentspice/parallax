//
//  GameSounds.swift
//  Parallax
//
//  The event sounds COW plays that Parallax lacked (SSS-360): red alert,
//  message received, entering a ship and self destruct, plus the volume
//  setting every sound goes through.
//
//  When each plays, read against COW (github.com/quozl/netrek-client-cow):
//  - Red alert: when my alert changes to red (local.c, the border colour
//    switch). COW plays it once per change; we also wait 5 s before another,
//    so an enemy on the edge of red alert range doesn't sound it on every flip.
//  - Entering a ship: each time my ship enters the game (cowmain.c, after
//    the outfit window).
//  - Self destruct: COW plays it on the key press (input.c, Q). We play it
//    when the server sets my self destruct flag, so it follows the server
//    (a second press cancels) and needs no hook in the key handling.
//  - Message: COW plays it when you start typing one and for RCD "%0".
//    Parallax plays it when another player's message reaches me or my team,
//    not for messages to everyone, server notices or my own echo, at most
//    once every 2 s. Never in missions or Skirmish, where nobody chats.
//  - Torpedo and plasma hits: COW plays TORP_HIT_SOUND and PLASMA_HIT_SOUND
//    on the first frame it draws a torpedo or plasma exploding (local.c).
//    We play them when one starts exploding inside the tactical view, once
//    per explosion, softer for other players' weapons than for mine, and at
//    most one of each kind every 0.1 s, so a spread of torpedoes going off
//    together is one sound, not a pile of them.
//

import Foundation
import NetrekProtocol

// MARK: - The volume setting

/// One volume for every game sound, 0 (off) to 100 percent, in Settings on
/// every platform. 100 is the loudness the app always had.
enum SoundVolume {
    static let storageKey = "soundVolumePercent"
    static let defaultPercent = 100
    static let range = 0...100
    /// The old on/off switch (SoundController before SSS-360). No screen set
    /// it, but a stored true still means off until a volume is chosen.
    static let legacyDisabledKey = "soundDisabled"

    static func percent(in defaults: UserDefaults) -> Int {
        if defaults.object(forKey: storageKey) != nil {
            return clamped(defaults.integer(forKey: storageKey))
        }
        return defaults.bool(forKey: legacyDisabledKey) ? 0 : defaultPercent
    }

    static func set(_ percent: Int, in defaults: UserDefaults) {
        defaults.set(clamped(percent), forKey: storageKey)
    }

    static func clamped(_ percent: Int) -> Int {
        min(max(percent, range.lowerBound), range.upperBound)
    }

    /// A sound's own loudness (which can fall below 0 for far weapons)
    /// times the setting, kept within 0 to 1.
    static func playbackLevel(eventVolume: Float, percent: Int) -> Float {
        let level = eventVolume * Float(clamped(percent)) / 100
        return min(max(level, 0), 1)
    }

    static func label(percent: Int) -> String {
        clamped(percent) == 0 ? "Off" : "\(clamped(percent))%"
    }
}

// MARK: - When the event sounds play

/// My ship as the sounds see it, once a timer tick.
struct ShipSoundState: Equatable {
    var isAlive: Bool
    var alert: AlertCondition
    var selfDestructing: Bool
}

/// The rules, with no audio: give it my ship each tick and each message,
/// and it says what to play. Every sound plays once when its event starts.
struct GameSoundCues {
    /// 5 s at 20 ticks a second between red alert sounds.
    static let redAlertGapTicks = 100
    /// 2 s between message sounds, so a burst of lines sounds once.
    static let messageGapTicks = 40

    private var last = ShipSoundState(isAlive: false, alert: .green, selfDestructing: false)
    private var tickCount = 0
    private var lastRedAlertTick: Int?
    private var lastMessageTick: Int?

    mutating func tick(_ now: ShipSoundState) -> [Sound] {
        tickCount += 1
        defer { last = now }
        guard now.isAlive else { return [] }
        guard last.isAlive else {
            // A new ship. Whatever alert it starts in counts as already
            // sounded; the enter sound says enough.
            return [.enterShip]
        }
        var sounds: [Sound] = []
        if now.alert == .red, last.alert != .red, isPast(lastRedAlertTick, gap: Self.redAlertGapTicks) {
            lastRedAlertTick = tickCount
            sounds.append(.redAlert)
        }
        if now.selfDestructing, !last.selfDestructing {
            sounds.append(.selfDestruct)
        }
        return sounds
    }

    /// Whether a message should sound. Counts toward the gap only when it does.
    mutating func message(_ message: ReceivedMessage, me: Int, isLocalGame: Bool) -> Bool {
        guard !isLocalGame, Self.isChatForMe(message, me: me),
              isPast(lastMessageTick, gap: Self.messageGapTicks) else { return false }
        lastMessageTick = tickCount
        return true
    }

    /// Another player's message to me or my team. The server's own notices
    /// come from slot 255; client configuration messages aren't chat.
    static func isChatForMe(_ message: ReceivedMessage, me: Int) -> Bool {
        let flags = message.flags
        guard message.sender >= 0, message.sender < 255, message.sender != me else { return false }
        if flags & MessageFlag.team != 0 { return true }
        if flags & MessageFlag.individual != 0 {
            return flags & MessageFlag.config != MessageFlag.config
        }
        return false
    }

    private func isPast(_ tick: Int?, gap: Int) -> Bool {
        guard let tick else { return true }
        return tickCount - tick >= gap
    }
}

// MARK: - When the hit sounds play

/// A torpedo or plasma that is exploding, as the hit sounds see it.
struct Detonation: Equatable {
    /// Its slot in the universe's torpedo or plasma list.
    var slot: Int
    /// Fired by my ship.
    var mine: Bool
    /// Inside the tactical view around my ship.
    var onScreen: Bool
}

/// One sound to play and how loud, before the volume setting.
struct SoundCue: Equatable {
    var sound: Sound
    var volume: Float
}

/// The hit sound rules, with no audio: give it the exploding torpedoes and
/// plasmas each tick and it says what to play.
struct HitSoundCues {
    /// 0.1 s at 20 ticks a second between hit sounds of one kind.
    static let gapTicks = 2

    static let myTorpedoVolume: Float = 0.7
    static let otherTorpedoVolume: Float = 0.4
    static let myPlasmaVolume: Float = 1.0
    static let otherPlasmaVolume: Float = 0.6

    private var explodingTorpedoes: Set<Int> = []
    private var explodingPlasmas: Set<Int> = []
    private var tickCount = 0
    private var lastTorpedoHitTick: Int?
    private var lastPlasmaHitTick: Int?

    mutating func tick(torpedoes: [Detonation], plasmas: [Detonation]) -> [SoundCue] {
        tickCount += 1
        var cues: [SoundCue] = []
        if let cue = Self.newHit(torpedoes, seen: &explodingTorpedoes, lastTick: &lastTorpedoHitTick,
                                 now: tickCount, sound: .torpedoHit,
                                 mine: Self.myTorpedoVolume, other: Self.otherTorpedoVolume) {
            cues.append(cue)
        }
        if let cue = Self.newHit(plasmas, seen: &explodingPlasmas, lastTick: &lastPlasmaHitTick,
                                 now: tickCount, sound: .plasmaHit,
                                 mine: Self.myPlasmaVolume, other: Self.otherPlasmaVolume) {
            cues.append(cue)
        }
        return cues
    }

    /// The one sound for the explosions that started this tick, if any is on
    /// screen and the last one of this kind was long enough ago. Explosions
    /// skipped by the gap are not played late.
    private static func newHit(_ exploding: [Detonation], seen: inout Set<Int>, lastTick: inout Int?,
                               now tick: Int, sound: Sound, mine: Float, other: Float) -> SoundCue? {
        let started = exploding.filter { !seen.contains($0.slot) && $0.onScreen }
        seen = Set(exploding.map(\.slot))
        guard !started.isEmpty else { return nil }
        if let lastTick, tick - lastTick < gapTicks { return nil }
        lastTick = tick
        return SoundCue(sound: sound, volume: started.contains(where: \.mine) ? mine : other)
    }
}

// MARK: - Playing them

/// Feeds the game into GameSoundCues and plays what it asks for. The timer
/// calls `tick` 20 times a second; UniverseEvents passes on messages.
@MainActor
final class GameSounds {
    static let shared = GameSounds { SoundController.soundController }

    /// How loud each sound is before the volume setting.
    static let messageVolume: Float = 0.8

    private let makePlayer: () -> SoundPlaying
    /// Made on the first sound, so a test host's timer never loads audio.
    private lazy var player: SoundPlaying = makePlayer()
    private var cues = GameSoundCues()
    private var hitCues = HitSoundCues()

    init(makePlayer: @escaping () -> SoundPlaying) {
        self.makePlayer = makePlayer
    }

    convenience init(player: SoundPlaying) {
        self.init { player }
    }

    func tick(_ state: ShipSoundState) {
        for sound in cues.tick(state) {
            player.play(sound: sound, volume: 1.0)
        }
    }

    func hits(torpedoes: [Detonation], plasmas: [Detonation]) {
        for cue in hitCues.tick(torpedoes: torpedoes, plasmas: plasmas) {
            player.play(sound: cue.sound, volume: cue.volume)
        }
    }

    func received(_ message: ReceivedMessage, me: Int, isLocalGame: Bool) {
        if cues.message(message, me: me, isLocalGame: isLocalGame) {
            player.play(sound: .message, volume: Self.messageVolume)
        }
    }

    /// My ship now, from the universe. Not alive unless a game is on screen.
    static func state(universe: Universe, gameActive: Bool) -> ShipSoundState {
        guard gameActive, universe.players.indices.contains(universe.me) else {
            return ShipSoundState(isAlive: false, alert: .green, selfDestructing: false)
        }
        let me = universe.players[universe.me]
        return ShipSoundState(
            isAlive: me.slotStatus == .alive,
            alert: me.alertCondition,
            selfDestructing: me.selfDestruct
        )
    }

    /// Classic servers give each player 8 torpedo slots, in player order.
    static let torpedoesPerPlayer = 8

    /// The torpedoes exploding now. None unless a game is on screen.
    static func torpedoDetonations(universe: Universe, gameActive: Bool) -> [Detonation] {
        guard gameActive, universe.players.indices.contains(universe.me) else { return [] }
        return universe.torpedoes.enumerated().compactMap { slot, torpedo in
            guard torpedo.status == 2 || torpedo.status == 3 else { return nil }
            return Detonation(slot: slot, mine: slot / torpedoesPerPlayer == universe.me,
                              onScreen: isOnScreen(x: torpedo.positionX, y: torpedo.positionY, universe: universe))
        }
    }

    /// The plasmas exploding now (one slot per player). None unless a game is on screen.
    static func plasmaDetonations(universe: Universe, gameActive: Bool) -> [Detonation] {
        guard gameActive, universe.players.indices.contains(universe.me) else { return [] }
        return universe.plasmas.enumerated().compactMap { slot, plasma in
            guard plasma.status == 2 || plasma.status == 3 else { return nil }
            return Detonation(slot: slot, mine: slot == universe.me,
                              onScreen: isOnScreen(x: plasma.positionX, y: plasma.positionY, universe: universe))
        }
    }

    /// Inside the tactical view, the same square the universe's visible lists use.
    private static func isOnScreen(x: Int, y: Int, universe: Universe) -> Bool {
        let me = universe.players[universe.me]
        let half = Int(universe.visualWidth / 2)
        return abs(x - me.positionX) < half && abs(y - me.positionY) < half
    }
}
