//
//  FlightControlsTests.swift
//  ParallaxCoreTests
//
//  SSS-239: on Apple TV only a game controller can fly the ship. With just
//  a Siri Remote a mission must not start, and if the controller goes away
//  mid-mission the Menu button must still reach the pause menu. Mac and
//  iPad fly with the keyboard or touch, so they never wait for a controller.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class FlightControlsTests: XCTestCase {

    // MARK: - Can a mission start?

    func testAppleTV_WithoutAController_CannotFly() {
        XCTAssertFalse(FlightControls.gameControllerOnly.canFly(controllerConnected: false))
    }

    func testAppleTV_WithAController_CanFly() {
        XCTAssertTrue(FlightControls.gameControllerOnly.canFly(controllerConnected: true))
    }

    func testKeyboardAndTouch_FlyWithOrWithoutAController() {
        XCTAssertTrue(FlightControls.builtIn.canFly(controllerConnected: false))
        XCTAssertTrue(FlightControls.builtIn.canFly(controllerConnected: true))
    }

    func testTheMac_NeverWaitsForAController() {
        // The test host is the Mac app; iPad shares this branch.
        XCTAssertEqual(FlightControls.current, .builtIn)
    }

    func testTheNote_SaysWhatToDo() {
        XCTAssertEqual(FlightControls.connectToFly, "Connect a game controller to fly.")
        XCTAssertFalse(FlightControls.connectToFly.contains("\u{2014}"), "no em-dashes in UI copy")
    }

    // MARK: - Who gets the controller's presses?

    func testInAGame_WithAController_PressesGoToTheGame() {
        XCTAssertTrue(FlightControls.gameTakesControllerInput(gameOnScreen: true, isPaused: false, controllerConnected: true))
    }

    func testInAGame_WithoutAController_TheMenusKeepTheRemote() {
        // So the Siri Remote's Menu press reaches the screen and pauses.
        XCTAssertFalse(FlightControls.gameTakesControllerInput(gameOnScreen: true, isPaused: false, controllerConnected: false))
    }

    func testWhilePaused_TheMenusKeepTheRemote() {
        XCTAssertFalse(FlightControls.gameTakesControllerInput(gameOnScreen: true, isPaused: true, controllerConnected: true))
    }

    func testInTheMenus_TheMenusKeepTheRemote() {
        XCTAssertFalse(FlightControls.gameTakesControllerInput(gameOnScreen: false, isPaused: false, controllerConnected: true))
    }

    // MARK: - What does Menu do?

    func testMenuInAGame_OpensThePauseMenu() {
        // Training and online alike. Online used to leave the game at once.
        XCTAssertEqual(MenuPress.action(gameTakesInput: true), .pause)
    }

    func testMenuWhileTheMenusHaveTheRemote_IsLeftToTheScreen() {
        // The screen's own back handling runs (the pause menu's Resume, say),
        // so the controller handler must not pause or quit as well.
        XCTAssertEqual(MenuPress.action(gameTakesInput: false), .leaveToScreen)
    }
}
