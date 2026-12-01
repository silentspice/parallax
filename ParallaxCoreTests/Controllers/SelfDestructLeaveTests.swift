//
//  SelfDestructLeaveTests.swift
//  ParallaxCoreTests
//
//  Shift-Q self destructs, then leaves once the ship is gone (SSS-386).
//  A classic server never lets a player pick a new ship after a self
//  destruct (death.c: KQUIT sets mustexit), so staying only strands the
//  player on a dead outfit screen until the server drops them.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class SelfDestructLeaveTests: XCTestCase {

    private let start = Date(timeIntervalSinceReferenceDate: 0)
    private var leave = SelfDestructLeave()

    private func tick(_ status: SlotStatus, counting: Bool = false, after seconds: TimeInterval = 0.1) -> Bool {
        leave.tick(status: status, selfDestructing: counting, at: start.addingTimeInterval(seconds))
    }

    func testNotPressed_NeverLeaves() {
        XCTAssertFalse(tick(.alive))
        XCTAssertFalse(tick(.explode))
        XCTAssertFalse(tick(.outfit))
    }

    func testPressed_LeavesOnceTheServerIsDoneWithTheShip() {
        leave.pressed(at: start)
        XCTAssertFalse(tick(.alive, counting: true))
        XCTAssertFalse(tick(.explode), "the explosion plays out first")
        XCTAssertFalse(tick(.dead))
        XCTAssertTrue(tick(.outfit), "the server has counted the death: leave")
        XCTAssertFalse(leave.isArmed)
        XCTAssertFalse(tick(.outfit), "only once")
    }

    func testGreenAndUnhurt_TheShipBlowsUpAtOnce_StillLeaves() {
        // daemon.c: a ship at green alert with no damage and full shields
        // explodes on the next update, before any countdown reaches us.
        leave.pressed(at: start)
        XCTAssertFalse(tick(.explode))
        XCTAssertTrue(tick(.outfit))
    }

    func testTheServerCancelsTheCountdown_Stays() {
        // Vanilla cancels a self destruct on the next packet the player sends.
        leave.pressed(at: start)
        XCTAssertFalse(tick(.alive, counting: true))
        XCTAssertFalse(tick(.alive, counting: false, after: 3))
        XCTAssertFalse(leave.isArmed)
        XCTAssertFalse(tick(.explode, after: 20), "a later death is an ordinary one")
        XCTAssertFalse(tick(.outfit, after: 21))
    }

    func testNoCountdownEverSeen_GivesUpAfterTheGrace() {
        leave.pressed(at: start)
        XCTAssertFalse(tick(.alive, after: 1))
        XCTAssertTrue(leave.isArmed, "the countdown may not have reached us yet")
        XCTAssertFalse(tick(.alive, after: SelfDestructLeave.grace + 0.1))
        XCTAssertFalse(leave.isArmed)
    }

    func testPressedAgainDuringTheCountdown_StaysArmed() {
        leave.pressed(at: start)
        XCTAssertFalse(tick(.alive, counting: true))
        leave.pressed(at: start.addingTimeInterval(4))
        XCTAssertFalse(tick(.alive, counting: true, after: 5))
        XCTAssertTrue(leave.isArmed)
        XCTAssertFalse(tick(.explode, after: 14))
        XCTAssertTrue(tick(.outfit, after: 15))
    }

    func testBuiltInServer_ShipBackAliveWithoutAnOutfitScreen_StillLeaves() {
        // A mission may put the player straight back in a ship; the 20 Hz
        // tick can miss the outfit status in between.
        leave.pressed(at: start)
        XCTAssertFalse(tick(.alive, counting: true))
        XCTAssertFalse(tick(.explode, after: 10))
        XCTAssertTrue(tick(.alive, after: 12))
    }
}
