//
//  TacticalMarksTests.swift
//  ParallaxCoreTests
//
//  COW's small comforts on the tactical map (SSS-356): the det circle that
//  flashes round your ship when you detonate enemy torpedoes, and the
//  marker on what you are locked onto. And the det limit (SSS-355): one
//  detonate per server frame, as COW 3.3.3, so a held key doesn't flood
//  the server (each one costs fuel and heats the weapons).
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class TacticalMarksTests: XCTestCase {

    // MARK: - Det circle

    func testDetCircle_IsClassicDetDist_InClientUnits() {
        // DETDIST is 1700 Netrek units; the client works in tenths.
        XCTAssertEqual(DetCircle.radius, 170)
        XCTAssertEqual(DetCircle.diameter(viewWidth: 1000, visualWidth: 3400), 100, accuracy: 0.001)
    }

    func testDetCircle_ShowsJustAfterADetonate_ThenFades() {
        let det = Date(timeIntervalSinceReferenceDate: 1000)
        XCTAssertEqual(DetCircle.opacity(lastDetonate: det, now: det), 1, accuracy: 0.001)
        let half = det.addingTimeInterval(DetCircle.shownFor / 2)
        XCTAssertEqual(DetCircle.opacity(lastDetonate: det, now: half), 0.5, accuracy: 0.001)
        XCTAssertEqual(DetCircle.opacity(lastDetonate: det, now: det.addingTimeInterval(DetCircle.shownFor)), 0)
        XCTAssertEqual(DetCircle.opacity(lastDetonate: nil, now: det), 0)
    }

    // MARK: - Lock marker

    func testLockMarker_FollowsWhatWasAskedFor_WhileTheServerSaysLocked() {
        XCTAssertEqual(LockMarker.target(requested: .player(3), playerLock: true, planetLock: false), .player(3))
        XCTAssertEqual(LockMarker.target(requested: .planet(7), playerLock: false, planetLock: true), .planet(7))
        // The server dropped the lock (orbit, death): no marker.
        XCTAssertNil(LockMarker.target(requested: .planet(7), playerLock: false, planetLock: false))
        // A lock of the other kind than the one asked for: we don't know what.
        XCTAssertNil(LockMarker.target(requested: .planet(7), playerLock: true, planetLock: false))
        XCTAssertNil(LockMarker.target(requested: nil, playerLock: true, planetLock: false))
    }

    func testLockMarker_OnByDefault_AsCowShowLock() {
        XCTAssertTrue(LockMarker.shownByDefault)
        let defaults = makeScratchDefaults()
        XCTAssertTrue(LockMarker.isSwitchedOn(in: defaults))
        defaults.set(false, forKey: LockMarker.storageKey)
        XCTAssertFalse(LockMarker.isSwitchedOn(in: defaults))
    }

    func testLockMarker_SitsAboveTheTarget_PointingDown() {
        let spot = LockMarker.place(targetCentre: SIMD2<Float>(500, 400), targetSize: 40, pixelsPerPoint: 2)
        // Half the target, a gap and half the marker above its centre.
        let expectedY: Float = 400 - 20 - LockMarker.gapPoints * 2 - LockMarker.sizePoints * 2 / 2
        XCTAssertEqual(spot.centre.x, 500)
        XCTAssertEqual(spot.centre.y, expectedY, accuracy: 0.001)
        XCTAssertEqual(spot.size, LockMarker.sizePoints * 2)
    }

    // MARK: - The keymap records what it did

    private var keymap: KeymapController!
    private var sender: MockNetworkSender!
    private var marks: TacticalMarks!
    /// Held here: the keymap holds it weakly.
    private var state: MockGameStateProvider!
    private var now = Date(timeIntervalSinceReferenceDate: 5000)

    override func setUp() {
        super.setUp()
        sender = MockNetworkSender()
        marks = TacticalMarks()
        keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.networkSender = sender
        state = MockGameStateProvider(gameState: .gameActive)
        keymap.gameStateProvider = state
        keymap.marks = marks
        keymap.clock = { [unowned self] in self.now }
    }

    override func tearDown() {
        keymap = nil
        sender = nil
        marks = nil
        state = nil
        super.tearDown()
    }

    func testDetonate_OncePerServerFrame() {
        keymap.execute(.detEnemy, location: nil)
        keymap.execute(.detEnemy, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpDetTorps()], "the repeat inside one frame is dropped")
        now = now.addingTimeInterval(DetonateLimit.serverFrame)
        keymap.execute(.detEnemy, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpDetTorps(), MakePacket.cpDetTorps()])
    }

    func testDetonateLimit_IsCowsDefaultServerFrame() {
        // COW's server_fps is 50 unless the server says otherwise.
        XCTAssertEqual(DetonateLimit.serverFrame, 1.0 / 50, accuracy: 0.0001)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertTrue(DetonateLimit.allows(last: nil, now: start))
        XCTAssertFalse(DetonateLimit.allows(last: start, now: start.addingTimeInterval(0.01)))
        XCTAssertTrue(DetonateLimit.allows(last: start, now: start.addingTimeInterval(0.02)))
    }

    func testDetonate_FlashesTheDetCircle_EvenWhenTheRepeatIsDropped() {
        keymap.execute(.detEnemy, location: nil)
        now = now.addingTimeInterval(0.005)
        keymap.execute(.detEnemy, location: nil)
        XCTAssertEqual(marks.lastDetonate, now, "as COW, every press shows the circle")
    }

    func testDetonate_NotInAGame_SendsNothing_AndNoCircle() {
        state.transition(to: .loginAccepted)
        keymap.execute(.detEnemy, location: nil)
        XCTAssertTrue(sender.sentData.isEmpty)
        XCTAssertNil(marks.lastDetonate)
    }

    func testLock_RemembersTheTarget() {
        keymap.lock(onto: .planet(4))
        XCTAssertEqual(marks.lockTarget, .planet(4))
        keymap.lock(onto: .player(9))
        XCTAssertEqual(marks.lockTarget, .player(9))
    }

    func testLockKey_RemembersTheNearestPlanet() {
        let universe = Universe.universe
        guard let planet = universe.planets.first else { return XCTFail("no planets") }
        keymap.execute(.lockDestination, location: CGPoint(x: planet.positionX, y: planet.positionY))
        XCTAssertEqual(marks.lockTarget, .planet(planet.planetId))
        XCTAssertEqual(sender.sentData, [MakePacket.cpPlanetLock(planetID: UInt8(planet.planetId))])
    }
}
