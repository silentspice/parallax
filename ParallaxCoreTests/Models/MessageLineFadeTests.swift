//
//  MessageLineFadeTests.swift
//  ParallaxCoreTests
//
//  The last-message line on the Apple TV and iPad game screens fades about
//  6 seconds after the message arrives, and a new message brings it back
//  (SSS-366). Fading only hides the line: the Messages history keeps it.
//

import XCTest
@testable import Parallax

@MainActor
final class MessageLineFadeTests: XCTestCase {

    private let arrived = Date(timeIntervalSinceReferenceDate: 1_000)

    func testANewLineShows() {
        XCTAssertTrue(MessageLineFade.shows(receivedAt: arrived, now: arrived))
        XCTAssertTrue(MessageLineFade.shows(receivedAt: arrived, now: arrived.addingTimeInterval(5.9)))
    }

    func testALineFadesAfterAboutSixSeconds() {
        XCTAssertEqual(MessageLineFade.visibleFor, 6)
        XCTAssertFalse(MessageLineFade.shows(receivedAt: arrived, now: arrived.addingTimeInterval(6)))
        XCTAssertFalse(MessageLineFade.shows(receivedAt: arrived, now: arrived.addingTimeInterval(120)))
    }

    func testNoMessage_NothingShows() {
        XCTAssertFalse(MessageLineFade.shows(receivedAt: nil, now: arrived))
    }

    func testTimeLeft_CountsDownToZero() {
        XCTAssertEqual(MessageLineFade.secondsLeft(receivedAt: arrived, now: arrived.addingTimeInterval(2)), 4,
                       accuracy: 0.001)
        XCTAssertEqual(MessageLineFade.secondsLeft(receivedAt: arrived, now: arrived.addingTimeInterval(30)), 0)
    }

    func testANewMessageBringsTheLineBack() {
        let safety = ChatSafety(universe: nil, defaults: makeScratchDefaults())
        safety.receive("GOD->ALL  first", sender: { _ in nil }, mySlot: 1, at: arrived)
        let later = arrived.addingTimeInterval(10)
        XCTAssertFalse(MessageLineFade.shows(receivedAt: safety.lastVisibleMessage?.receivedAt, now: later))

        safety.receive("GOD->ALL  second", sender: { _ in nil }, mySlot: 1, at: later)
        XCTAssertEqual(safety.lastVisibleMessage?.text, "GOD->ALL  second")
        XCTAssertTrue(MessageLineFade.shows(receivedAt: safety.lastVisibleMessage?.receivedAt, now: later))
    }

    func testFadingKeepsTheMessagesHistory() {
        let safety = ChatSafety(universe: nil, defaults: makeScratchDefaults())
        safety.receive("GOD->ALL  one", sender: { _ in nil }, mySlot: 1, at: arrived)
        safety.receive("GOD->ALL  two", sender: { _ in nil }, mySlot: 1, at: arrived)
        XCTAssertFalse(MessageLineFade.shows(receivedAt: safety.lastVisibleMessage?.receivedAt,
                                             now: arrived.addingTimeInterval(60)))
        XCTAssertEqual(safety.visibleMessages.map(\.text), ["GOD->ALL  one", "GOD->ALL  two"])
        XCTAssertEqual(safety.lastVisibleText, "GOD->ALL  two")
    }
}
