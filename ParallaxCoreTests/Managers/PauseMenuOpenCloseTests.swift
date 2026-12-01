//
//  PauseMenuOpenCloseTests.swift
//  ParallaxCoreTests
//
//  SSS-245: the pause menu on the Mac and iPad as well as Apple TV.
//  Escape, Command-P, the iPad's Pause button and a controller's Menu all
//  open it over a game, never over the menus; a second Escape closes it.
//  While it is open no key, click, tap or stick flies the ship.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class PauseMenuOpenCloseTests: XCTestCase {

    private var manager: GameStateManager!

    override func setUp() async throws {
        try await super.setUp()
        manager = GameStateManager()
        manager.packetSender = MockNetworkSender()
    }

    override func tearDown() async throws {
        manager.newGameState(.noServerSelected)
        manager.inTrainingMission = false
        manager = nil
        try await super.tearDown()
    }

    // MARK: - When it can open

    func testOpensOverAGame_OrADeathWaitingForTheNextShip() {
        XCTAssertTrue(GameStateManager.canOpenPauseMenu(gameState: .gameActive))
        XCTAssertTrue(GameStateManager.canOpenPauseMenu(gameState: .loginAccepted))
    }

    func testNeverOpensOverTheMenus_OrAConnectionStarting() {
        for state: GameState in [.noServerSelected, .serverSelected, .serverConnected, .serverSlotFound] {
            XCTAssertFalse(GameStateManager.canOpenPauseMenu(gameState: state), "\(state)")
        }
    }

    func testOnThePlayMenu_EscapeDoesNothing() {
        manager.togglePauseMenu()

        XCTAssertFalse(manager.isPaused)
    }

    // MARK: - Open and close

    func testInAMission_OpenPauses() {
        manager.inTrainingMission = true
        manager.newGameState(.gameActive)

        manager.openPauseMenu()

        XCTAssertTrue(manager.isPaused)
    }

    func testOnline_OpenShowsTheMenu() {
        manager.newGameState(.gameActive)

        manager.openPauseMenu()

        XCTAssertTrue(manager.isPaused)
    }

    func testEscapeTwice_OpensThenCloses() {
        manager.newGameState(.gameActive)

        manager.togglePauseMenu()
        XCTAssertTrue(manager.isPaused)

        manager.togglePauseMenu()
        XCTAssertFalse(manager.isPaused)
    }

    func testOpeningAgain_LeavesItOpen() {
        manager.newGameState(.gameActive)
        manager.openPauseMenu()

        manager.openPauseMenu()

        XCTAssertTrue(manager.isPaused)
    }

    func testResume_Closes() {
        manager.newGameState(.gameActive)
        manager.openPauseMenu()

        manager.closePauseMenu()

        XCTAssertFalse(manager.isPaused)
    }

    // MARK: - The menu takes the input

    func testWhilePaused_KeysAndClicksDoNotFlyTheShip() {
        let sender = MockNetworkSender()
        let provider = MockGameStateProvider(gameState: .gameActive)
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.networkSender = sender
        keymap.gameStateProvider = provider
        provider.isPaused = true

        keymap.execute(.sKey, location: nil)
        keymap.execute(.toggleShields, location: nil)
        keymap.execute(.leftMouse, location: CGPoint(x: 50000, y: 50000))
        keymap.execute(.setCourse, location: CGPoint(x: 50000, y: 50000))

        XCTAssertFalse(sender.didSendData)
    }

    func testWhilePaused_ShiftQDoesNotSelfDestruct() {
        let sender = MockNetworkSender()
        let provider = MockGameStateProvider(gameState: .gameActive)
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.networkSender = sender
        keymap.gameStateProvider = provider
        var left = 0
        keymap.onQuit = { left += 1 }
        provider.isPaused = true

        keymap.execute(.QKey, location: nil)

        XCTAssertFalse(sender.didSendData)
        XCTAssertEqual(left, 0)
    }

    func testAfterResume_KeysFlyAgain() {
        let sender = MockNetworkSender()
        let provider = MockGameStateProvider(gameState: .gameActive)
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.networkSender = sender
        keymap.gameStateProvider = provider
        provider.isPaused = true
        keymap.execute(.toggleShields, location: nil)

        provider.isPaused = false
        keymap.execute(.toggleShields, location: nil)

        XCTAssertEqual(sender.sendCallCount, 1)
    }

    func testTheGameStateManager_TellsTheKeymapItIsPaused() {
        manager.newGameState(.gameActive)
        manager.openPauseMenu()

        let provider: any GameStateProviding = manager
        XCTAssertTrue(provider.isPaused)
    }
}
