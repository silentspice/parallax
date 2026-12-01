//
//  HitSoundsTests.swift
//  ParallaxCoreTests
//
//  The torpedo and plasma hit sounds (SSS-360), as COW plays them
//  (local.c: TORP_HIT_SOUND and PLASMA_HIT_SOUND on the first frame of an
//  explosion it draws). Once per explosion, only on screen, softer for
//  other players' weapons, and never more than one a tenth of a second.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class HitSoundCuesTests: XCTestCase {

    private func boom(_ slot: Int, mine: Bool = false, onScreen: Bool = true) -> Detonation {
        Detonation(slot: slot, mine: mine, onScreen: onScreen)
    }

    // MARK: Once per explosion

    func testATorpedoHitPlaysOnceWhenItStartsExploding() {
        var cues = HitSoundCues()
        XCTAssertEqual(cues.tick(torpedoes: [], plasmas: []), [])
        XCTAssertEqual(cues.tick(torpedoes: [boom(5)], plasmas: []).map(\.sound), [.torpedoHit])
        for _ in 0..<10 {
            XCTAssertEqual(cues.tick(torpedoes: [boom(5)], plasmas: []), [],
                           "an explosion lasts several frames but sounds once")
        }
    }

    func testAPlasmaHitPlaysOnceWhenItStartsExploding() {
        var cues = HitSoundCues()
        XCTAssertEqual(cues.tick(torpedoes: [], plasmas: [boom(3)]).map(\.sound), [.plasmaHit])
        XCTAssertEqual(cues.tick(torpedoes: [], plasmas: [boom(3)]), [])
    }

    func testTheSameSlotSoundsAgainForItsNextExplosion() {
        var cues = HitSoundCues()
        _ = cues.tick(torpedoes: [boom(5)], plasmas: [])
        _ = cues.tick(torpedoes: [], plasmas: [])
        _ = cues.tick(torpedoes: [], plasmas: [])
        XCTAssertEqual(cues.tick(torpedoes: [boom(5)], plasmas: []).map(\.sound), [.torpedoHit])
    }

    // MARK: Only what is on screen

    func testExplosionsOffScreenAreQuiet() {
        var cues = HitSoundCues()
        XCTAssertEqual(cues.tick(torpedoes: [boom(5, onScreen: false)], plasmas: [boom(2, onScreen: false)]), [])
    }

    func testAnExplosionThatStartedOffScreenStaysQuiet() {
        // It started where nobody saw it; drifting into view later is not
        // a new explosion.
        var cues = HitSoundCues()
        _ = cues.tick(torpedoes: [boom(5, onScreen: false)], plasmas: [])
        XCTAssertEqual(cues.tick(torpedoes: [boom(5)], plasmas: []), [])
    }

    // MARK: Loudness

    func testMyTorpedoesAreLouderThanOthers() {
        var mineCues = HitSoundCues()
        var otherCues = HitSoundCues()
        let mine = mineCues.tick(torpedoes: [boom(1, mine: true)], plasmas: [])
        let other = otherCues.tick(torpedoes: [boom(9)], plasmas: [])
        XCTAssertEqual(mine.first?.volume, HitSoundCues.myTorpedoVolume)
        XCTAssertEqual(other.first?.volume, HitSoundCues.otherTorpedoVolume)
        XCTAssertLessThan(HitSoundCues.otherTorpedoVolume, HitSoundCues.myTorpedoVolume)
        XCTAssertLessThan(HitSoundCues.otherPlasmaVolume, HitSoundCues.myPlasmaVolume)
    }

    func testEveryVolumeIsBetweenZeroAndOne() {
        for volume in [HitSoundCues.myTorpedoVolume, HitSoundCues.otherTorpedoVolume,
                       HitSoundCues.myPlasmaVolume, HitSoundCues.otherPlasmaVolume] {
            XCTAssertGreaterThan(volume, 0)
            XCTAssertLessThanOrEqual(volume, 1)
        }
    }

    // MARK: No noise from a burst

    func testManyTorpedoesExplodingTogetherMakeOneSound() {
        var cues = HitSoundCues()
        let burst = (0..<8).map { boom($0) }
        let played = cues.tick(torpedoes: burst, plasmas: [])
        XCTAssertEqual(played.count, 1)
    }

    func testABurstUsesMyVolumeWhenOneOfThemIsMine() {
        var cues = HitSoundCues()
        let played = cues.tick(torpedoes: [boom(20), boom(1, mine: true), boom(21)], plasmas: [])
        XCTAssertEqual(played, [SoundCue(sound: .torpedoHit, volume: HitSoundCues.myTorpedoVolume)])
    }

    func testAtMostOneTorpedoHitEachTenthOfASecond() {
        // 20 ticks a second, so the gap is 2 ticks.
        XCTAssertEqual(HitSoundCues.gapTicks, 2)
        var cues = HitSoundCues()
        XCTAssertEqual(cues.tick(torpedoes: [boom(1)], plasmas: []).count, 1)
        XCTAssertEqual(cues.tick(torpedoes: [boom(1), boom(2)], plasmas: []), [],
                       "too soon after the last hit sound")
        XCTAssertEqual(cues.tick(torpedoes: [boom(1), boom(2), boom(3)], plasmas: []).count, 1)
    }

    func testAnExplosionSkippedByTheGapDoesNotSoundLater() {
        var cues = HitSoundCues()
        _ = cues.tick(torpedoes: [boom(1)], plasmas: [])
        _ = cues.tick(torpedoes: [boom(1), boom(2)], plasmas: [])
        XCTAssertEqual(cues.tick(torpedoes: [boom(1), boom(2)], plasmas: []), [],
                       "a late sound would no longer match the picture")
    }

    func testTorpedoAndPlasmaHitsAreCappedSeparately() {
        var cues = HitSoundCues()
        let played = cues.tick(torpedoes: [boom(1)], plasmas: [boom(4)])
        XCTAssertEqual(played.map(\.sound), [.torpedoHit, .plasmaHit])
    }
}

