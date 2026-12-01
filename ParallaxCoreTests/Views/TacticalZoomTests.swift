//
//  TacticalZoomTests.swift
//  ParallaxCoreTests
//
//  How much space the iPad and Apple TV tactical map shows (SSS-325).
//  Larger game views zoom in, so a ship is drawn bigger there instead of
//  the same patch of space only stretched. The scale comes from the view's
//  size alone (no device checks), changes smoothly with it, and never
//  shows more than the classic server's view box across the shorter side.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class TacticalZoomTests: XCTestCase {

    // Game views in landscape, under the HUD's top line.
    private let smallIPad = CGSize(width: 1133, height: 700)      // iPad mini
    private let elevenInch = CGSize(width: 1210, height: 790)     // iPad Pro 11-inch
    private let thirteenInch = CGSize(width: 1376, height: 968)   // iPad Pro 13-inch
    private let splitScreen = CGSize(width: 906, height: 968)     // 13-inch, two-thirds split
    private let appleTV = CGSize(width: 1920, height: 1080)

    /// Points on screen per game unit: how big a ship is drawn.
    private func pointsPerUnit(_ size: CGSize, pinch: CGFloat = 1) -> CGFloat {
        size.width / TacticalZoom.visualWidth(for: size, pinch: pinch)
    }

    /// Game units shown across the view's shorter side.
    private func shortSideSpan(_ size: CGSize, pinch: CGFloat = 1) -> CGFloat {
        min(size.width, size.height) / pointsPerUnit(size, pinch: pinch)
    }

    func testSmallIPad_ShowsWhatItShowsToday() {
        XCTAssertEqual(TacticalZoom.visualWidth(for: smallIPad), TacticalZoom.classicVisualWidth, accuracy: 1)
    }

    func testThirteenInch_ZoomsIn_SoShipsAreClearlyBigger() {
        XCTAssertLessThan(TacticalZoom.visualWidth(for: thirteenInch), 2600)
        // Today a 13-inch ship is only as much bigger as the screen is wider.
        XCTAssertGreaterThan(pointsPerUnit(thirteenInch), pointsPerUnit(smallIPad) * 1.4)
    }

    func testElevenInch_SitsBetweenTheSmallAndLargeIPads() {
        let eleven = pointsPerUnit(elevenInch)
        XCTAssertGreaterThanOrEqual(eleven, pointsPerUnit(smallIPad))
        XCTAssertLessThan(eleven, pointsPerUnit(thirteenInch))
    }

    func testSplitScreen_DrawsShipsAboutAsBigAsFullScreen() {
        // Today a split window shows the full 3,000 units across a
        // narrower view, so everything shrinks.
        let split = pointsPerUnit(splitScreen)
        XCTAssertGreaterThan(split, splitScreen.width / TacticalZoom.classicVisualWidth * 1.5)
        XCTAssertEqual(split, pointsPerUnit(thirteenInch), accuracy: pointsPerUnit(thirteenInch) * 0.15)
    }

    func testAppleTV_LooksAsBefore() {
        XCTAssertEqual(TacticalZoom.visualWidth(for: appleTV), TacticalZoom.classicVisualWidth,
                       accuracy: TacticalZoom.classicVisualWidth * 0.03)
    }

    func testNeverShowsMoreThanTheServerBoxAcrossTheShorterSide() {
        let box = 2 * ServerViewBox.halfSide
        for width in stride(from: CGFloat(500), through: 2800, by: 37) {
            for height in stride(from: CGFloat(400), through: 2100, by: 41) {
                let size = CGSize(width: width, height: height)
                XCTAssertLessThanOrEqual(shortSideSpan(size), box + 0.5, "\(size)")
                XCTAssertLessThanOrEqual(TacticalZoom.visualWidth(for: size), TacticalZoom.classicVisualWidth + 0.5, "\(size)")
                // Pinching out stops at the same limits.
                XCTAssertLessThanOrEqual(shortSideSpan(size, pinch: 0.1), box + 0.5, "\(size)")
                XCTAssertLessThanOrEqual(TacticalZoom.visualWidth(for: size, pinch: 0.1),
                                         TacticalZoom.classicVisualWidth + 0.5, "\(size)")
            }
        }
    }

    func testScaleChangesSmoothlyWithTheViewSize() {
        // No size where the zoom jumps: one point more never changes a
        // ship's size by more than half a percent.
        for aspect: CGFloat in [4.0 / 3.0, 1.62, 16.0 / 9.0] {
            var previous = pointsPerUnit(CGSize(width: 500 * aspect, height: 500))
            for height in stride(from: CGFloat(501), through: 1500, by: 1) {
                let now = pointsPerUnit(CGSize(width: height * aspect, height: height))
                XCTAssertEqual(now, previous, accuracy: previous * 0.005, "height \(height) aspect \(aspect)")
                previous = now
            }
        }
        // And bigger views never draw ships smaller.
        var last: CGFloat = 0
        for side in stride(from: CGFloat(500), through: 2000, by: 10) {
            let now = pointsPerUnit(CGSize(width: side * 4 / 3, height: side))
            XCTAssertGreaterThanOrEqual(now, last - 0.0001, "side \(side)")
            last = now
        }
    }

    func testEmptyViewUsesTheClassicWidth() {
        XCTAssertEqual(TacticalZoom.visualWidth(for: .zero), TacticalZoom.classicVisualWidth)
    }

    // MARK: - Pinch

    func testPinchZoomsInFromTheDefault() {
        let base = TacticalZoom.visualWidth(for: thirteenInch)
        XCTAssertEqual(TacticalZoom.visualWidth(for: thirteenInch, pinch: 2), base / 2, accuracy: 0.5)
    }

    func testPinchInStopsAtTheMostZoom() {
        let base = TacticalZoom.visualWidth(for: thirteenInch)
        XCTAssertEqual(TacticalZoom.visualWidth(for: thirteenInch, pinch: 100), base / TacticalZoom.maximumPinch,
                       accuracy: 0.5)
    }

    func testPinchOutStopsAtTheServerBox() {
        // The 13-inch default is inside the box, so it can pinch out to it.
        let box = 2 * ServerViewBox.halfSide
        XCTAssertEqual(shortSideSpan(thirteenInch, pinch: 0.1), box, accuracy: 0.5)
        // The small iPad already shows today's 3,000 across: no further.
        XCTAssertEqual(TacticalZoom.visualWidth(for: smallIPad, pinch: 0.1), TacticalZoom.classicVisualWidth,
                       accuracy: 0.5)
    }

    func testClampedPinchKeepsTheGestureInRange() {
        // The pinch kept after a gesture ends never wanders past the limits,
        // so the next pinch starts from what is on screen.
        XCTAssertEqual(TacticalZoom.clampedPinch(100, for: thirteenInch), TacticalZoom.maximumPinch, accuracy: 0.001)
        let widest = TacticalZoom.clampedPinch(0.01, for: thirteenInch)
        XCTAssertEqual(TacticalZoom.visualWidth(for: thirteenInch, pinch: widest),
                       TacticalZoom.visualWidth(for: thirteenInch, pinch: 0.01), accuracy: 0.5)
        XCTAssertEqual(TacticalZoom.clampedPinch(0.01, for: smallIPad), 1, accuracy: 0.001)
    }

    // MARK: - Aiming after the zoom

    private struct Map: TacticalOffset {}

    func testTapOnADrawnPlanet_LandsOnIt_AtEveryZoom() {
        let map = Map()
        let planetX = 5400, planetY = 4700
        for size in [smallIPad, thirteenInch, splitScreen] {
            for pinch: CGFloat in [1, 2, 0.5] {
                let visualWidth = TacticalZoom.visualWidth(for: size, pinch: pinch)
                // Where the map draws the planet: one scale for both axes.
                let drawn = CGPoint(
                    x: map.xAbsolute(positionX: planetX, myPositionX: 5000,
                                     tacticalWidth: size.width, visualWidth: visualWidth),
                    y: map.yAbsolute(positionY: planetY, myPositionY: 5000,
                                     tacticalHeight: size.height,
                                     visualHeight: visualWidth * size.height / size.width))
                let target = map.worldLocation(ofTapAt: drawn, viewSize: size,
                                               myPositionX: 5000, myPositionY: 5000,
                                               visualWidth: visualWidth)
                XCTAssertEqual(target.x, CGFloat(planetX), accuracy: 1, "\(size) pinch \(pinch)")
                XCTAssertEqual(target.y, CGFloat(planetY), accuracy: 1, "\(size) pinch \(pinch)")
            }
        }
    }

    func testTapSteersTheSameWayAtEveryZoom() {
        let map = Map()
        // 300 points right and 300 up from the middle is 45 degrees.
        for size in [smallIPad, thirteenInch, splitScreen, appleTV] {
            let tap = CGPoint(x: size.width / 2 + 300, y: size.height / 2 - 300)
            let target = map.worldLocation(ofTapAt: tap, viewSize: size, myPositionX: 5000, myPositionY: 5000,
                                           visualWidth: TacticalZoom.visualWidth(for: size))
            let direction = NetrekMath.calculateNetrekDirection(mePositionX: 5000, mePositionY: 5000,
                                                                destinationX: Double(target.x),
                                                                destinationY: Double(target.y))
            XCTAssertEqual(direction, 32, "\(size)")
        }
    }
}
