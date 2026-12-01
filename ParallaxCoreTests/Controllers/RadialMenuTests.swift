//
//  RadialMenuTests.swift
//  ParallaxCoreTests
//
//  The Right Trigger quick menu (SSS-21):
//  which wedge a stick picks, the centre that cancels, the tolerance that
//  keeps a resting thumb from flickering, RT tap for plasma against hold
//  for the menu, and how tractor and pressor choose their ship.
//

import XCTest
import CoreGraphics
import NetrekProtocol
@testable import Parallax

final class RadialMenuSelectorTests: XCTestCase {

    private func picked(_ x: Float, _ y: Float) -> RadialMenuCommand? {
        var selector = RadialMenuSelector()
        selector.update(x: x, y: y)
        return selector.selection
    }

    /// A stick at `degrees` clockwise from up, pushed `travel` of the way.
    private func stick(_ degrees: Double, _ travel: Float = 1) -> (Float, Float) {
        let radians = degrees * .pi / 180
        return (Float(sin(radians)) * travel, Float(cos(radians)) * travel)
    }

    func testTheCommonFour_AreOnTheStraightDirections() {
        XCTAssertEqual(picked(0, 1), .tractorOn)
        XCTAssertEqual(picked(1, 0), .pressorOn)
        XCTAssertEqual(picked(0, -1), .lockStarbasePlanet)
        XCTAssertEqual(picked(-1, 0), .tractorPressorOff)
    }

    func testTheRareFour_AreOnTheDiagonals() {
        XCTAssertEqual(picked(0.7, 0.7), .dockingPermission)
        XCTAssertEqual(picked(0.7, -0.7), .practiceRobot)
        XCTAssertEqual(picked(-0.7, -0.7), .refit)
        XCTAssertEqual(picked(-0.7, 0.7), .coup)
    }

    func testTheCommonWedges_AreTwiceTheSizeOfTheRareOnes() {
        for command in RadialMenuCommand.allCases {
            XCTAssertEqual(command.span, command.needsTarget || command == .tractorPressorOff ? 60 : 30, "\(command)")
        }
        XCTAssertEqual(RadialMenuCommand.allCases.map(\.span).reduce(0, +), 360)
    }

    func testEveryAngle_FallsInExactlyOneWedge() {
        for degrees in stride(from: 0.0, to: 360.0, by: 0.5) {
            let owners = RadialMenuCommand.allCases.filter { $0.contains(degrees: degrees, tolerance: 0) }
            XCTAssertEqual(owners.count, 1, "\(degrees)")
        }
    }

    func testJustInsideTheEdges_PicksTheBigWedge() {
        let (x, y) = stick(29)
        XCTAssertEqual(picked(x, y), .tractorOn)
        let (x2, y2) = stick(31)
        XCTAssertEqual(picked(x2, y2), .dockingPermission)
    }

    func testCentre_PicksNothing() {
        XCTAssertNil(picked(0, 0))
        XCTAssertNil(picked(0.1, -0.1), "drift near the centre")
    }

    func testAHalfPush_IsNeededToPick() {
        XCTAssertNil(picked(0, 0.45))
        XCTAssertEqual(picked(0, 0.55), .tractorOn)
    }

    func testDriftPastAnEdge_KeepsTheWedge() {
        var selector = RadialMenuSelector()
        selector.update(x: 0, y: 1)
        let (x, y) = stick(36)   // 6 degrees into Docking
        selector.update(x: x, y: y)
        XCTAssertEqual(selector.selection, .tractorOn, "within the tolerance")
        let (x2, y2) = stick(45)
        selector.update(x: x2, y: y2)
        XCTAssertEqual(selector.selection, .dockingPermission, "well past the edge")
    }

    func testEasingOff_KeepsTheWedge_UntilNearTheCentre() {
        var selector = RadialMenuSelector()
        selector.update(x: 0, y: 1)
        selector.update(x: 0, y: 0.35)
        XCTAssertEqual(selector.selection, .tractorOn)
        selector.update(x: 0, y: 0.2)
        XCTAssertNil(selector.selection, "back at the centre cancels")
    }

    func testAStickAlreadyAiming_PicksNothingUntilItRecentres() {
        var selector = RadialMenuSelector(stickX: 0, stickY: 0.9)
        selector.update(x: 0, y: 1)
        XCTAssertNil(selector.selection, "aiming doesn't choose a wedge")
        selector.update(x: 0, y: 0)
        selector.update(x: 1, y: 0)
        XCTAssertEqual(selector.selection, .pressorOn)
    }

