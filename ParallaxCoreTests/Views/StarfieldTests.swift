//
//  StarfieldTests.swift
//  ParallaxCoreTests
//
//  The menus' starfield (SSS-249): the same sky every launch, near layers
//  faster than far ones but slow enough to be ambience, and an Apple TV
//  focus nudge that eases in the direction of the move. Also the wordmark
//  ship's generated shapes (SSS-248) stay inside their frame.
//

import SwiftUI
import XCTest
import NetrekProtocol
@testable import Parallax

final class StarfieldTests: XCTestCase {

    func testSeededGenerator_IsRepeatable() {
        var first = SeededGenerator(seed: 42)
        var second = SeededGenerator(seed: 42)
        let a = (0..<5).map { _ in first.next() }
        let b = (0..<5).map { _ in second.next() }
        XCTAssertEqual(a, b)
        var other = SeededGenerator(seed: 43)
        XCTAssertNotEqual(a.first, other.next())
    }

    func testLayers_AreTheSameEveryLaunch() {
        XCTAssertEqual(Starfield.makeLayers(seed: Starfield.seed), Starfield.layers)
    }

    func testLayers_FarToNear_GetFasterBrighterAndBigger() {
        let layers = Starfield.layers
        XCTAssertEqual(layers.count, 3)
        for (far, near) in zip(layers, layers.dropFirst()) {
            XCTAssertLessThan(far.speed, near.speed)
            XCTAssertLessThan(far.depth, near.depth)
            XCTAssertLessThan(far.stars.map(\.brightness).max() ?? 0, near.stars.map(\.brightness).max() ?? 0)
            XCTAssertLessThan(far.stars.map(\.radius).max() ?? 0, near.stars.map(\.radius).max() ?? 0)
            XCTAssertNotEqual(far.tileSize, near.tileSize, "equal tiles would repeat in step")
        }
    }

    func testStars_SitInsideTheirTile() {
        for layer in Starfield.layers {
            for star in layer.stars {
                XCTAssertTrue((0..<1).contains(star.x) && (0..<1).contains(star.y))
                XCTAssertTrue((0...1).contains(star.brightness))
            }
        }
    }

    func testNearestLayer_TakesAMinuteToCrossAnIPad() {
        let nearest = Starfield.layers.map(\.speed).max() ?? 0
        XCTAssertGreaterThanOrEqual(1024 / nearest, 60)
    }

    func testDrift_WrapsWithinOneTile() {
        let layer = StarLayer(tileSize: 100, speed: 30, depth: 1, stars: [])
        XCTAssertEqual(layer.drift(at: 0), 0)
        XCTAssertEqual(layer.drift(at: 2), 60, accuracy: 1e-9)
        XCTAssertEqual(layer.drift(at: 4), 20, accuracy: 1e-9)
        XCTAssertEqual(layer.drift(at: -1), 70, accuracy: 1e-9)
    }

    func testNudgeTarget_FollowsTheFocusedRow() {
        // Five rows: the middle one is still, rows below push down, above push up.
        XCTAssertEqual(Starfield.nudgeTarget(focusedIndex: 2, count: 5), .zero)
        XCTAssertEqual(Starfield.nudgeTarget(focusedIndex: 3, count: 5).height, Starfield.nudgeStep)
        XCTAssertEqual(Starfield.nudgeTarget(focusedIndex: 0, count: 5).height, -2 * Starfield.nudgeStep)
        XCTAssertEqual(Starfield.nudgeTarget(focusedIndex: 4, count: 5).width, 0)
    }

    func testFocusNudge_EasesFromStartToTarget() {
        let nudge = FocusNudge(from: .zero, to: CGSize(width: 0, height: 12), start: 10)
        XCTAssertEqual(nudge.offset(at: 9), .zero)
        XCTAssertEqual(nudge.offset(at: 10), .zero)
        let halfway = nudge.offset(at: 10 + FocusNudge.duration / 2).height
        XCTAssertGreaterThan(halfway, 6, "eases out: more than half way at half time")
        XCTAssertLessThan(halfway, 12)
        XCTAssertEqual(nudge.offset(at: 20), CGSize(width: 0, height: 12))
    }

    func testFocusNudge_RetargetsFromWhereItIs() {
        let nudge = FocusNudge(from: .zero, to: CGSize(width: 0, height: 12), start: 0)
        let midway = nudge.offset(at: 0.2)
        let next = nudge.retargeted(to: .zero, at: 0.2)
        XCTAssertEqual(next.from, midway)
        XCTAssertEqual(next.offset(at: 0.2), midway, "no jump when the target changes")
        XCTAssertEqual(next.offset(at: 5), .zero)
    }

    func testShipShapes_FillTheirFrame() {
        let rect = CGRect(x: 0, y: 0, width: 100 * ParallaxShip.aspectRatio, height: 100)
        let hull = ParallaxShipHull().path(in: rect).boundingRect
        XCTAssertEqual(hull.minX, 0, accuracy: 0.5)
        XCTAssertEqual(hull.maxX, rect.width, accuracy: 0.5)
        XCTAssertEqual(hull.minY, 0, accuracy: 0.5)
        XCTAssertEqual(hull.maxY, rect.height, accuracy: 0.5)
        for path in [ParallaxShipStripe().path(in: rect), ParallaxShipPanelLines().path(in: rect)] {
            XCTAssertFalse(path.isEmpty)
            XCTAssertTrue(rect.insetBy(dx: -0.5, dy: -0.5).contains(path.boundingRect))
        }
    }

    func testShip_PointsAlongTheUnderline() {
        // Levelled, the ship is long and low, nose to the right.
        XCTAssertGreaterThan(ParallaxShip.aspectRatio, 1.8)
    }
}
