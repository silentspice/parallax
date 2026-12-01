//
//  DisconnectMessageTests.swift
//  ParallaxCoreTests
//
//  Every way out of a game passes through .noServerSelected: leaving a
//  mission, Retry, the app going to the background. Each one used to post
//  "GameState noServerSelected we may have been ghostbusted! Resetting. Try
//  again", and the old server's messages outlived the reset too. Once the
//  training server went quiet (SSS-241), that leftover line was the only
//  message in the next mission, so the TV showed it as the server's last
//  word.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class DisconnectMessageTests: XCTestCase {

    override func tearDown() {
        Universe.universe.reset()
        super.tearDown()
    }

    /// gotMessage appends on the main queue; let it land.
    private func drainMainQueue() {
        let landed = expectation(description: "main queue drained")
        DispatchQueue.main.async { landed.fulfill() }
        wait(for: [landed], timeout: 2)
    }

    func testReset_ClearsMessagesFromTheLastServer() {
        Universe.universe.gotMessage("a message from the last game")
        drainMainQueue()
        XCTAssertFalse(Universe.universe.messages.isEmpty)

        Universe.universe.reset()

        XCTAssertTrue(Universe.universe.messages.isEmpty)
        XCTAssertTrue(Universe.universe.recentMessages.isEmpty)
        XCTAssertEqual(Universe.universe.lastMessage, "")
    }

    @MainActor
    func testLeavingAGame_PostsNoGhostbustedMessage() {
        let gameStateManager = GameStateManager()

        gameStateManager.newGameState(.noServerSelected)
        drainMainQueue()

        XCTAssertFalse(Universe.universe.messages.contains { $0.contains("ghostbusted") },
                       "a normal leave isn't an error, so it shouldn't say one")
        XCTAssertEqual(Universe.universe.lastMessage, "")
    }
}
