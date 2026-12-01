//
//  TacticalBottomLinesTests.swift
//  ParallaxCoreTests
//
//  CLOAKED and REPAIRING share one stack with the server's last message at
//  the bottom of the Apple TV screen, above it, so they never draw over it
//  (SSS-306).
//

import XCTest
@testable import Parallax

final class TacticalBottomLinesTests: XCTestCase {

    private func lines(cloaked: Bool = false, repairing: Bool = false, message: String = "") -> [TacticalBottomLine] {
        ShipStatusReadout.bottomLines(cloaked: cloaked, repairing: repairing, message: message)
    }

    func testRepairing_SitsAboveTheMessageItCameWith() {
        XCTAssertEqual(lines(repairing: true, message: "Damage control parties to all decks!"),
                       [.repairing, .message("Damage control parties to all decks!")])
    }

    func testCloakedAndRepairing_BothAboveTheMessage_EachOnItsOwnLine() {
        XCTAssertEqual(lines(cloaked: true, repairing: true, message: "Planet 2 armies. Ship 6 armies."),
                       [.cloaked, .repairing, .message("Planet 2 armies. Ship 6 armies.")])
    }

    func testNoMessage_LeavesOnlyTheWords() {
        XCTAssertEqual(lines(cloaked: true), [.cloaked])
        XCTAssertEqual(lines(), [])
    }

    func testMessageAlone_IsTheOnlyLine() {
        XCTAssertEqual(lines(message: "Hello"), [.message("Hello")])
    }
}
