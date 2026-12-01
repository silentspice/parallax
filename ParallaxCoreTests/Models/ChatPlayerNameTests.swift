//
//  ChatPlayerNameTests.swift
//  ParallaxCoreTests
//
//  The name, login and host from SP_PL_LOGIN reach the chat (SSS-267,
//  SSS-285), in the order servers send them: your slot, then every
//  slot's SP_PL_LOGIN and SP_PSTATUS, then chat.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class ChatPlayerNameTests: XCTestCase {

    private func drainMainQueue() {
        let expectation = XCTestExpectation(description: "main queue")
        DispatchQueue.main.async { expectation.fulfill() }
        wait(for: [expectation], timeout: 1.0)
    }

    func testLoginBurstThenChat_KeepsEachSendersNameLoginAndHost() throws {
        let suite = "ChatPlayerNameTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let universe = Universe()
        let safety = ChatSafety(universe: universe, defaults: defaults)
        safety.serverName = { "pickled.netrek.org" }
        let analyzer = PacketAnalyzer(delegate: MockPacketAnalyzerDelegate(), universe: universe)

        // The server tells you your slot (SP_YOU) before the player list.
        var burst = PacketBuilder.spYou(playerId: 5)
        burst += PacketBuilder.spPlLogin(playerId: 0, name: "Eradicator", monitor: "10.0.0.1", login: "Pre_T_Robot!")
        burst += PacketBuilder.spPstatus(playerId: 0, status: 2)
        burst += PacketBuilder.spPlLogin(playerId: 3, rank: 5, name: "chicksDigRank", monitor: "10.0.0.3", login: "jimv")
        burst += PacketBuilder.spPstatus(playerId: 3, status: 2)
        burst += PacketBuilder.spPlLogin(playerId: 8, name: "guest", monitor: "10.0.0.8", login: "")
        burst += PacketBuilder.spPstatus(playerId: 8, status: 1)
        burst += PacketBuilder.spMessage(from: 0, message: "R0->ALL  robots rule")
        burst += PacketBuilder.spMessage(from: 3, message: "R3->ALL  gg")
        burst += PacketBuilder.spMessage(from: 8, message: "F8->ALL  hi")
        analyzer.analyze(incomingData: burst)
        drainMainQueue()
        drainMainQueue()

        XCTAssertEqual(safety.log.compactMap(\.player), [
            ChatPlayer(slot: 0, name: "Eradicator", login: "Pre_T_Robot!", host: "10.0.0.1", label: "I0"),
            ChatPlayer(slot: 3, name: "chicksDigRank", login: "jimv", host: "10.0.0.3", label: "I3"),
            ChatPlayer(slot: 8, name: "guest", login: "", host: "10.0.0.8", label: "I8"),
        ])
        XCTAssertFalse(safety.log[0].player?.isGuest ?? true)
        XCTAssertTrue(safety.log[2].player?.isGuest ?? false)
    }
}
