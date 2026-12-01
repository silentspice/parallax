//
//  MapInfoTests.swift
//  ParallaxCoreTests
//
//  The info pop-up (SSS-292). A Mac player on r/Netrek missed classic
//  planet info pop-ups: the info only went to the chat window.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class MapInfoTests: XCTestCase {

    func testSeenPlanet_OwnerResourcesAndArmies() {
        let text = MapInfoCard.planetText(name: "Rigel", seenByMyTeam: true, owner: .roman,
                                          agri: true, fuel: true, repair: false, armies: 4)
        XCTAssertEqual(text, .init(title: "Rigel", detail: "Roman · Agri, Fuel · 4 armies"))
    }

    func testPlanetWithNoResources_AndOneArmy() {
        let text = MapInfoCard.planetText(name: "Sol", seenByMyTeam: true, owner: .federation,
                                          agri: false, fuel: false, repair: false, armies: 1)
        XCTAssertEqual(text.detail, "Federation · 1 army")
    }

    func testUnseenPlanet_SaysSo() {
        let text = MapInfoCard.planetText(name: "Orion", seenByMyTeam: false, owner: .orion,
                                          agri: true, fuel: true, repair: true, armies: 30)
        XCTAssertEqual(text.detail, "No scanner information")
    }

    func testShip_ClassAndKills() {
        let text = MapInfoCard.playerText(label: "R3 (Hawke)", shipName: "Cruiser", kills: 2.5, cloaked: false)
        XCTAssertEqual(text, .init(title: "R3 (Hawke)", detail: "Cruiser · 2.50 kills"))
    }

    func testCloakedShip_NoPopUp() {
        XCTAssertNil(MapInfoCard.playerText(label: "R3", shipName: "Scout", kills: 0, cloaked: true))
    }

    func testTacticalPoint_IsTheInverseOfATap() {
        let size = CGSize(width: 900, height: 600)
        let point = MapInfoCard.tacticalPoint(x: 5300, y: 4900, myX: 5000, myY: 5000, viewSize: size, visualWidth: 3000)
        // 0.3 points per unit: 300 right, 100 down from the centre.
        XCTAssertEqual(point, CGPoint(x: 540, y: 330))
        XCTAssertNil(MapInfoCard.tacticalPoint(x: 9000, y: 5000, myX: 5000, myY: 5000, viewSize: size, visualWidth: 3000))
    }

    func testGalacticPoint_MatchesTheStrategicMap() {
        let point = MapInfoCard.galacticPoint(x: 2500, y: 7500, viewSize: CGSize(width: 800, height: 800))
        XCTAssertEqual(point, CGPoint(x: 200, y: 200))
    }

    func testCard_GoesAboveThePoint_OrBelowNearTheTop_AndStaysInside() {
        let view = CGSize(width: 800, height: 600)
        let card = CGSize(width: 230, height: 50)
        XCTAssertEqual(MapInfoCard.cardCentre(above: CGPoint(x: 400, y: 300), cardSize: card, in: view),
                       CGPoint(x: 400, y: 253))
        XCTAssertEqual(MapInfoCard.cardCentre(above: CGPoint(x: 400, y: 30), cardSize: card, in: view).y, 77)
        XCTAssertEqual(MapInfoCard.cardCentre(above: CGPoint(x: 10, y: 300), cardSize: card, in: view).x, 119)
    }

    // MARK: - Extended info, I (SSS-356)

    private func extended(cloaked: Bool = false, isMe: Bool = false, ship: ShipType? = .cruiser,
                          starbaseKills: Int = 0) -> MapInfoCard.Extended? {
        let record = MapInfoCard.PlayerRecord(
            shipName: ship == .starbase ? "Starbase" : "Cruiser", ship: ship, rank: "Commander", login: "hawke",
            kills: 2.5, tournamentTicks: 90_000, totalKills: 12, totalLosses: 4, maxKills: 3.5,
            planets: 5, armies: 40, starbaseKills: starbaseKills, starbaseLosses: 1, starbaseMaxKills: 2)
        return MapInfoCard.extendedPlayerText(label: "R3 (Hawke)", record: record, cloaked: cloaked, isMe: isMe)
    }

    func testExtended_ShowsTheClassicStats() {
        let text = extended()
        XCTAssertEqual(text?.title, "R3 (Hawke)")
        XCTAssertEqual(text?.lines, [
            "Cruiser · 2.50 kills",
            "Commander · login hawke",
            "2.50 hours played",
            "12 kills, 4 losses, best 3.50 in one life",
            "5 planets taken, 40 armies bombed",
        ])
    }

    func testExtended_StarbaseAddsItsOwnRecord() {
        let lines = extended(ship: .starbase, starbaseKills: 7)?.lines ?? []
        XCTAssertEqual(lines.last, "As a starbase: 7 kills, 1 loss, best 2.00")
    }

    func testExtended_CloakedShip_NothingButYourOwn() {
        XCTAssertNil(extended(cloaked: true))
        XCTAssertNotNil(extended(cloaked: true, isMe: true), "COW's I works on your own ship")
    }

    func testShowExtended_ThenISecondTimeCloses() {
        let info = MapInfo.shared
        info.toggleExtended(.player(2))
        XCTAssertEqual(info.target, .player(2))
        XCTAssertTrue(info.extended)
        info.toggleExtended(.player(5))
        XCTAssertNil(info.target, "as COW, a second I closes the window")
        info.show(.planet(1))
        XCTAssertFalse(info.extended, "i shows the short card")
        info.hide()
    }

    func testShow_ThenHide() {
        let info = MapInfo.shared
        info.show(.planet(3))
        XCTAssertEqual(info.target, .planet(3))
        info.show(.player(5))
        XCTAssertEqual(info.target, .player(5))
        info.hide()
        XCTAssertNil(info.target)
    }
}
