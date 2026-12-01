//
//  GameSoundsTests.swift
//  ParallaxCoreTests
//
//  The event sounds COW plays that Parallax lacked (SSS-360): red alert,
//  message received, entering a ship and self destruct, each played once
//  when it starts, plus the volume setting. A fake player stands in for
//  AVAudioPlayer, so no test makes a sound.
//

import XCTest
import NetrekProtocol
@testable import Parallax

/// Records what would have played.
final class FakeSoundPlayer: SoundPlaying {
    private(set) var played: [(sound: Sound, volume: Float)] = []
    var sounds: [Sound] { played.map(\.sound) }

    func play(sound: Sound, volume: Float) {
        played.append((sound, volume))
    }
}

final class GameSoundCuesTests: XCTestCase {

    private let alive = ShipSoundState(isAlive: true, alert: .green, selfDestructing: false)
    private let dead = ShipSoundState(isAlive: false, alert: .green, selfDestructing: false)

    private func state(alive: Bool = true, alert: AlertCondition = .green,
                       selfDestructing: Bool = false) -> ShipSoundState {
        ShipSoundState(isAlive: alive, alert: alert, selfDestructing: selfDestructing)
    }

    // MARK: Entering a ship

    func testEnteringAShipPlaysOnce() {
        var cues = GameSoundCues()
        XCTAssertEqual(cues.tick(dead), [])
        XCTAssertEqual(cues.tick(alive), [.enterShip])
        XCTAssertEqual(cues.tick(alive), [])
        XCTAssertEqual(cues.tick(alive), [])
    }

