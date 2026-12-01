//
//  ChatControlsTests.swift
//  ParallaxCoreTests
//
//  Chat send controls are hidden in single-player games and unchanged online.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class ChatControlsTests: XCTestCase {

    func testOnlinePlay_ShowsSendControls() {
        let manager = GameStateManager()
        XCTAssertFalse(manager.inTrainingMission)
        XCTAssertTrue(manager.showsChatSendControls)
    }

    func testTrainingMission_HidesSendControls() {
        let manager = GameStateManager()
        manager.inTrainingMission = true
        XCTAssertFalse(manager.showsChatSendControls)
    }

    func testLeavingTraining_ShowsSendControlsAgain() {
        let manager = GameStateManager()
        manager.inTrainingMission = true
        manager.inTrainingMission = false
        XCTAssertTrue(manager.showsChatSendControls)
    }
}
