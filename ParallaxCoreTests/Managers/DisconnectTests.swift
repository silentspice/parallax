//
//  DisconnectTests.swift
//  ParallaxCoreTests
//
//  Game > Disconnect must leave the game, not only close the socket: the
//  macOS Server menu is enabled only in .noServerSelected, so a player left
//  in .gameActive with a closed connection has no way back to a server.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class DisconnectTests: XCTestCase {

    @MainActor
    func testDisconnect_FromAGame_ReturnsToServerSelection() {
        let manager = GameStateManager()
        manager.newGameState(.gameActive)

        manager.disconnect()

        XCTAssertEqual(manager.gameState, .noServerSelected)
    }

    @MainActor
    func testDisconnect_WhileWaitingForTeam_ReturnsToServerSelection() {
        let manager = GameStateManager()
        manager.newGameState(.loginAccepted)

        manager.disconnect()

        XCTAssertEqual(manager.gameState, .noServerSelected)
    }
}