    func testEachNewShipPlaysTheEnterSound() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        _ = cues.tick(dead)
        XCTAssertEqual(cues.tick(alive), [.enterShip])
    }

    func testFirstTickAliveCountsAsEntering() {
        var cues = GameSoundCues()
        XCTAssertEqual(cues.tick(alive), [.enterShip])
    }

    // MARK: Red alert

    func testRedAlertPlaysOnceWhenItStarts() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        _ = cues.tick(state(alert: .yellow))
        XCTAssertEqual(cues.tick(state(alert: .red)), [.redAlert])
        for _ in 0..<200 {
            XCTAssertEqual(cues.tick(state(alert: .red)), [], "red alert must not repeat every tick")
        }
    }

    func testRedAlertPlaysAgainAfterItEndsAndRestarts() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        XCTAssertEqual(cues.tick(state(alert: .red)), [.redAlert])
        for _ in 0..<GameSoundCues.redAlertGapTicks { _ = cues.tick(state(alert: .yellow)) }
        XCTAssertEqual(cues.tick(state(alert: .red)), [.redAlert])
    }

    func testRedAlertFlickeringAtTheEdgeDoesNotRepeatAtOnce() {
        // An enemy sitting on the edge of red alert range flips the flag
        // back and forth: one sound, not one per flip.
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        var reds = 0
        for i in 0..<40 {
            reds += cues.tick(state(alert: i.isMultiple(of: 2) ? .red : .yellow)).filter { $0 == .redAlert }.count
        }
        XCTAssertEqual(reds, 1)
    }

    func testEnteringAShipAlreadyInRedAlertPlaysOnlyTheEnterSound() {
        var cues = GameSoundCues()
        _ = cues.tick(dead)
        XCTAssertEqual(cues.tick(state(alert: .red)), [.enterShip])
        XCTAssertEqual(cues.tick(state(alert: .red)), [])
    }

    func testNoRedAlertWhileDead() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        _ = cues.tick(dead)
        XCTAssertEqual(cues.tick(state(alive: false, alert: .red)), [])
    }

    // MARK: Self destruct

    func testSelfDestructPlaysOnceWhenTheCountdownStarts() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        XCTAssertEqual(cues.tick(state(selfDestructing: true)), [.selfDestruct])
        XCTAssertEqual(cues.tick(state(selfDestructing: true)), [])
    }

    func testCancelledSelfDestructCanSoundAgain() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        _ = cues.tick(state(selfDestructing: true))
        _ = cues.tick(alive)
        XCTAssertEqual(cues.tick(state(selfDestructing: true)), [.selfDestruct])
    }

    func testRedAlertAndSelfDestructTogether() {
        var cues = GameSoundCues()
        _ = cues.tick(alive)
        XCTAssertEqual(cues.tick(state(alert: .red, selfDestructing: true)), [.redAlert, .selfDestruct])
    }

    // MARK: Messages

    private func message(flags: UInt8, from sender: Int, to recipient: Int = 0) -> ReceivedMessage {
        ReceivedMessage(flags: flags, recipient: recipient, sender: sender, body: Array(repeating: 0, count: 80))
    }

    private let teamFlags = MessageFlag.valid | MessageFlag.team
    private let individualFlags = MessageFlag.valid | MessageFlag.individual
    private let allFlags = MessageFlag.valid | MessageFlag.all

    func testTeamAndPrivateMessagesFromAnotherPlayerSound() {
        var cues = GameSoundCues()
        XCTAssertTrue(cues.message(message(flags: teamFlags, from: 3), me: 1, isLocalGame: false))
        for _ in 0..<GameSoundCues.messageGapTicks { _ = cues.tick(alive) }
        XCTAssertTrue(cues.message(message(flags: individualFlags, from: 4, to: 1), me: 1, isLocalGame: false))
    }

    func testMessagesToEveryoneServerMessagesAndMyOwnAreQuiet() {
        var cues = GameSoundCues()
        XCTAssertFalse(cues.message(message(flags: allFlags, from: 3), me: 1, isLocalGame: false),
                       "messages to everyone are chatter")
        XCTAssertFalse(cues.message(message(flags: teamFlags | MessageFlag.take, from: 255), me: 1, isLocalGame: false),
                       "server notices such as planet taken")
        XCTAssertFalse(cues.message(message(flags: individualFlags, from: 255), me: 1, isLocalGame: false))
        XCTAssertFalse(cues.message(message(flags: teamFlags, from: 1), me: 1, isLocalGame: false),
                       "my own message echoed back")
        XCTAssertFalse(cues.message(message(flags: individualFlags | MessageFlag.config, from: 4), me: 1, isLocalGame: false),
                       "client configuration messages are not chat")
    }

    func testNoMessageSoundInMissionsOrSkirmish() {
        var cues = GameSoundCues()
        XCTAssertFalse(cues.message(message(flags: teamFlags, from: 3), me: 1, isLocalGame: true))
    }

    func testABurstOfMessagesSoundsOnce() {
        var cues = GameSoundCues()
        XCTAssertTrue(cues.message(message(flags: teamFlags, from: 3), me: 1, isLocalGame: false))
        XCTAssertFalse(cues.message(message(flags: teamFlags, from: 3), me: 1, isLocalGame: false))
        for _ in 0..<(GameSoundCues.messageGapTicks - 1) { _ = cues.tick(alive) }
        XCTAssertFalse(cues.message(message(flags: teamFlags, from: 5), me: 1, isLocalGame: false))
        _ = cues.tick(alive)
        XCTAssertTrue(cues.message(message(flags: teamFlags, from: 5), me: 1, isLocalGame: false))
    }
}

@MainActor
final class GameSoundsTests: XCTestCase {

    func testTicksPlayThroughThePlayer() {
        let player = FakeSoundPlayer()
        let sounds = GameSounds(player: player)
        sounds.tick(ShipSoundState(isAlive: true, alert: .green, selfDestructing: false))
        sounds.tick(ShipSoundState(isAlive: true, alert: .red, selfDestructing: false))
        sounds.tick(ShipSoundState(isAlive: true, alert: .red, selfDestructing: false))
        XCTAssertEqual(player.sounds, [.enterShip, .redAlert])
        XCTAssertTrue(player.played.allSatisfy { $0.volume > 0 && $0.volume <= 1 })
    }

