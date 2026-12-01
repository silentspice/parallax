//
//  LockTargetingTests.swift
//  ParallaxCoreTests
//
//  A controller's Lock picks the planet most nearly in the aim's direction
//  (SSS-211). Before, it took whatever sat nearest a point 5,000 units out,
//  so a planet off to one side could beat the one in line.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class LockTargetingTests: XCTestCase {

    private func planet(_ id: Int, _ x: Double, _ y: Double) -> LockCandidate {
        LockCandidate(target: .planet(id), x: x, y: y)
    }

    private func choose(aim: CGVector, _ candidates: [LockCandidate]) -> LockTarget? {
        LockTargeting.choose(fromX: 0, y: 0, aim: aim, among: candidates)
    }

    func testThePlanetInLine_BeatsOneNearerTheOldProjectedPoint() {
        // The old rule's point was 5,000 out along the aim, (5000, 0). The
        // planet at (4000, 1500) is nearer that point than one dead ahead
        // at (1500, 0), but it is 20 degrees off the line.
        let ahead = planet(1, 1500, 0), aside = planet(2, 4000, 1500)

        XCTAssertEqual(choose(aim: CGVector(dx: 1, dy: 0), [aside, ahead]), .planet(1))
    }

    func testAnyAimDirection_PicksThePlanetThatWay() {
        let north = planet(1, 0, 3000), west = planet(2, -3000, 0), southEast = planet(3, 2000, -2000)
        let all = [north, west, southEast]

        XCTAssertEqual(choose(aim: CGVector(dx: 0, dy: 1), all), .planet(1))
        XCTAssertEqual(choose(aim: CGVector(dx: -1, dy: 0.1), all), .planet(2))
        XCTAssertEqual(choose(aim: CGVector(dx: 0.7, dy: -0.7), all), .planet(3))
    }

    func testTwoPlanetsInTheSameLine_TheNearerWins() {
        let near = planet(1, 1000, 50), far = planet(2, 6000, 0)

        XCTAssertEqual(choose(aim: CGVector(dx: 1, dy: 0), [far, near]), .planet(1))
    }

    func testThePlanetBeingOrbited_IsPassedOver() {
        // In orbit the ship sits 80 units off its planet, which can be at
        // any angle; aiming elsewhere means elsewhere.
        let orbited = planet(1, 80, 0), target = planet(2, 2000, 400)

        XCTAssertEqual(choose(aim: CGVector(dx: 1, dy: 0), [orbited, target]), .planet(2))
    }

    func testTheOnlyTarget_IsLockedEvenWhenClose() {
        XCTAssertEqual(choose(aim: CGVector(dx: 1, dy: 0), [planet(1, 80, 0)]), .planet(1))
    }

    func testNoAim_TakesTheNearest() {
        let near = planet(1, -500, 0), far = planet(2, 3000, 0)

        XCTAssertEqual(choose(aim: .zero, [far, near]), .planet(1))
    }

    func testNothingToLock_IsNil() {
        XCTAssertNil(choose(aim: CGVector(dx: 1, dy: 0), []))
    }

    func testPlanetZero_CanBeChosen() {
        // Earth is planet 0; the old Lock refused id 0.
        XCTAssertEqual(choose(aim: CGVector(dx: 0, dy: -1), [planet(0, 0, -2000), planet(5, 0, 2000)]), .planet(0))
    }

    func testAStarbase_IsATargetLikeAPlanet() {
        let base = LockCandidate(target: .player(3), x: 2500, y: 0)

        XCTAssertEqual(choose(aim: CGVector(dx: 1, dy: 0), [planet(1, 0, 2500), base]), .player(3))
    }

    func testHeading_FollowsPlayerDirection() {
        // Player.direction: 0 is east, pi/2 north (Netrek heading 0), Y up.
        let north = LockTargeting.heading(NetrekMath.directionNetrek2radian(UInt8(0)))
        XCTAssertEqual(Double(north.dx), 0, accuracy: 0.001)
        XCTAssertEqual(Double(north.dy), 1, accuracy: 0.001)

        let east = LockTargeting.heading(NetrekMath.directionNetrek2radian(UInt8(64)))
        XCTAssertEqual(Double(east.dx), 1, accuracy: 0.03)
        XCTAssertEqual(Double(east.dy), 0, accuracy: 0.03)
    }
}
