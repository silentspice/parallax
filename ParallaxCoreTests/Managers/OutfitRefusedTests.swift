//
//  OutfitRefusedTests.swift
//  ParallaxCoreTests
//
//  When the server refuses a team or ship (SP_PICKOK 0), the player is
//  outside the game. The app must say so, not only write a debug line.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class OutfitRefusedTests: XCTestCase {

    private final class Delegate: MockPacketAnalyzerDelegate {
        var refusals = 0
        override func outfitRefused() { refusals += 1 }
    }

    func testPickRefused_TellsTheDelegate() {
        let delegate = Delegate()
        let analyzer = PacketAnalyzer(delegate: delegate)

        analyzer.analyzeOnePacket(data: PacketBuilder.spPickok(state: 0))

        XCTAssertEqual(delegate.refusals, 1)
        XCTAssertEqual(delegate.stateChanges, [])
    }

    func testPickAccepted_StartsTheGame_WithoutARefusal() {
        let delegate = Delegate()
        let analyzer = PacketAnalyzer(delegate: delegate)

        analyzer.analyzeOnePacket(data: PacketBuilder.spPickok(state: 1))

        XCTAssertEqual(delegate.refusals, 0)
        XCTAssertEqual(delegate.stateChanges, [.gameActive])
    }

    @MainActor
    func testOutfitRefused_ShowsThePlayerWhatHappened() {
        let manager = GameStateManager()
        manager.preferredTeam = .roman
        manager.preferredShip = .cruiser

        manager.outfitRefused()

        // Universe.gotMessage appends on the next main-queue turn. Wait for a
        // block queued after it: exact. An NSPredicate expectation is checked
        // about once a second, so on a busy cold test host its second check
        // came after the 2 s timeout, though the message was there at once
        // (SSS-246).
        let appended = expectation(description: "gotMessage's main-queue block has run")
        DispatchQueue.main.async { appended.fulfill() }
        wait(for: [appended], timeout: 5)
        let message = Universe.universe.messages.last ?? ""
        XCTAssertTrue(message.contains("refused"), message)
        XCTAssertTrue(message.contains("Roman"), message)
        XCTAssertTrue(message.contains("CA"), message)
    }
}
