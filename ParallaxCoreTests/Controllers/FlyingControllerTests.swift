//
//  FlyingControllerTests.swift
//  ParallaxCoreTests
//
//  On Apple TV the Siri Remote is itself a GCController (a micro gamepad),
//  but it has no sticks or triggers and can't fly the ship. Only a
//  controller with an extended gamepad profile counts as connected, so the
//  "connect a game controller" reminders appear for Siri Remote players.
//

import GameController
import XCTest
import NetrekProtocol
@testable import Parallax

final class FlyingControllerTests: XCTestCase {

    func testAnExtendedGamepad_CanFly() {
        XCTAssertTrue(GameControllerManager.canFly(GCController.withExtendedGamepad()))
    }

    func testTheSiriRemote_CannotFly() {
        XCTAssertFalse(GameControllerManager.canFly(GCController.withMicroGamepad()))
    }

    func testTheFirstFlyingController_IsChosen_SkippingTheRemote() {
        let remote = GCController.withMicroGamepad()
        let gamepad = GCController.withExtendedGamepad()

        XCTAssertTrue(GameControllerManager.firstFlyingController(in: [remote, gamepad]) === gamepad)
        XCTAssertNil(GameControllerManager.firstFlyingController(in: [remote]))
    }
}
