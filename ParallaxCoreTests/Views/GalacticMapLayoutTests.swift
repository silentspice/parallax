//
//  GalacticMapLayoutTests.swift
//  ParallaxCoreTests
//
//  The Mac galactic map (SSS-313): each planet gets a marker with its name
//  beside it, each ship a dot at its true position with its letter beside
//  it, names never draw on top of each other or stray far from their
//  marker, and only ships in play are drawn (empty slots put a stray glyph
//  in the top-left corner).
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class GalacticMapLayoutTests: XCTestCase {
    private let mapSize = CGSize(width: 800, height: 800)
    private var bounds: CGRect { CGRect(origin: .zero, size: mapSize).insetBy(dx: 12, dy: 12) }
    private let nameSize = CGSize(width: 26, height: 16)
    private let middle = NetrekMath.galacticSize / 2

    private func label(_ x: CGFloat, _ y: CGFloat, _ size: CGSize? = nil) -> GalacticMapLayout.Label {
        GalacticMapLayout.Label(anchor: CGPoint(x: x, y: y), size: size ?? nameSize)
    }

    private func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        let shared = a.intersection(b)
        return !shared.isNull && shared.width > 0.01 && shared.height > 0.01
    }

    /// How far a rectangle's nearest edge is from a point.
    private func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }

    // MARK: - Where things are drawn

    func testAWorldPoint_IsDrawnAtTheSamePlaceAsTheInfoPopUp() {
        let galaxy = NetrekMath.galacticSize
        XCTAssertEqual(MapInfoCard.galacticPoint(x: galaxy / 4, y: galaxy * 3 / 4, viewSize: mapSize),
                       CGPoint(x: 200, y: 200))
    }

    // MARK: - Planet names

    func testALonePlanet_HasItsNameJustRightOfTheMarker() {
        let rects = GalacticMapLayout.placePlanetLabels([label(400, 400)], in: bounds)
        let marker = GalacticMapLayout.markerRect(at: CGPoint(x: 400, y: 400))
        XCTAssertEqual(rects.count, 1)
        XCTAssertFalse(overlaps(rects[0], marker), "The name must not cover the marker")
        XCTAssertGreaterThanOrEqual(rects[0].minX, marker.maxX)
        XCTAssertLessThan(rects[0].minX - marker.maxX, 8, "The name sits beside its marker")
        XCTAssertEqual(rects[0].midY, 400, accuracy: 0.5)
    }

    func testTwoPlanetsSideBySide_NamesDoNotOverlap() {
        let rects = GalacticMapLayout.placePlanetLabels([label(400, 400), label(415, 404)], in: bounds)
        XCTAssertFalse(overlaps(rects[0], rects[1]))
    }

    func testACluster_NoNameOverlapsAnotherNameOrAMarker() {
        let anchors: [CGPoint] = [
            CGPoint(x: 300, y: 300), CGPoint(x: 320, y: 305), CGPoint(x: 310, y: 322),
            CGPoint(x: 290, y: 318), CGPoint(x: 330, y: 290)
        ]
        let rects = GalacticMapLayout.placePlanetLabels(anchors.map { label($0.x, $0.y) }, in: bounds)
        let markers = anchors.map { GalacticMapLayout.markerRect(at: $0) }
        for i in rects.indices {
            for j in rects.indices where j != i {
                XCTAssertFalse(overlaps(rects[i], rects[j]), "names \(i) and \(j) overlap")
            }
            for (j, marker) in markers.enumerated() {
                XCTAssertFalse(overlaps(rects[i], marker), "name \(i) covers marker \(j)")
            }
        }
    }

    func testAPackedCluster_NamesStayCloseToTheirMarkers() {
        // Too packed for every name to find a clear spot. Clicking a name
        // aims at the pointer, so a name far from its planet would miss it.
        let anchors = (0..<12).map { CGPoint(x: 400 + CGFloat($0 % 4) * 8, y: 400 + CGFloat($0 / 4) * 8) }
        let rects = GalacticMapLayout.placePlanetLabels(anchors.map { label($0.x, $0.y) }, in: bounds)
        for (rect, anchor) in zip(rects, anchors) {
            XCTAssertLessThanOrEqual(distance(from: anchor, to: rect), GalacticMapLayout.maxLabelDistance + 0.01)
        }
    }

    func testAPlanetAtTheRightEdge_KeepsItsNameOnTheMap() {
        let rects = GalacticMapLayout.placePlanetLabels([label(bounds.maxX - 4, 400)], in: bounds)
        XCTAssertTrue(bounds.contains(rects[0]), "\(rects[0]) is off the map")
    }

    func testAPlanetInTheTopLeftCorner_KeepsItsNameOnTheMap() {
        let rects = GalacticMapLayout.placePlanetLabels([label(bounds.minX + 2, bounds.minY + 2)], in: bounds)
        XCTAssertTrue(bounds.contains(rects[0]), "\(rects[0]) is off the map")
    }

    func testACrowdedClusterAtTheEdge_NoNameCoversItsOwnMarker() {
        let anchors = (0..<8).map { CGPoint(x: bounds.maxX - 3 - CGFloat($0 % 2) * 9, y: 400 + CGFloat($0 / 2) * 9) }
        let rects = GalacticMapLayout.placePlanetLabels(anchors.map { label($0.x, $0.y) }, in: bounds)
        for (rect, anchor) in zip(rects, anchors) {
            XCTAssertFalse(overlaps(rect, GalacticMapLayout.markerRect(at: anchor)), "\(rect) covers its marker")
            XCTAssertTrue(bounds.contains(rect), "\(rect) is off the map")
            XCTAssertLessThanOrEqual(distance(from: anchor, to: rect), GalacticMapLayout.maxLabelDistance + 0.01)
        }
    }

    func testTheSameGalaxy_GetsTheSameLayout() {
        let labels = [label(400, 400), label(415, 404), label(405, 390)]
        XCTAssertEqual(GalacticMapLayout.placePlanetLabels(labels, in: bounds),
                       GalacticMapLayout.placePlanetLabels(labels, in: bounds))
    }

    func testPlanetNames_AreWorkedOutOncePerMapSize() {
        let cache = GalacticMapLayout.PlanetLabelCache()
        let labels = [label(400, 400), label(415, 404)]
        let first = cache.rects(for: labels, in: bounds)
        XCTAssertEqual(cache.rects(for: labels, in: bounds), first)
        XCTAssertEqual(cache.layouts, 1, "Planets don't move, so the same map reuses the layout")
        _ = cache.rects(for: labels, in: bounds.insetBy(dx: 10, dy: 10))
        XCTAssertEqual(cache.layouts, 2, "A new map size lays the names out again")
    }

    // MARK: - Ships

    func testAShipsDot_IsAtItsTruePosition() {
        let dot = GalacticMapLayout.shipDotRect(at: CGPoint(x: 600, y: 600))
        XCTAssertEqual(dot.midX, 600, accuracy: 0.01)
        XCTAssertEqual(dot.midY, 600, accuracy: 0.01)
    }

    func testAShipInOpenSpace_HasItsLetterJustRightOfItsDot() {
        let rects = GalacticMapLayout.placeShipLabels([label(600, 600)], avoiding: [], in: bounds)
        let dot = GalacticMapLayout.shipDotRect(at: CGPoint(x: 600, y: 600))
        XCTAssertFalse(overlaps(rects[0], dot))
        XCTAssertGreaterThanOrEqual(rects[0].minX, dot.maxX)
        XCTAssertEqual(rects[0].midY, 600, accuracy: 0.5)
    }

    func testAShipJustAboveAPlanetName_PutsItsLetterClearOfIt() {
        // Can and R3 drew on top of each other on the live map.
        let planetRects = GalacticMapLayout.placePlanetLabels([label(400, 400)], in: bounds)
        let occupied = planetRects + [GalacticMapLayout.markerRect(at: CGPoint(x: 400, y: 400))]
        let shipAt = CGPoint(x: planetRects[0].midX, y: planetRects[0].minY - 3)
        let ship = GalacticMapLayout.placeShipLabels([label(shipAt.x, shipAt.y, CGSize(width: 18, height: 16))],
                                                     avoiding: occupied, in: bounds)
        for rect in occupied {
            XCTAssertFalse(overlaps(ship[0], rect))
        }
        XCTAssertLessThanOrEqual(distance(from: shipAt, to: ship[0]), GalacticMapLayout.maxLabelDistance + 0.01)
    }

    func testAShipRightOnAPlanetName_KeepsItsLetterClose() {
        // No clear spot nearby: the letter may overlap rather than wander off.
        let planetRects = GalacticMapLayout.placePlanetLabels([label(400, 400)], in: bounds)
        let occupied = planetRects + [GalacticMapLayout.markerRect(at: CGPoint(x: 400, y: 400))]
        let shipAt = CGPoint(x: planetRects[0].midX, y: planetRects[0].midY)
        let ship = GalacticMapLayout.placeShipLabels([label(shipAt.x, shipAt.y, CGSize(width: 18, height: 16))],
                                                     avoiding: occupied, in: bounds)
        XCTAssertLessThanOrEqual(distance(from: shipAt, to: ship[0]), GalacticMapLayout.maxLabelDistance + 0.01)
        XCTAssertFalse(overlaps(ship[0], GalacticMapLayout.shipDotRect(at: shipAt)), "The letter never hides its dot")
    }

    func testTwoShipsInTheSamePlace_DoNotOverlap() {
        let rects = GalacticMapLayout.placeShipLabels([label(500, 500), label(502, 501)], avoiding: [], in: bounds)
        XCTAssertFalse(overlaps(rects[0], rects[1]))
    }

    func testManyShipsInOnePlace_LettersMoveOnlyAShortWay() {
        let ships = (0..<10).map { label(500 + CGFloat($0), 500) }
        let rects = GalacticMapLayout.placeShipLabels(ships, avoiding: [], in: bounds)
        for (rect, ship) in zip(rects, ships) {
            XCTAssertLessThanOrEqual(distance(from: ship.anchor, to: rect), GalacticMapLayout.maxLabelDistance + 0.01)
        }
    }

    func testAShipsLetter_DoesNotJumpWhenALaterShipMoves() {
        let first = label(500, 500)
        let before = GalacticMapLayout.placeShipLabels([first, label(530, 500)], avoiding: [], in: bounds)
        let after = GalacticMapLayout.placeShipLabels([first, label(512, 503)], avoiding: [], in: bounds)
        XCTAssertEqual(before[0], after[0])
    }

    // MARK: - Which ships are drawn

    func testOnlyShipsInPlay_AreDrawn() {
        XCTAssertTrue(MapInfoCard.shipIsInPlay(status: .alive, x: middle, y: middle))
        XCTAssertTrue(MapInfoCard.shipIsInPlay(status: .explode, x: middle, y: middle))
        for status in [SlotStatus.free, .outfit, .dead, .observe] {
            XCTAssertFalse(MapInfoCard.shipIsInPlay(status: status, x: middle, y: middle), "\(status)")
        }
    }

    func testAShipOutsideTheGalaxy_IsNotDrawn() {
        XCTAssertFalse(MapInfoCard.shipIsInPlay(status: .alive, x: -1, y: middle))
        XCTAssertFalse(MapInfoCard.shipIsInPlay(status: .alive, x: middle, y: NetrekMath.galacticSize + 1))
    }
}
