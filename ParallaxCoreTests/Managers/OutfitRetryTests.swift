//
//  OutfitRetryTests.swift
//  ParallaxCoreTests
//
//  After a death online, the classic server ignores input until our ship has
//  exploded and our last torpedoes have expired, so the first outfit request
//  is lost. The client keeps asking until the server answers (SSS-260).
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class OutfitRetryTests: XCTestCase {

    private var manager: GameStateManager!
    private var sender: MockNetworkSender!

    override func setUp() async throws {
        try await super.setUp()
        GameStateManager.outfitRetryInterval = .milliseconds(50)
        sender = MockNetworkSender()
        manager = GameStateManager()
        manager.packetSender = sender
    }

    override func tearDown() async throws {
        manager.newGameState(.noServerSelected)
        GameStateManager.outfitRetryInterval = .seconds(2)
        manager = nil
        sender = nil
        try await super.tearDown()
    }

    private var outfitRequests: Int {
        sender.sentData.filter { $0.first == 9 }.count  // CP_OUTFIT
    }

    /// Returns as soon as the condition holds. A cold test host can hold
    /// the main actor for seconds while the app starts, so the limit is
    /// generous; a passing test never waits it out.
    private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() && Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    func testWaitingToEnter_KeepsAskingForAShip() async {
        manager.newGameState(.loginAccepted)

        await waitUntil { self.outfitRequests >= 3 }

        XCTAssertGreaterThanOrEqual(outfitRequests, 3,
            "A request lost while the server ignores input must be sent again")
    }

    func testAccepted_StopsAsking() async {
        manager.newGameState(.loginAccepted)
        await waitUntil { self.outfitRequests >= 1 }

        manager.newGameState(.gameActive)
        let count = outfitRequests
        try? await Task.sleep(for: .milliseconds(200))

        XCTAssertEqual(outfitRequests, count)
        XCTAssertNil(manager.outfitRetryTask)
    }

    func testRefused_StopsAsking_UntilThePlayerPicksAgain() async {
        manager.newGameState(.loginAccepted)
        await waitUntil { self.outfitRequests >= 1 }

        manager.outfitRefused()
        let count = outfitRequests
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(outfitRequests, count, "Asking again would only be refused again")

        manager.serverReadyForOutfit()
        XCTAssertEqual(outfitRequests, count, "After a refusal, the player chooses")

        manager.selectShip(.destroyer)
        XCTAssertEqual(outfitRequests, count + 1)
        XCTAssertNotNil(manager.outfitRetryTask)
    }

    func testServerReady_AsksAtOnce() async {
        GameStateManager.outfitRetryInterval = .seconds(60)
        manager.newGameState(.loginAccepted)
        await waitUntil { self.outfitRequests >= 1 }
        let count = outfitRequests

        manager.serverReadyForOutfit()

        XCTAssertEqual(outfitRequests, count + 1)
    }

    func testServerReady_InTraining_DoesNothing() {
        manager.inTrainingMission = true
        manager.newGameState(.loginAccepted)

        manager.serverReadyForOutfit()

        XCTAssertEqual(outfitRequests, 0)
    }

    func testOurSlotReachingOutfit_AsksTheServer() async {
        GameStateManager.outfitRetryInterval = .seconds(60)
        manager.newGameState(.loginAccepted)
        await waitUntil { self.outfitRequests >= 1 }
        let count = outfitRequests

        // The model reports the slot change through its universe's events.
        let universe = Universe()
        let events = UniverseEvents()
        events.gameStateManager = manager
        universe.eventDelegate = events
        let me = universe.players[3]
        me.updateMe(myPlayerId: 3, hostile: 0, war: 0, armies: 0, tractor: 0, flags: 0,
                    damage: 0, shieldStrength: 100, fuel: 10000, engineTemp: 0,
                    weaponsTemp: 0, whyDead: 0, whoDead: 0)
        me.update(sp_pstatus: 1)  // POUTFIT

        await waitUntil { self.outfitRequests > count }
        XCTAssertEqual(outfitRequests, count + 1)
        withExtendedLifetime(events) {}
    }
}
