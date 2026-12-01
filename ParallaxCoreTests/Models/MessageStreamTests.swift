//
//  MessageStreamTests.swift
//  ParallaxCoreTests
//
//  Message streams (SSS-353): all, team, to you and kills, as COW splits
//  its message windows, with scroll-back well past the old 20 lines. The
//  stream comes from the address every server writes at the start of a
//  message, and from the kill wording, so it works on classic servers and
//  on the built-in one, which sends no message flags.
//

import XCTest
@testable import Parallax

@MainActor
final class MessageStreamTests: XCTestCase {

    private func makeSafety() -> ChatSafety {
        let safety = ChatSafety(universe: nil, defaults: makeScratchDefaults())
        safety.serverName = { "pickled.netrek.org" }
        return safety
    }

    private func receive(_ text: String, into safety: ChatSafety) {
        safety.receive(text, sender: ChatFixture.player, mySlot: 1)
    }

    // MARK: - Which stream

    func testAllMessages_GoToAll() {
        XCTAssertEqual(MessageStream.of(" R3->ALL   hello"), .all)
        XCTAssertEqual(MessageStream.of("F12->ALL: hello"), .all)
        XCTAssertEqual(MessageStream.of("GOD->ALL  The game is over"), .all)
    }

    func testTeamMessages_GoToTeam() {
        XCTAssertEqual(MessageStream.of(" F5->FED   on my way"), .team)
        XCTAssertEqual(MessageStream.of(" K4->KAZ   on my way"), .team)
        XCTAssertEqual(MessageStream.of(" K4->KLI   on my way"), .team)
        XCTAssertEqual(MessageStream.of("O2->ORI: hi"), .team)
        // Planets report to their team.
        XCTAssertEqual(MessageStream.of("Ear->FED  Earth taken over by Rude (R3)"), .team)
    }

    func testMessagesToOnePlayer_GoToYou() {
        XCTAssertEqual(MessageStream.of(" R3->F1    psst"), .toYou)
        XCTAssertEqual(MessageStream.of("R3->F1: psst"), .toYou)
        XCTAssertEqual(MessageStream.of("GOD->F1   You were ghostbusted"), .toYou)
    }

    func testKillsAndBombing_GoToKills() {
        XCTAssertEqual(MessageStream.of("GOD->ALL  Rude (R3) was killed by Nice (F5)"), .kills)
        XCTAssertEqual(MessageStream.of("GOD->ALL  Rude (R3) (2 armies) was kill 3.50 for Nice (F5)"), .kills)
        // The built-in server writes no address on kills.
        XCTAssertEqual(MessageStream.of("R3 Rude was kill 1.00 for F5 Nice"), .kills)
        XCTAssertEqual(MessageStream.of("Ear->FED  We are being attacked by Rude (R3)"), .kills)
    }

    func testAPlayerTalkingAboutKills_StaysChat() {
        XCTAssertEqual(MessageStream.of(" R3->ALL   I was killed by a bot"), .all)
    }

    func testServerNotices_GoToAll() {
        XCTAssertEqual(MessageStream.of("You must be orbiting to bomb\n"), .all)
        XCTAssertEqual(MessageStream.of("Welcome to the server -> have fun\n"), .all)
        XCTAssertEqual(MessageStream.of(""), .all)
    }

    // MARK: - The log keeps the stream

    func testLog_FiltersByStream() {
        let safety = makeSafety()
        receive("R3->ALL  hello", into: safety)
        receive("F5->FED  team talk", into: safety)
        receive("R3->F1   just you", into: safety)
        receive("GOD->ALL  Rude (R3) was killed by Nice (F5)", into: safety)

        XCTAssertEqual(safety.visibleMessages(in: .all).map(\.text), ["R3->ALL  hello"])
        XCTAssertEqual(safety.visibleMessages(in: .team).map(\.text), ["F5->FED  team talk"])
        XCTAssertEqual(safety.visibleMessages(in: .toYou).map(\.text), ["R3->F1   just you"])
        XCTAssertEqual(safety.visibleMessages(in: .kills).map(\.text),
                       ["GOD->ALL  Rude (R3) was killed by Nice (F5)"])
        XCTAssertEqual(safety.visibleMessages(in: .everything).count, 4)
    }

    func testStreams_StillHideMutedPlayers() {
        let safety = makeSafety()
        receive("R3->FED  rude words", into: safety)
        safety.mute(ChatFixture.rude)
        XCTAssertTrue(safety.visibleMessages(in: .team).isEmpty)
    }

    func testScrollBack_KeepsAThousandLines() {
        let safety = makeSafety()
        for number in 0..<1_200 {
            receive("GOD->ALL  line \(number)", into: safety)
        }
        XCTAssertEqual(safety.log.count, 1_000)
        XCTAssertEqual(safety.log.first?.text, "GOD->ALL  line 200")
        XCTAssertEqual(safety.log.last?.text, "GOD->ALL  line 1199")
    }

    func testStreamTitles_ArePlainWords() {
        XCTAssertEqual(MessageStream.allCases.map(\.title), ["Everything", "All", "Team", "To You", "Kills"])
    }

    // MARK: - Your own messages to someone else

    func testSentToAnotherPlayer_ShowsInToYou() {
        let safety = makeSafety()
        safety.noteSent("F1->R3   watch out")
        XCTAssertEqual(safety.visibleMessages(in: .toYou).map(\.text), ["F1->R3   watch out"])
        XCTAssertEqual(safety.log.last?.sender, .me)
    }
}