@MainActor
final class HitSoundsPlayingTests: XCTestCase {

    func testHitsPlayThroughThePlayer() {
        let player = FakeSoundPlayer()
        let sounds = GameSounds(player: player)
        sounds.hits(torpedoes: [Detonation(slot: 1, mine: true, onScreen: true)], plasmas: [])
        sounds.hits(torpedoes: [Detonation(slot: 1, mine: true, onScreen: true)], plasmas: [])
        XCTAssertEqual(player.sounds, [.torpedoHit])
        XCTAssertEqual(player.played.first?.volume, HitSoundCues.myTorpedoVolume)
    }

    func testNoExplosionsMakeNoPlayer() {
        var made = 0
        let sounds = GameSounds { made += 1; return FakeSoundPlayer() }
        sounds.hits(torpedoes: [], plasmas: [])
        XCTAssertEqual(made, 0, "a test host's timer must not load real audio")
    }

    func testTheHitSoundsHaveFilesInTheApp() {
        XCTAssertEqual(Sound.torpedoHit.rawValue, "175266__jonccox__gun-spark.wav")
        XCTAssertEqual(Sound.plasmaHit.rawValue, "175262__jonccox__gun-cannon.wav")
        for sound in [Sound.torpedoHit, .plasmaHit] {
            XCTAssertNotNil(Bundle.main.url(forResource: sound.rawValue, withExtension: ""),
                            "\(sound.rawValue) must be in the app's resources")
        }
    }

    func testTheShieldSoundIsOurOwn() {
        // The freesound whoosh carried a commercial library's metadata, so its
        // CC0 claim was doubtful (leak check 2026-11-24). Ours is made by
        // design/sounds/make_sounds.py, like the other parallax-*.wav sounds.
        XCTAssertEqual(Sound.shield.rawValue, "parallax-shield.wav")
        XCTAssertNotNil(Bundle.main.url(forResource: Sound.shield.rawValue, withExtension: ""),
                        "parallax-shield.wav must be in the app's resources")
        XCTAssertNil(Bundle.main.url(forResource: "71852__ludvique__digital-whoosh-soft", withExtension: "wav"),
                     "the old whoosh must not ship")
    }

    // MARK: Reading the universe

    /// My ship sits at the middle of the galaxy, where a new player starts.
    private func universeWithMe(_ me: Int = 2) -> Universe {
        let universe = Universe()
        universe.me = me
        return universe
    }

    private func put(_ torpedo: Torpedo, status: UInt8, dx: Int = 0, dy: Int = 0, in universe: Universe) {
        let me = universe.players[universe.me]
        torpedo.status = status
        torpedo.positionX = me.positionX + dx
        torpedo.positionY = me.positionY + dy
    }

    func testOnlyExplodingTorpedoesAreRead() {
        let universe = universeWithMe()
        put(universe.torpedoes[40], status: 1, dx: 100, dy: 100, in: universe)
        put(universe.torpedoes[41], status: 2, dx: 100, dy: 100, in: universe)
        put(universe.torpedoes[42], status: 3, dx: 100, dy: 100, in: universe)
        let read = GameSounds.torpedoDetonations(universe: universe, gameActive: true)
        XCTAssertEqual(read.map(\.slot), [41, 42])
    }

    func testMyTorpedoesAreTheEightInMySlot() {
        let universe = universeWithMe(2)
        for slot in [15, 16, 23, 24] {
            put(universe.torpedoes[slot], status: 2, in: universe)
        }
        let read = GameSounds.torpedoDetonations(universe: universe, gameActive: true)
        XCTAssertEqual(read.filter(\.mine).map(\.slot), [16, 23])
    }

    func testOnScreenMeansInsideTheTacticalView() {
        let universe = universeWithMe()
        let half = Int(universe.visualWidth / 2)
        put(universe.torpedoes[40], status: 2, dx: half - 1, in: universe)
        put(universe.torpedoes[41], status: 2, dy: -(half + 1), in: universe)
        let read = GameSounds.torpedoDetonations(universe: universe, gameActive: true)
        XCTAssertEqual(read.first { $0.slot == 40 }?.onScreen, true)
        XCTAssertEqual(read.first { $0.slot == 41 }?.onScreen, false)
    }

    func testNothingIsReadWhenNoGameIsOnScreen() {
        let universe = universeWithMe()
        put(universe.torpedoes[40], status: 2, in: universe)
        XCTAssertEqual(GameSounds.torpedoDetonations(universe: universe, gameActive: false), [])
        XCTAssertEqual(GameSounds.plasmaDetonations(universe: universe, gameActive: false), [])
    }
}
