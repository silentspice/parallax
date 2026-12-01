//
//  PauseMenuStateTests.swift
//  ParallaxCoreTests
//
//  On Apple TV, Menu opens the pause menu online as well as in training.
//  A public server can't pause, so a death online ends the game the menu
//  was open over; the next ship must start with the menu closed.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class PauseMenuStateTests: XCTestCase {

    private var manager: GameStateManager!

    override func setUp() async throws {
        try await super.setUp()
        manager = GameStateManager()
        manager.packetSender = MockNetworkSender()
    }

    override func tearDown() async throws {
        manager.newGameState(.noServerSelected)
        manager = nil
        try await super.tearDown()
    }

    func testOnline_BackToTheShipChoice_ClosesThePauseMenu() {
        manager.isPaused = true

        manager.newGameState(.loginAccepted)

        XCTAssertFalse(manager.isPaused)
    }

    func testTraining_KeepsItsPauseMenu_TheMissionPausesItsOwnServer() {
        manager.inTrainingMission = true
        manager.isPaused = true

        manager.newGameState(.loginAccepted)

        XCTAssertTrue(manager.isPaused)
    }

    func testLeavingTheServer_ClosesThePauseMenu() {
        manager.isPaused = true

        manager.newGameState(.noServerSelected)

        XCTAssertFalse(manager.isPaused)
    }
}
