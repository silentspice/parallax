//
//  ControllerNoticeTests.swift
//  ParallaxCoreTests
//
//  "Game controller connected" is a short toast, not a game message
//  (SSS-366): about 3 seconds, and only when the controller connects or
//  disconnects during a game. A controller that was already connected when
//  the game started says nothing.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class ControllerNoticeTests: XCTestCase {

    private let gameStart = Date(timeIntervalSinceReferenceDate: 5_000)

    func testWording() {
        XCTAssertEqual(ControllerNotice.Event.connected.text, "Game controller connected")
        XCTAssertEqual(ControllerNotice.Event.disconnected.text, "Game controller disconnected")
    }

    func testConnectingDuringAGame_ShowsForAboutThreeSeconds() {
        let notice = ControllerNotice()
        let connected = gameStart.addingTimeInterval(20)
        notice.record(.connected, at: connected)

        XCTAssertEqual(ControllerNotice.toastDuration, 3)
        XCTAssertEqual(notice.toast(gameStartedAt: gameStart, now: connected), .connected)
        XCTAssertEqual(notice.toast(gameStartedAt: gameStart, now: connected.addingTimeInterval(2.9)), .connected)
        XCTAssertNil(notice.toast(gameStartedAt: gameStart, now: connected.addingTimeInterval(3)))
    }

    func testAlreadyConnectedAtGameStart_ShowsNothing() {
        let notice = ControllerNotice()
        // Connected on the menus, a second before the mission started.
        notice.record(.connected, at: gameStart.addingTimeInterval(-1))
        XCTAssertNil(notice.toast(gameStartedAt: gameStart, now: gameStart))
        XCTAssertNil(notice.toast(gameStartedAt: gameStart, now: gameStart.addingTimeInterval(1)))
    }

    func testNoGame_ShowsNothing() {
        let notice = ControllerNotice()
        notice.record(.connected, at: gameStart)
        XCTAssertNil(notice.toast(gameStartedAt: nil, now: gameStart))
    }

    func testTheNewestEventWins() {
        let notice = ControllerNotice()
        notice.record(.connected, at: gameStart.addingTimeInterval(10))
        notice.record(.disconnected, at: gameStart.addingTimeInterval(11))
        XCTAssertEqual(notice.toast(gameStartedAt: gameStart, now: gameStart.addingTimeInterval(11.5)), .disconnected)
    }

    func testTimeLeft() {
        let notice = ControllerNotice()
        notice.record(.connected, at: gameStart.addingTimeInterval(10))
        XCTAssertEqual(notice.secondsLeft(now: gameStart.addingTimeInterval(11)), 2, accuracy: 0.001)
        XCTAssertEqual(notice.secondsLeft(now: gameStart.addingTimeInterval(20)), 0)
    }

    /// The notice no longer goes into the message list, so it can't sit on
    /// the message line for the whole mission.
    func testTheManagerNoLongerPostsAGameMessage() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Shared/Controllers/GameControllerManager.swift"),
                                encoding: .utf8)
        XCTAssertFalse(source.contains("gotMessage(\"Game controller"))
        XCTAssertTrue(source.contains("ControllerNotice.shared.post(.connected)"))
        XCTAssertTrue(source.contains("ControllerNotice.shared.post(.disconnected)"))
    }
}
