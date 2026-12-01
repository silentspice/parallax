//
//  RoomToPlayTests.swift
//  ParallaxCoreTests
//
//  The game is offered only in regular width (SSS-219). In compact width
//  you can browse the servers, help and credits, but no path starts a game:
//  not the Play menu, and not the connection manager behind it.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class RoomToPlayTests: XCTestCase {

    // MARK: - The connection manager refuses every way in

    /// The manager holds this weakly, so the test keeps it alive.
    private var stateManager: GameStateManager!

    override func setUp() async throws {
        stateManager = GameStateManager()
    }

    private func managerWithoutRoom() -> ServerConnectionManager {
        let manager = ServerConnectionManager()
        manager.gameStateManager = stateManager
        manager.hasRoomToPlay = false
        return manager
    }

    func testWithoutRoom_ConnectingToAServer_IsRefused() {
        let manager = managerWithoutRoom()

        XCTAssertFalse(manager.connectToServer(hostname: "localhost"))
        XCTAssertNil(manager.reader)
        XCTAssertEqual(manager.gameStateManager?.gameState, .noServerSelected)
    }

    func testWithoutRoom_PickingFromTheServerList_IsRefused() {
        let manager = managerWithoutRoom()

        XCTAssertFalse(manager.connectToServerFromMetaserver(hostname: "pickled.netrek.org"))
        XCTAssertNil(manager.reader)
    }

    func testWithoutRoom_AMission_IsRefused() {
        let manager = managerWithoutRoom()
        let provider = FakeSinglePlayerProvider()

        XCTAssertFalse(manager.connectToGame(.mission(id: "room-to-play"), provider: provider))
        XCTAssertFalse(manager.isLocalConnection)
        XCTAssertEqual(provider.requests, [], "no game is built")
    }

    func testWithRoom_AMission_Starts() {
        let manager = ServerConnectionManager()
        manager.gameStateManager = stateManager

        XCTAssertTrue(manager.hasRoomToPlay, "Mac and Apple TV never change it")
        XCTAssertTrue(manager.connectToGame(.mission(id: "room-to-play"),
                                             provider: FakeSinglePlayerProvider(missions: [MissionFixtures.basicMission(id: "room-to-play")])))
        manager.resetConnection()
    }

    // MARK: - The Play menu

    func testWithoutRoom_TheMenuOffersOnlyBrowsing() {
        XCTAssertTrue(PlayMenuItem.tutorial.isAvailable(hasRoomToPlay: false), "opens the Controls screen")
        XCTAssertTrue(PlayMenuItem.playOnline.isAvailable(hasRoomToPlay: false), "lists the servers")
        XCTAssertFalse(PlayMenuItem.missions.isAvailable(hasRoomToPlay: false))
        XCTAssertFalse(PlayMenuItem.skirmish.isAvailable(hasRoomToPlay: false))
    }

    func testWithRoom_TheMenuIsUnchanged() {
        for item in PlayMenuItem.allCases {
            XCTAssertEqual(item.isAvailable(hasRoomToPlay: true), item.isAvailable, "\(item)")
        }
    }

    // MARK: - Which screens are a game

    func testInGameScreens_AreTheStepsOfJoiningAndPlaying() {
        let inGame = GameScreen.allCases.filter(\.isInGame)
        XCTAssertEqual(Set(inGame), [.serverSelected, .serverConnected, .serverSlotFound, .loginAccepted, .gameActive])
    }
}