    func testUpdate_SaysWhenANewWedgeLights_ForTheRumble() {
        var selector = RadialMenuSelector()
        XCTAssertTrue(selector.update(x: 0, y: 1))
        XCTAssertFalse(selector.update(x: 0.05, y: 1), "same wedge")
        XCTAssertTrue(selector.update(x: 1, y: 0))
        XCTAssertFalse(selector.update(x: 0, y: 0), "cancelling doesn't rumble")
    }
}

final class RightTriggerMenuTests: XCTestCase {

    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    func testATap_FiresPlasma_OnRelease() {
        var menu = RightTriggerMenu()
        XCTAssertNil(menu.trigger(1, at: at(0)))
        XCTAssertNil(menu.tick(at: at(0.1)))
        XCTAssertEqual(menu.trigger(0, at: at(0.15)), .firePlasma)
        XCTAssertFalse(menu.isOpen)
    }

    func testAHold_OpensTheMenu_AfterAQuarterSecond() {
        var menu = RightTriggerMenu()
        _ = menu.trigger(1, at: at(0))
        XCTAssertNil(menu.tick(at: at(0.2)))
        XCTAssertFalse(menu.isOpen)
        XCTAssertEqual(menu.tick(at: at(0.26)), .opened)
        XCTAssertTrue(menu.isOpen)
        XCTAssertNil(menu.tick(at: at(0.4)), "opens once")
    }

    func testHoldAimRelease_RunsTheWedge() {
        var menu = RightTriggerMenu()
        _ = menu.trigger(1, at: at(0))
        _ = menu.tick(at: at(0.3))
        menu.stickMoved(x: 0, y: 1)
        XCTAssertEqual(menu.selection, .tractorOn)
        XCTAssertEqual(menu.trigger(0, at: at(0.6)), .run(.tractorOn))
        XCTAssertFalse(menu.isOpen)
        XCTAssertNil(menu.selection)
    }

    func testReleasingWithTheStickCentred_Cancels_AndNeverFiresPlasma() {
        var menu = RightTriggerMenu()
        _ = menu.trigger(1, at: at(0))
        _ = menu.tick(at: at(0.3))
        menu.stickMoved(x: 0, y: 1)
        menu.stickMoved(x: 0, y: 0)
        XCTAssertEqual(menu.trigger(0, at: at(0.6)), .cancelled)
    }

    func testTheStickDuringATap_IsAimingNotPicking() {
        var menu = RightTriggerMenu()
        _ = menu.trigger(1, at: at(0))
        menu.stickMoved(x: 0, y: 1)
        XCTAssertNil(menu.selection)
        XCTAssertEqual(menu.trigger(0, at: at(0.1)), .firePlasma)
    }

    func testOpeningWhileAiming_WaitsForTheStickToRecentre() {
        var menu = RightTriggerMenu()
        _ = menu.trigger(1, at: at(0))
        XCTAssertEqual(menu.tick(at: at(0.3), stickX: 0, stickY: 1), .opened)
        menu.stickMoved(x: 0, y: 1)
        XCTAssertNil(menu.selection)
        XCTAssertEqual(menu.trigger(0, at: at(0.5)), .cancelled)
    }

    func testTheTrigger_HasHysteresis() {
        var menu = RightTriggerMenu()
        XCTAssertNil(menu.trigger(0.4, at: at(0)), "not far enough to count as a press")
        XCTAssertNil(menu.trigger(0.6, at: at(0)))
        XCTAssertNil(menu.trigger(0.4, at: at(0.05)), "between the thresholds: still held")
        XCTAssertEqual(menu.trigger(0.2, at: at(0.1)), .firePlasma)
    }

    func testReleaseWithoutAPress_DoesNothing() {
        var menu = RightTriggerMenu()
        XCTAssertNil(menu.trigger(0, at: at(0)))
    }

    func testReset_DropsAnOpenMenu() {
        var menu = RightTriggerMenu()
        _ = menu.trigger(1, at: at(0))
        _ = menu.tick(at: at(0.3))
        menu.reset()
        XCTAssertFalse(menu.isOpen)
        XCTAssertNil(menu.trigger(0, at: at(0.5)))
    }
}

final class RadialMenuCommandTests: XCTestCase {

    func testEachWedge_SendsItsClassicCommand() {
        let expected: [RadialMenuCommand: Command] = [
            .tractorOn: .tractorOn, .pressorOn: .pressorOn, .lockStarbasePlanet: .lockStarbasePlanet,
            .tractorPressorOff: .tractorPressorOff, .dockingPermission: .dockingPermission,
            .practiceRobot: .practiceRobot, .refit: .refit, .coup: .coup,
        ]
        for command in RadialMenuCommand.allCases {
            XCTAssertEqual(command.gameCommand, expected[command], "\(command)")
        }
    }

    func testTractorPressorAndLock_NeedATarget() {
        XCTAssertEqual(RadialMenuCommand.allCases.filter(\.needsTarget), [.tractorOn, .pressorOn, .lockStarbasePlanet])
    }

