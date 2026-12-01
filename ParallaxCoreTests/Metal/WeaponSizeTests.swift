//
//  WeaponSizeTests.swift
//  ParallaxCoreTests
//
//  Torpedoes and plasma scale with the zoom but never shrink below a size
//  you can see. A small Mac tactical pane drew torpedoes about 2 points
//  wide (SSS-266).
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class WeaponSizeTests: XCTestCase {

    private func torpedo(viewW: Float, visualWidth: Float = 3000, pixelsPerPoint: Float) -> Float {
        MetalTacticalRenderer.weaponSize(worldSize: NetrekMath.torpedoSize, viewW: viewW, visualWidth: visualWidth,
                                         minimumPoints: MetalTacticalRenderer.minimumTorpedoPoints,
                                         pixelsPerPoint: pixelsPerPoint)
    }

    func testSmallRetinaMacPane_TorpedoIsAtLeastTheMinimumInPoints() {
        // A 700 pt pane on Retina: 1400 px, which used to give 4.7 px (2.3 pt).
        let pixels = torpedo(viewW: 1400, pixelsPerPoint: 2)

        XCTAssertEqual(pixels / 2, MetalTacticalRenderer.minimumTorpedoPoints, accuracy: 0.001)
    }

    func testNonRetinaPane_MinimumIsInPointsToo() {
        XCTAssertEqual(torpedo(viewW: 700, pixelsPerPoint: 1), MetalTacticalRenderer.minimumTorpedoPoints, accuracy: 0.001)
    }

    func testLargeView_TorpedoStillScalesWithTheZoom() {
        // An Apple TV at 4K with the iPad/TV zoom: 3840 px across 1500 units.
        let pixels = torpedo(viewW: 3840, visualWidth: 1500, pixelsPerPoint: 2)

        XCTAssertEqual(pixels, 25.6, accuracy: 0.001)
    }

    func testPlasma_HasItsOwnLargerMinimum() {
        let pixels = MetalTacticalRenderer.weaponSize(worldSize: NetrekMath.plasmaSize, viewW: 1400, visualWidth: 3000,
                                                      minimumPoints: MetalTacticalRenderer.minimumPlasmaPoints,
                                                      pixelsPerPoint: 2)

        XCTAssertEqual(pixels, MetalTacticalRenderer.minimumPlasmaPoints * 2, accuracy: 0.001)
        XCTAssertGreaterThan(MetalTacticalRenderer.minimumPlasmaPoints, MetalTacticalRenderer.minimumTorpedoPoints)
    }
}
