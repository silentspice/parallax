//
//  ChatSafetyTests.swift
//  ParallaxCoreTests
//
//  Chat safety on public servers (SSS-285): who sent a message, muting a
//  player by name and server, the "Show Chat from Other Players" switch,
//  and the report email. Server and game messages always show.
//

import XCTest
@testable import Parallax

@MainActor
final class ChatSafetyTests: XCTestCase {

    private let suite = "ChatSafetyTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private func makeSafety(server: String = "pickled.netrek.org") -> ChatSafety {
        let safety = ChatSafety(universe: nil, defaults: defaults)
        safety.serverName = { server }
        return safety
    }

    /// Slot 3 is "Rude", slot 5 is "Nice", and I am slot 1 (ChatFixture).
    private func receive(_ text: String, into safety: ChatSafety) {
        safety.receive(text, sender: ChatFixture.player, mySlot: 1)
    }

    private func visibleTexts(_ safety: ChatSafety) -> [String] {
        safety.visibleMessages.map(\.text)
    }

    // MARK: - Who sent it

    func testPlayerHeaders_GiveTheSendersSlot() {
        XCTAssertEqual(ChatSender.slot(in: "F0->ALL   hello"), 0)
        XCTAssertEqual(ChatSender.slot(in: " R3->FED  attack"), 3)
        XCTAssertEqual(ChatSender.slot(in: "Kc->K4    hi"), 12)
        XCTAssertEqual(ChatSender.slot(in: "Ov->ALL   hi"), 31)
        XCTAssertEqual(ChatSender.slot(in: "I2->ALL   hi"), 2)
        // Swift servers (netrek-server, the embedded one) write decimal slots.
        XCTAssertEqual(ChatSender.slot(in: "F12->ALL: hi"), 12)
    }

    func testServerAndGameMessages_HaveNoSender() {
        XCTAssertNil(ChatSender.slot(in: "GOD->ALL  Rude (R3) was killed by Nice (F5)"))
        XCTAssertNil(ChatSender.slot(in: "Earth->FED  Earth taken over by Rude (R3)"))
        XCTAssertNil(ChatSender.slot(in: "Kli->ALL  Kazari have been conquered"))
        XCTAssertNil(ChatSender.slot(in: "You must be orbiting to bomb\n"))
        XCTAssertNil(ChatSender.slot(in: "Welcome to the server -> have fun\n"))
        // The client's own player info line: team and slot, but no arrow.
        XCTAssertNil(ChatSender.slot(in: "R3 Rude CA 2.00 kills"))
        XCTAssertNil(ChatSender.slot(in: "Fw->ALL   not a slot"))
        XCTAssertNil(ChatSender.slot(in: "F40->ALL  not a slot"))
        XCTAssertNil(ChatSender.slot(in: ""))
    }

    func testReceive_RemembersTheSendersName() {
        let safety = makeSafety()
        receive("R3->ALL  hello", into: safety)
        receive("GOD->ALL  game over", into: safety)
        receive("F1->ALL  my own words", into: safety)

        XCTAssertEqual(safety.log.map(\.sender), [.player(ChatFixture.rude), .server, .me])
        XCTAssertEqual(safety.log.first?.server, "pickled.netrek.org")
    }

    // MARK: - Muting

    func testMutedPlayer_IsHidden_OthersStillShow() {
        let safety = makeSafety()
        receive("R3->ALL  rude words", into: safety)
        receive("F5->ALL  nice words", into: safety)

        safety.mute(ChatFixture.rude)

        XCTAssertEqual(visibleTexts(safety), ["F5->ALL  nice words"])
        XCTAssertTrue(safety.isMuted(ChatFixture.rude))
        XCTAssertFalse(safety.isMuted(ChatFixture.nice))
    }

    func testMute_HidesLaterMessagesToo() {
        let safety = makeSafety()
        safety.mute(ChatFixture.rude)
        receive("R3->FED  more rude words", into: safety)
        XCTAssertTrue(visibleTexts(safety).isEmpty)
        XCTAssertEqual(safety.lastVisibleText, "")
    }

    func testUnmute_ShowsThePlayerAgain() {
        let safety = makeSafety()
        receive("R3->ALL  hello", into: safety)
        safety.mute(ChatFixture.rude)
        safety.unmute(ChatFixture.rude)
        XCTAssertEqual(visibleTexts(safety), ["R3->ALL  hello"])
    }

    func testMute_IsRememberedByNameAndServer() {
        makeSafety(server: "pickled.netrek.org").mute(ChatFixture.rude)

        // A new launch, same server: still muted.
        let later = makeSafety(server: "pickled.netrek.org")
        XCTAssertTrue(later.isMuted(ChatFixture.rude))
        receive("R3->ALL  back again", into: later)
        XCTAssertTrue(visibleTexts(later).isEmpty)

        // Another server: a different person may use that name.
        let elsewhere = makeSafety(server: "continuum.us.netrek.org")
        XCTAssertFalse(elsewhere.isMuted(ChatFixture.rude))
        receive("R3->ALL  hello", into: elsewhere)
        XCTAssertEqual(visibleTexts(elsewhere), ["R3->ALL  hello"])
    }

    func testMute_IgnoresAnEmptyName() {
        let safety = makeSafety()
        safety.mute(ChatFixture.nameless)
        XCTAssertTrue(safety.muted.isEmpty)
    }

    // MARK: - The switch

    func testSwitch_IsOnByDefault() {
        XCTAssertTrue(makeSafety().showsPlayerChat)
    }

    func testSwitchOff_HidesAllPlayerChat_KeepsServerMessages() {
        let safety = makeSafety()
        receive("R3->ALL  rude words", into: safety)
        receive("F5->FED  nice words", into: safety)
        receive("GOD->ALL  Rude (R3) was killed by Nice (F5)", into: safety)
        receive("Earth->FED  Earth taken over by Rude (R3)", into: safety)
        receive("Server is restarting in 5 minutes\n", into: safety)

        safety.showsPlayerChat = false

        XCTAssertEqual(visibleTexts(safety), [
            "GOD->ALL  Rude (R3) was killed by Nice (F5)",
            "Earth->FED  Earth taken over by Rude (R3)",
            "Server is restarting in 5 minutes\n",
        ])
    }

    func testSwitchOff_KeepsYourOwnMessages() {
        let safety = makeSafety()
        safety.showsPlayerChat = false
        receive("F1->ALL  my own words", into: safety)
        XCTAssertEqual(visibleTexts(safety), ["F1->ALL  my own words"])
    }

    func testSwitch_IsRemembered() {
        makeSafety().showsPlayerChat = false
        XCTAssertFalse(makeSafety().showsPlayerChat)
    }

    func testSinglePlayer_IsNeverFiltered() {
        let safety = makeSafety(server: ChatSafety.localServer)
        safety.showsPlayerChat = false
        receive("R3->ALL  a bot", into: safety)
        XCTAssertEqual(visibleTexts(safety), ["R3->ALL  a bot"])
    }

    // MARK: - The log

    func testLastVisibleText_SkipsHiddenMessages() {
        let safety = makeSafety()
        receive("GOD->ALL  game on", into: safety)
        receive("R3->ALL  rude words", into: safety)
        safety.mute(ChatFixture.rude)
        XCTAssertEqual(safety.lastVisibleText, "GOD->ALL  game on")
    }

    func testVisibleMessages_LastCountsOnlyShownOnes() {
        let safety = makeSafety()
        receive("GOD->ALL  one", into: safety)
        receive("GOD->ALL  two", into: safety)
        receive("R3->ALL  rude", into: safety)
        safety.mute(ChatFixture.rude)
        XCTAssertEqual(safety.visibleMessages(last: 2).map(\.text), ["GOD->ALL  one", "GOD->ALL  two"])
    }

    func testSync_AddsNewMessagesAndClearsOnReset() {
        let safety = makeSafety()
        safety.sync(with: ["GOD->ALL  one", "GOD->ALL  two"])
        safety.sync(with: ["GOD->ALL  one", "GOD->ALL  two", "GOD->ALL  three"])
        XCTAssertEqual(safety.log.map(\.text), ["GOD->ALL  one", "GOD->ALL  two", "GOD->ALL  three"])

        // Leaving a server empties the universe's messages.
        safety.sync(with: [])
        XCTAssertTrue(safety.log.isEmpty)
        safety.sync(with: ["GOD->ALL  new server"])
        XCTAssertEqual(safety.log.map(\.text), ["GOD->ALL  new server"])
    }

    func testMessagesFrom_ListsOnePlayersChat() {
        let safety = makeSafety()
        receive("R3->ALL  one", into: safety)
        receive("F5->ALL  two", into: safety)
        receive("R3->FED  three", into: safety)
        XCTAssertEqual(safety.messages(from: ChatFixture.rude).map(\.text), ["R3->ALL  one", "R3->FED  three"])
    }

    // MARK: - Reporting

    func testReport_EmailHasThePlayerServerTimeAndMessage() throws {
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        let report = ChatReport(playerName: "Rude", server: "pickled.netrek.org", time: time,
                                messages: ["R3->ALL  rude words\n"], address: "reports@example.org")

        XCTAssertTrue(report.subject.contains("Rude"))
        XCTAssertTrue(report.subject.contains("pickled.netrek.org"))
        XCTAssertTrue(report.body.contains("Player: Rude"))
        XCTAssertTrue(report.body.contains("Server: pickled.netrek.org"))
        XCTAssertTrue(report.body.contains("Time: \(report.timeText)"))
        XCTAssertTrue(report.body.contains("R3->ALL  rude words"))

        let url = try XCTUnwrap(report.mailtoURL)
        XCTAssertEqual(url.scheme, "mailto")
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "reports@example.org")
        XCTAssertEqual(components.queryItems?.first { $0.name == "subject" }?.value, report.subject)
        XCTAssertEqual(components.queryItems?.first { $0.name == "body" }?.value, report.body)
        XCTAssertFalse(url.absoluteString.contains(" "))
    }

    func testReport_WithNoMessages_SaysSo() {
        let report = ChatReport(playerName: "Rude", server: "pickled.netrek.org", time: Date(), messages: [])
        XCTAssertTrue(report.body.contains("Player: Rude"))
        XCTAssertFalse(report.body.contains("Message"))
    }

    func testSafety_BuildsAReportForAPlayerOnThisServer() {
        let safety = makeSafety()
        receive("R3->ALL  one", into: safety)
        receive("R3->ALL  two", into: safety)
        let report = safety.report(ChatFixture.rude)
        XCTAssertEqual(report.server, "pickled.netrek.org")
        XCTAssertEqual(report.messages, ["R3->ALL  one", "R3->ALL  two"])

        let one = safety.report(message: safety.log[0])
        XCTAssertEqual(one?.messages, ["R3->ALL  one"])
        XCTAssertNil(safety.report(message: ChatMessage(id: 99, text: "GOD->ALL", sender: .server,
                                                         server: "x", receivedAt: Date())))
    }

    // MARK: - Sending a report (SSS-285 follow-up)

    func testSend_OpensTheMailLinkAndSkipsTheFallbackWhenAccepted() {
        let report = ChatReport(playerName: "Rude", server: "pickled.netrek.org", time: Date(), messages: ["hi"], address: "reports@example.org")
        var opened: URL?
        var fellBack = false
        report.send(open: { url, done in opened = url; done(true) }, fallback: { _ in fellBack = true })
        XCTAssertEqual(opened, report.mailtoURL)
        XCTAssertFalse(fellBack)
    }

    func testSend_ShowsTheFallbackWhenNoMailAppTakesTheLink() {
        let report = ChatReport(playerName: "Rude", server: "pickled.netrek.org", time: Date(), messages: ["hi"], address: "reports@example.org")
        var shown: ChatReport?
        report.send(open: { _, done in done(false) }, fallback: { shown = $0 })
        XCTAssertEqual(shown, report)
    }

    func testReport_FromAMessageAndFromAPlayerCarryTheSameFields() throws {
        let safety = makeSafety()
        receive("R3->ALL  rude words", into: safety)
        let fromPlayer = safety.report(ChatFixture.rude)
        let fromMessage = try XCTUnwrap(safety.report(message: safety.log[0]))
        XCTAssertEqual(fromPlayer.playerName, fromMessage.playerName)
        XCTAssertEqual(fromPlayer.login, fromMessage.login)
        XCTAssertEqual(fromPlayer.host, fromMessage.host)
        XCTAssertEqual(fromPlayer.label, fromMessage.label)
        XCTAssertEqual(fromPlayer.server, fromMessage.server)
        XCTAssertEqual(fromPlayer.messages, fromMessage.messages)
        XCTAssertEqual(fromPlayer.subject, fromMessage.subject)
    }
}