    func testReceivedMessagePlaysTheMessageSound() {
        let player = FakeSoundPlayer()
        let sounds = GameSounds(player: player)
        let teamMessage = ReceivedMessage(flags: MessageFlag.valid | MessageFlag.team, recipient: 0,
                                          sender: 2, body: Array(repeating: 0, count: 80))
        sounds.received(teamMessage, me: 0, isLocalGame: false)
        sounds.received(teamMessage, me: 0, isLocalGame: true)
        XCTAssertEqual(player.sounds, [.message])
    }

    func testTheSharedInstanceMakesNoPlayerUntilItPlays() {
        var made = 0
        let sounds = GameSounds { made += 1; return FakeSoundPlayer() }
        sounds.tick(ShipSoundState(isAlive: false, alert: .green, selfDestructing: false))
        XCTAssertEqual(made, 0, "a test host's timer must not load real audio")
        sounds.tick(ShipSoundState(isAlive: true, alert: .green, selfDestructing: false))
        XCTAssertEqual(made, 1)
    }

    func testEveryNewSoundHasAFileInTheApp() {
        for sound in [Sound.redAlert, .message, .enterShip, .selfDestruct] {
            XCTAssertNotNil(Bundle.main.url(forResource: sound.rawValue, withExtension: ""),
                            "\(sound.rawValue) must be in the app's resources")
        }
    }
}

final class SoundVolumeTests: XCTestCase {

    func testDefaultIsFullVolume() {
        let defaults = makeScratchDefaults()
        XCTAssertEqual(SoundVolume.percent(in: defaults), 100)
    }

    func testSavedVolumeIsReadBack() {
        let defaults = makeScratchDefaults()
        SoundVolume.set(40, in: defaults)
        XCTAssertEqual(SoundVolume.percent(in: defaults), 40)
        SoundVolume.set(0, in: defaults)
        XCTAssertEqual(SoundVolume.percent(in: defaults), 0, "0 is off, not the default")
    }

    func testVolumeIsClampedToZeroThroughHundred() {
        let defaults = makeScratchDefaults()
        SoundVolume.set(150, in: defaults)
        XCTAssertEqual(SoundVolume.percent(in: defaults), 100)
        SoundVolume.set(-5, in: defaults)
        XCTAssertEqual(SoundVolume.percent(in: defaults), 0)
    }

    func testTheOldSoundOffSwitchBecomesZero() {
        let defaults = makeScratchDefaults()
        defaults.set(true, forKey: SoundVolume.legacyDisabledKey)
        XCTAssertEqual(SoundVolume.percent(in: defaults), 0)
        SoundVolume.set(70, in: defaults)
        XCTAssertEqual(SoundVolume.percent(in: defaults), 70, "a saved volume wins over the old switch")
    }

    func testPlaybackLevelScalesEachSoundByTheSetting() {
        XCTAssertEqual(SoundVolume.playbackLevel(eventVolume: 1, percent: 100), 1, accuracy: 0.0001)
        XCTAssertEqual(SoundVolume.playbackLevel(eventVolume: 0.5, percent: 50), 0.25, accuracy: 0.0001)
        XCTAssertEqual(SoundVolume.playbackLevel(eventVolume: 1, percent: 0), 0)
    }

    func testPlaybackLevelNeverLeavesZeroThroughOne() {
        // Distance volumes go below zero for far torpedoes.
        XCTAssertEqual(SoundVolume.playbackLevel(eventVolume: -0.7, percent: 100), 0)
        XCTAssertEqual(SoundVolume.playbackLevel(eventVolume: 1.4, percent: 100), 1)
    }

    func testVolumeLabel() {
        XCTAssertEqual(SoundVolume.label(percent: 0), "Off")
        XCTAssertEqual(SoundVolume.label(percent: 60), "60%")
    }
}
