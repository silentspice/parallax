//
//  ServerViewBoxTests.swift
//  ParallaxCoreTests
//
//  The classic server's view box (#80): enemy fire outside a 2,000-unit
//  square around your ship is never sent, so the map dims it on public
//  servers.
//

import XCTest
@testable import Parallax

final class ServerViewBoxTests: XCTestCase {

    func testSquareMapAtTheDefaultZoom_BoxIsTwoThirdsOfIt() {
        // 3,000 units across 900 points: the 2,000-unit box is 600 points, centred.
        let box = ServerViewBox.rect(in: CGSize(width: 900, height: 900), visualWidth: 3000)
        XCTAssertEqual(box, CGRect(x: 150, y: 150, width: 600, height: 600))
    }

    func testWideMap_BoxStaysSquareAndCentred() {
        // 16:9 at the classic scale on its short side (5,333 across).
        let size = CGSize(width: 1600, height: 900)
        let box = ServerViewBox.rect(in: size, visualWidth: 3000 * 16 / 9)
        XCTAssertEqual(box?.width ?? 0, 600, accuracy: 0.001)
        XCTAssertEqual(box?.height ?? 0, 600, accuracy: 0.001)
        XCTAssertEqual(box?.midX ?? 0, 800, accuracy: 0.001)
        XCTAssertEqual(box?.midY ?? 0, 450, accuracy: 0.001)
    }

    func testZoomedIn_ViewInsideTheBox_NothingToDim() {
        XCTAssertNil(ServerViewBox.rect(in: CGSize(width: 900, height: 900), visualWidth: 2000))
        XCTAssertNil(ServerViewBox.rect(in: CGSize(width: 900, height: 900), visualWidth: 1500))
    }

    func testZoomedInOnAWideMap_OnlyTheSidesAreDimmed() {
        // 2,000 across 1600 x 900: the box is 1600 points square, so it covers the view.
        XCTAssertNil(ServerViewBox.rect(in: CGSize(width: 1600, height: 900), visualWidth: 2000))
        // 2,500 across: 1280 points, so the sides are outside.
        let box = ServerViewBox.rect(in: CGSize(width: 1600, height: 900), visualWidth: 2500)
        XCTAssertEqual(box?.width ?? 0, 1280, accuracy: 0.001)
    }

    func testOnlyPublicServers() {
        XCTAssertTrue(ServerViewBox.applies(connectedHost: "pickled.netrek.org", isLocal: false))
        XCTAssertFalse(ServerViewBox.applies(connectedHost: "local", isLocal: true))
        XCTAssertFalse(ServerViewBox.applies(connectedHost: nil, isLocal: false))
    }

    func testOffByDefault_AndTheSwitchHidesIt() {
        XCTAssertFalse(ServerViewBox.shownByDefault)
        XCTAssertFalse(ServerViewBox.applies(connectedHost: "pickled.netrek.org", isLocal: false, switchedOn: false))
    }

    func testEmptyView_NoBox() {
        XCTAssertNil(ServerViewBox.rect(in: .zero, visualWidth: 3000))
    }
}
