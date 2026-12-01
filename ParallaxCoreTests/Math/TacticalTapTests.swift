//
//  TacticalTapTests.swift
//  ParallaxCoreTests
//
//  A tap on the tactical map must land on the world point drawn under
//  the finger. The map draws with one scale for both axes
//  (visualWidth across, visualWidth * h / w down), so the conversion
//  back has to use that same scale, including after a pinch.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class TacticalTapTests: XCTestCase {

    private struct Map: TacticalOffset {}
    private let map = Map()

    // The iPad Pro 11-inch map, about 1600 × 1040 points.
    private let iPadMap = CGSize(width: 1600, height: 1040)

    private func heading(ofTapAt point: CGPoint, in size: CGSize, visualWidth: CGFloat) -> UInt8 {
        let target = map.worldLocation(ofTapAt: point, viewSize: size,
                                       myPositionX: 5000, myPositionY: 5000,
                                       visualWidth: visualWidth)
        return NetrekMath.calculateNetrekDirection(mePositionX: 5000, mePositionY: 5000,
                                                   destinationX: Double(target.x),
                                                   destinationY: Double(target.y))
    }

    func testTapAtCenter_IsOwnShip() {
        let target = map.worldLocation(ofTapAt: CGPoint(x: 800, y: 520), viewSize: iPadMap,
                                       myPositionX: 5000, myPositionY: 5000,
                                       visualWidth: 3000)
        XCTAssertEqual(target.x, 5000, accuracy: 0.001)
        XCTAssertEqual(target.y, 5000, accuracy: 0.001)
    }

    func testTap45DegreesUpRight_OnWideMap_Heads32() {
        // 200 points right and 200 points up from center.
        let direction = heading(ofTapAt: CGPoint(x: 1000, y: 320), in: iPadMap, visualWidth: 3000)
        XCTAssertEqual(direction, 32, "a 45° tap must steer 45°, whatever the map's shape")
    }

    func testTap45DegreesUpRight_AfterPinch_StillHeads32() {
        let direction = heading(ofTapAt: CGPoint(x: 1000, y: 320), in: iPadMap, visualWidth: 1500)
        XCTAssertEqual(direction, 32)
    }

    func testTapOnDrawnPlanet_LandsOnThatPlanet() {
        let planetX = 5300, planetY = 4800
        for visualWidth: CGFloat in [3000, 1500] {
            let drawn = CGPoint(
                x: map.xAbsolute(positionX: planetX, myPositionX: 5000,
                                 tacticalWidth: iPadMap.width, visualWidth: visualWidth),
                y: map.yAbsolute(positionY: planetY, myPositionY: 5000,
                                 tacticalHeight: iPadMap.height,
                                 visualHeight: visualWidth * iPadMap.height / iPadMap.width))
            let target = map.worldLocation(ofTapAt: drawn, viewSize: iPadMap,
                                           myPositionX: 5000, myPositionY: 5000,
                                           visualWidth: visualWidth)
            XCTAssertEqual(target.x, CGFloat(planetX), accuracy: 1, "visualWidth \(visualWidth)")
            XCTAssertEqual(target.y, CGFloat(planetY), accuracy: 1, "visualWidth \(visualWidth)")
        }
    }
}
