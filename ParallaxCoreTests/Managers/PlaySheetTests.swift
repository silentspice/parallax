//
//  PlaySheetTests.swift
//  ParallaxCoreTests
//
//  macOS has no screen stack, so the Play menu is a sheet over the empty
//  game window (SSS-192). A window shows one sheet at a time, so the Play
//  sheet gives way to any other sheet and to any game.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class PlaySheetTests: XCTestCase {

    private func shows(_ state: GameState, _ screen: GameScreen, otherSheet: Bool = false) -> Bool {
        WindowManager.showsPlayMenu(gameState: state, gameScreen: screen, otherSheetShowing: otherSheet)
    }

    func testAtLaunch_ThePlaySheetIsUp() {
        XCTAssertTrue(shows(.noServerSelected, .noServerSelected))
    }

    func testControlsPlayOnlineAndMissionList_StayInsideThePlaySheet() {
        XCTAssertTrue(shows(.noServerSelected, .controls))
        XCTAssertTrue(shows(.noServerSelected, .playOnline))
        XCTAssertTrue(shows(.noServerSelected, .missionSelect))
    }

    func testCredits_StayInsideThePlaySheet() {
        // The Mac's only way to the licence notices (OpenSourceNotices).
        XCTAssertTrue(shows(.noServerSelected, .credits))
    }

    func testShipsPage_StaysInsideThePlaySheet() {
        // The Mac reaches the Ships page from the Play menu (SSS-271).
        XCTAssertTrue(shows(.noServerSelected, .ships))
    }

    func testInAnyGameOrConnection_ThePlaySheetIsDown() {
        for state in [GameState.serverSelected, .serverConnected, .serverSlotFound, .loginAccepted, .gameActive] {
            XCTAssertFalse(shows(state, .noServerSelected), "\(state)")
        }
    }

    func testMissionResults_TakeTheirOwnSheet() {
        XCTAssertFalse(shows(.noServerSelected, .missionResults))
    }

    func testAnotherSheet_PushesThePlaySheetAside() {
        XCTAssertFalse(shows(.noServerSelected, .noServerSelected, otherSheet: true))
    }
}
