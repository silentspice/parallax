//
//  ObjectiveMarkerTests.swift
//  ParallaxCoreTests
//
//  The objective marker (SSS-240): a ring on the target planet when it is on
//  the map, an arrow at the edge pointing to it when it is not. The first tutorial mission
//  said "Reach planet Rigel", and a new player spent the first minute asking
//  where Rigel was.
//

import XCTest
import SwiftUI
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class ObjectiveMarkerTests: XCTestCase {

    // A 1000 x 800 view showing 3000 world units across: 3 units a point.
    private let view = CGSize(width: 1000, height: 800)
    private let visualWidth: CGFloat = 3000
    private let ship = CGPoint(x: 5000, y: 5000)
    private let insets = EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)

    private func marker(target: CGPoint?, ship: CGPoint? = nil, view: CGSize? = nil,
                        insets: EdgeInsets? = nil) -> ObjectiveMarker? {
        ObjectiveMarker.place(ship: ship ?? self.ship, target: target, viewSize: view ?? self.view,
                              visualWidth: visualWidth, insets: insets ?? self.insets)
    }

    private func assertArrow(_ marker: ObjectiveMarker?, at point: CGPoint, angle: Double,
                             file: StaticString = #filePath, line: UInt = #line) {
        guard case .edgeArrow(let at, let actualAngle)? = marker?.placement else {
            return XCTFail("expected an edge arrow, got \(String(describing: marker))", file: file, line: line)
        }
        XCTAssertEqual(at.x, point.x, accuracy: 0.01, "x", file: file, line: line)
        XCTAssertEqual(at.y, point.y, accuracy: 0.01, "y", file: file, line: line)
        XCTAssertEqual(actualAngle, angle, accuracy: 0.0001, "angle", file: file, line: line)
    }

    // MARK: - Ring or arrow

    func testNoTarget_NoMarker() {
        XCTAssertNil(marker(target: nil))
    }

    func testTargetOnScreen_GetsARingWhereThePlanetIsDrawn() {
        // 300 right and 240 up in the world is 100 right and 80 up on screen.
        let ring = marker(target: CGPoint(x: 5300, y: 5240))
        guard case .ring(let center)? = ring?.placement else {
            return XCTFail("expected a ring, got \(String(describing: ring))")
        }
        XCTAssertEqual(center.x, 600, accuracy: 0.01)
        XCTAssertEqual(center.y, 320, accuracy: 0.01)
    }

    func testTargetAtTheShip_GetsARingInTheMiddle() {
        let ring = marker(target: ship)
        XCTAssertEqual(ring?.placement, .ring(center: CGPoint(x: 500, y: 400)))
        XCTAssertEqual(ring?.distance, 0)
    }

    func testTargetOffTheRight_ArrowOnTheRightEdgePointingRight() {
        assertArrow(marker(target: CGPoint(x: 9000, y: 5000)), at: CGPoint(x: 980, y: 400), angle: 0)
    }

    func testTargetOffTheLeft_ArrowOnTheLeftEdgePointingLeft() {
        assertArrow(marker(target: CGPoint(x: 1000, y: 5000)), at: CGPoint(x: 20, y: 400), angle: .pi)
    }

    func testTargetOffTheTop_ArrowOnTheTopEdgePointingUp() {
        // World y grows upward; the screen's grows downward.
        assertArrow(marker(target: CGPoint(x: 5000, y: 9000)), at: CGPoint(x: 500, y: 20), angle: -.pi / 2)
    }

    func testTargetOffTheBottom_ArrowOnTheBottomEdgePointingDown() {
        assertArrow(marker(target: CGPoint(x: 5000, y: 1000)), at: CGPoint(x: 500, y: 780), angle: .pi / 2)
    }

    func testTargetOffACorner_ArrowInThatCornerPointingDiagonally() {
        let square = CGSize(width: 800, height: 800)
        assertArrow(marker(target: CGPoint(x: 9000, y: 1000), view: square),
                    at: CGPoint(x: 780, y: 780), angle: .pi / 4)
        assertArrow(marker(target: CGPoint(x: 1000, y: 9000), view: square),
                    at: CGPoint(x: 20, y: 20), angle: -3 * .pi / 4)
    }

    func testArrow_FollowsTheLineFromTheShip() {
        // 4500 right and 900 up is 1500 right and 300 up on screen. The
        // right edge is 480 points from the middle, so the arrow sits there,
        // 96 points (300 x 480 / 1500) above the middle.
        assertArrow(marker(target: CGPoint(x: 9500, y: 5900)),
                    at: CGPoint(x: 980, y: 400 - 96), angle: atan2(-300.0, 1500.0))
    }

    func testArrow_StaysInsideTheSafeArea() {
        // The objective banner takes the top 120 points.
        let banner = EdgeInsets(top: 120, leading: 20, bottom: 20, trailing: 20)
        assertArrow(marker(target: CGPoint(x: 5000, y: 9000), insets: banner),
                    at: CGPoint(x: 500, y: 120), angle: -.pi / 2)
    }

    func testTargetUnderTheBanner_GetsAnArrowNotAHiddenRing() {
        // On the map, but 60 points from the top, where the banner sits.
        let banner = EdgeInsets(top: 120, leading: 20, bottom: 20, trailing: 20)
        let hidden = marker(target: CGPoint(x: 5000, y: 6020), insets: banner)
        assertArrow(hidden, at: CGPoint(x: 500, y: 120), angle: -.pi / 2)
    }

    // MARK: - Distance

    func testDistance_IsStraightLineInMapUnits() {
        XCTAssertEqual(marker(target: CGPoint(x: 8000, y: 9000))?.distance, 5000)
    }

    func testDistanceText_RoundsToTheNearestHundred() {
        XCTAssertEqual(marker(target: CGPoint(x: 7437, y: 5000))?.distanceText, "2400 away")
        XCTAssertEqual(marker(target: CGPoint(x: 5040, y: 5000))?.distanceText, "Here")
    }

    // MARK: - Which planet
}