    func testEveryWedge_HasALabelAndAnIcon() {
        for command in RadialMenuCommand.allCases {
            XCTAssertFalse(command.title.isEmpty)
            XCTAssertFalse(command.systemImage.isEmpty)
        }
    }

    func testShipLabel_NamesThePlayer() {
        XCTAssertEqual(RadialMenuReadout.shipLabel(team: "R", slot: 31, shipName: "Destroyer", playerName: "Hawke"),
                       "Rv Destroyer (Hawke)")
        XCTAssertEqual(RadialMenuReadout.shipLabel(team: "F", slot: 3, shipName: nil, playerName: "Vega"), "F3 (Vega)")
        XCTAssertEqual(RadialMenuReadout.shipLabel(team: "K", slot: 2, shipName: "Cruiser", playerName: "  "), "K2 Cruiser")
    }

    func testTheReadout_SaysWhatLettingGoDoes() {
        XCTAssertEqual(RadialMenuReadout.text(selection: nil, target: nil), "Release to cancel")
        XCTAssertEqual(RadialMenuReadout.text(selection: .tractorOn, target: "R3 (CA)"), "Release: Tractor R3 (CA)")
        XCTAssertEqual(RadialMenuReadout.text(selection: .tractorOn, target: nil), "Release: Tractor (no ship near)")
        XCTAssertEqual(RadialMenuReadout.text(selection: .lockStarbasePlanet, target: "Altair"), "Release: Lock Altair")
        XCTAssertEqual(RadialMenuReadout.text(selection: .coup, target: nil), "Release: Coup")
        for selection in [nil] + RadialMenuCommand.allCases {
            XCTAssertFalse(RadialMenuReadout.text(selection: selection, target: nil).contains("—"))
        }
    }
}

final class BeamTargetingTests: XCTestCase {

    private func ship(_ id: Int, _ x: Double, _ y: Double, enemy: Bool = true) -> BeamCandidate {
        BeamCandidate(playerID: id, x: x, y: y, enemy: enemy)
    }

    func testRange_IsTheClassicTractorRange_InClientUnits() {
        XCTAssertEqual(BeamTargeting.range(of: .starbase), 900, accuracy: 0.01)
        XCTAssertEqual(BeamTargeting.range(of: .cruiser), 600, accuracy: 0.01)
        XCTAssertEqual(BeamTargeting.range(of: .scout), 420, accuracy: 0.01)
    }

    func testWithNoAim_TheNearestEnemyInRange() {
        let ships = [ship(1, 300, 0), ship(2, 100, 0, enemy: false), ship(3, 0, 500)]
        XCTAssertEqual(BeamTargeting.choose(fromX: 0, y: 0, aim: nil, range: 900, among: ships), 1)
    }

    func testWithNoAim_AndNoEnemy_TheNearestShip() {
        let ships = [ship(2, 100, 0, enemy: false), ship(4, 400, 0, enemy: false)]
        XCTAssertEqual(BeamTargeting.choose(fromX: 0, y: 0, aim: nil, range: 900, among: ships), 2)
    }

    func testWithAim_TheShipMostNearlyAlongIt_EvenIfFarther() {
        let ships = [ship(1, 200, 0), ship(3, 0, 700)]
        XCTAssertEqual(BeamTargeting.choose(fromX: 0, y: 0, aim: CGVector(dx: 0, dy: 1), range: 900, among: ships), 3)
    }

    /// The old rule projected the aim 5,000 client units out (half the
    /// galaxy) and took whoever was nearest that point.
    func testAShipOutOfRange_LosesToOneInRange() {
        let ships = [ship(1, 0, 4000), ship(2, 300, 300)]
        XCTAssertEqual(BeamTargeting.choose(fromX: 0, y: 0, aim: CGVector(dx: 0, dy: 1), range: 900, among: ships), 2)
    }

    func testWithNothingInRange_TheNearestStillGoes_SoTheServerCanSaySo() {
        let ships = [ship(1, 5000, 0), ship(2, 2000, 0)]
        XCTAssertEqual(BeamTargeting.choose(fromX: 0, y: 0, aim: nil, range: 900, among: ships), 2)
    }

    func testACloseShip_IsNotPassedOver() {
        let ships = [ship(1, 0, 50), ship(2, 0, 600)]
        XCTAssertEqual(BeamTargeting.choose(fromX: 0, y: 0, aim: CGVector(dx: 0, dy: 1), range: 900, among: ships), 1)
    }

    func testNoShips_NoTarget() {
        XCTAssertNil(BeamTargeting.choose(fromX: 0, y: 0, aim: nil, range: 900, among: []))
    }
}
