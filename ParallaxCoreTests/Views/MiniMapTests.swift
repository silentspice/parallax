//
//  MiniMapTests.swift
//  ParallaxCoreTests
//
//  The small galactic map in a corner of the iPad and Apple TV game
//  screen (SSS-268): planet markers in their owner's colour, ships as
//  dots, your own ship picked out, and the patch the tactical map shows.
//  It uses the Mac galactic map's markers and dots (GalacticMapLayout),
//  and draws no names.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class MiniMapTests: XCTestCase {

    private let side: CGFloat = 200
    private let galaxy = NetrekMath.galacticSize

    private func planet(x: Int, y: Int, owner: Team = .federation, seen: Bool = true) -> MiniMapContent.PlanetInput {
        .init(x: x, y: y, owner: owner, seen: seen)
    }

    private func ship(slot: Int, x: Int, y: Int, team: Team = .roman, status: SlotStatus = .alive,
                      cloaked: Bool = false) -> MiniMapContent.ShipInput {
        .init(slot: slot, x: x, y: y, team: team, status: status, cloaked: cloaked)
    }

    // MARK: - Planets

    func testPlanetMarker_IsTheGalacticMapMarker_AtItsPlace() {
        let marks = MiniMapContent.planets([planet(x: galaxy / 2, y: galaxy / 4)], side: side)
        XCTAssertEqual(marks.count, 1)
        // North is up: a low y is near the bottom.
        let expected = GalacticMapLayout.markerRect(at: CGPoint(x: 100, y: 150))
        XCTAssertEqual(marks[0].rect, expected)
        XCTAssertEqual(marks[0].team, .federation)
        XCTAssertTrue(marks[0].seen)
    }

    func testUnseenPlanet_IsMarkedAsUnseen() {
        let marks = MiniMapContent.planets([planet(x: 100, y: 100, owner: .orion, seen: false)], side: side)
        XCTAssertFalse(marks[0].seen)
    }

    func testPlanetsOnlyChange_WhenAPlanetChanges() {
        // The planet layer is redrawn only when its marks differ, which
        // for planets means an owner or what the team has seen.
        let a = MiniMapContent.planets([planet(x: 100, y: 100)], side: side)
        let b = MiniMapContent.planets([planet(x: 100, y: 100)], side: side)
        let c = MiniMapContent.planets([planet(x: 100, y: 100, owner: .kazari)], side: side)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    // MARK: - Ships

    func testShipsInPlay_AreDots_AndYoursIsPickedOut() {
        let ships = [
            ship(slot: 0, x: 2000, y: 2000, team: .federation),
            ship(slot: 1, x: 8000, y: 8000)
        ]
        let marks = MiniMapContent.ships(ships, me: 0, side: side)
        XCTAssertEqual(marks.count, 2)
        let mine = marks.first { $0.slot == 0 }, theirs = marks.first { $0.slot == 1 }
        XCTAssertEqual(mine?.rect, GalacticMapLayout.shipDotRect(at: CGPoint(x: 40, y: 160)))
        XCTAssertEqual(mine?.isMe, true)
        XCTAssertEqual(theirs?.isMe, false)
        // Your own ship draws last, so nothing covers it.
        XCTAssertTrue(MiniMapContent.ships(Array(ships.reversed()), me: 0, side: side).last!.isMe)
    }

    func testDeadAndFreeSlots_AndShipsOutsideTheGalaxy_AreLeftOff() {
        let ships = [
            ship(slot: 0, x: 2000, y: 2000, status: .free),
            ship(slot: 1, x: 2000, y: 2000, status: .dead),
            ship(slot: 2, x: -500, y: 2000),
            ship(slot: 3, x: 3000, y: 3000, status: .explode)
        ]
        XCTAssertEqual(MiniMapContent.ships(ships, me: 9, side: side).map(\.slot), [3])
    }

    func testCloakedShip_IsDrawnGrey() {
        let marks = MiniMapContent.ships([ship(slot: 4, x: 5000, y: 5000, cloaked: true)], me: 0, side: side)
        XCTAssertTrue(marks[0].cloaked)
    }

    // MARK: - The tactical patch

    func testViewPatch_ShowsWhatTheTacticalMapShows() {
        // 2,500 units across a 4:3 view, centred on you.
        let rect = MiniMapContent.viewPatch(myX: 5000, myY: 5000, visualWidth: 2500,
                                            viewSize: CGSize(width: 1200, height: 900), side: side)
        XCTAssertEqual(rect.width, 50, accuracy: 0.01)       // 2,500 of 10,000 across 200 points
        XCTAssertEqual(rect.height, 37.5, accuracy: 0.01)
        XCTAssertEqual(rect.midX, 100, accuracy: 0.01)
        XCTAssertEqual(rect.midY, 100, accuracy: 0.01)
    }

    func testViewPatch_IsEmpty_ForAnEmptyView() {
        XCTAssertTrue(MiniMapContent.viewPatch(myX: 5000, myY: 5000, visualWidth: 2500,
                                               viewSize: .zero, side: side).isEmpty)
    }

    // MARK: - Look

    func testBackgroundIsOpaque_SoNothingOnTheTacticalMapShowsThrough() {
        // Edge labels of planets off screen sat under a see-through map.
        XCTAssertEqual(MiniMapView.backgroundOpacity, 1)
    }

    // MARK: - Setting

    func testOnByDefault() {
        XCTAssertTrue(MiniMapSetting.shownByDefault)
    }

    func testSettingText_IsPlain() {
        for text in [MiniMapSetting.title, MiniMapSetting.detail, MiniMapSetting.showLabel, MiniMapSetting.hideHint] {
            XCTAssertFalse(text.contains("—"), text)
            XCTAssertFalse(text.lowercased().contains("phaser"), text)
            XCTAssertFalse(text.isEmpty)
        }
    }
}
