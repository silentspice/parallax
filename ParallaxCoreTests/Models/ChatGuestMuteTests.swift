//
//  ChatGuestMuteTests.swift
//  ParallaxCoreTests
//
//  Mutes that a stranger can't inherit (SSS-285): a named player is muted
//  by name, login and server; a guest only for this game, by slot (and
//  host, when the server sends one), never saved. Reports carry the login
//  and host.
//

import XCTest
@testable import Parallax

/// The players in these tests, as SP_PL_LOGIN would report them.
enum ChatFixture {
    static let server = "pickled.netrek.org"
    static let me = ChatPlayer(slot: 1, name: "Me", login: "me", host: "10.0.0.1", label: "F1")
    static let rude = ChatPlayer(slot: 3, name: "Rude", login: "rude", host: "10.0.0.3", label: "R3")
    static let nice = ChatPlayer(slot: 5, name: "Nice", login: "nice", host: "", label: "F5")
    static let impostor = ChatPlayer(slot: 4, name: "Rude", login: "someoneelse", host: "10.0.0.4", label: "R4")
    static let guestSix = ChatPlayer(slot: 6, name: "guest", login: "", host: "10.0.0.6", label: "F6")
    static let guestSeven = ChatPlayer(slot: 7, name: "Guest", login: "", host: "10.0.0.7", label: "R7")
    static let nameless = ChatPlayer(slot: 8, name: "", login: "", host: "", label: "F8")

    static let players = [me, rude, nice, impostor, guestSix, guestSeven, nameless]

    static func player(_ slot: Int) -> ChatPlayer? {
        players.first { $0.slot == slot }
    }
}

@MainActor
final class ChatGuestMuteTests: XCTestCase {

    private let suite = "ChatGuestMuteTests"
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

    private func makeSafety() -> ChatSafety {
        let safety = ChatSafety(universe: nil, defaults: defaults)
        safety.serverName = { ChatFixture.server }
        return safety
    }

    private func receive(_ text: String, into safety: ChatSafety) {
        safety.receive(text, sender: ChatFixture.player, mySlot: 1)
    }

    private func visibleTexts(_ safety: ChatSafety) -> [String] {
        safety.visibleMessages.map(\.text)
    }

    // MARK: - Who counts as a guest

    func testGuests_AreGenericNamesOrTheGuestLogin() {
        XCTAssertTrue(ChatFixture.guestSix.isGuest)
        XCTAssertTrue(ChatFixture.guestSeven.isGuest, "Guest in any case")
        XCTAssertTrue(ChatFixture.nameless.isGuest, "An empty name")
        XCTAssertTrue(ChatPlayer(slot: 2, name: "  ", login: "", host: "", label: "F2").isGuest)
        XCTAssertTrue(ChatPlayer(slot: 2, name: "Zed", login: "GUEST", host: "", label: "F2").isGuest)
        XCTAssertFalse(ChatFixture.rude.isGuest)
        XCTAssertFalse(ChatPlayer(slot: 2, name: "Guestimator", login: "", host: "", label: "F2").isGuest)
    }

    func testNumberedGuests_FromOurServers_AreGuests() {
        // NetrekServerLib names its guests guest1, guest2 and so on.
        XCTAssertTrue(ChatPlayer(slot: 2, name: "guest1", login: "", host: "", label: "F2").isGuest)
        XCTAssertTrue(ChatPlayer(slot: 2, name: "Guest12", login: "", host: "", label: "F2").isGuest)
        XCTAssertTrue(ChatPlayer(slot: 2, name: "Zed", login: "guest3", host: "", label: "F2").isGuest)
        XCTAssertFalse(ChatPlayer(slot: 2, name: "guest1x", login: "", host: "", label: "F2").isGuest)
        XCTAssertFalse(ChatPlayer(slot: 2, name: "guest 1", login: "", host: "", label: "F2").isGuest)
    }

    // MARK: - Guests

    func testGuestMute_IsPerSlot_AndNotSaved() {
        let safety = makeSafety()
        receive("F6->ALL  guest six", into: safety)
        safety.mute(ChatFixture.guestSix)

        XCTAssertTrue(visibleTexts(safety).isEmpty)
        XCTAssertTrue(safety.isMuted(ChatFixture.guestSix))
        XCTAssertTrue(safety.muted.isEmpty, "Nothing is saved or synced for a guest")

        // The next launch doesn't remember it.
        let later = makeSafety()
        receive("F6->ALL  guest six again", into: later)
        XCTAssertEqual(visibleTexts(later), ["F6->ALL  guest six again"])
    }

    func testTwoGuests_AreSeparate() {
        let safety = makeSafety()
        safety.mute(ChatFixture.guestSix)
        receive("F6->ALL  six", into: safety)
        receive("R7->ALL  seven", into: safety)
        XCTAssertEqual(visibleTexts(safety), ["R7->ALL  seven"])
        XCTAssertFalse(safety.isMuted(ChatFixture.guestSeven))
    }

    func testGuestMute_DoesNotPassToTheNextGuestFromAnotherHost() {
        let safety = makeSafety()
        safety.mute(ChatFixture.guestSix)
        let newcomer = ChatPlayer(slot: 6, name: "guest", login: "", host: "10.0.0.99", label: "F6")
        XCTAssertFalse(safety.isMuted(newcomer))
    }

    func testGuestMute_DoesNotPassToANamedPlayerInThatSlot() {
        let safety = makeSafety()
        safety.mute(ChatFixture.guestSix)
        let named = ChatPlayer(slot: 6, name: "Rude", login: "rude", host: "10.0.0.6", label: "F6")
        XCTAssertFalse(safety.isMuted(named))
    }

    func testGuestMutes_ClearWhenYouLeaveTheServer() {
        let safety = makeSafety()
        safety.sync(with: ["GOD->ALL  hello"])
        safety.mute(ChatFixture.guestSix)
        XCTAssertEqual(safety.guestMutes.count, 1)

        safety.sync(with: [])
        XCTAssertTrue(safety.guestMutes.isEmpty)
        XCTAssertFalse(safety.isMuted(ChatFixture.guestSix))
    }

    func testMutedList_ShowsGuestsForThisGame() {
        let safety = makeSafety()
        safety.mute(ChatFixture.rude)
        safety.mute(ChatFixture.guestSix)
        XCTAssertEqual(safety.guestMutes.map(\.title), ["Guest (F6, this game)"])
        XCTAssertEqual(safety.mutedCount, 2)

        safety.unmute(guest: safety.guestMutes[0])
        XCTAssertTrue(safety.guestMutes.isEmpty)
        XCTAssertEqual(safety.mutedCount, 1)
    }

    // MARK: - Named players

    func testNamedMute_IsByNameLoginAndServer() {
        let safety = makeSafety()
        safety.mute(ChatFixture.rude)
        XCTAssertEqual(safety.muted, [MutedPlayer(name: "Rude", server: ChatFixture.server, login: "rude")])
    }

    func testNamedMute_DoesNotMatchADifferentLogin() {
        let safety = makeSafety()
        safety.mute(ChatFixture.rude)
        receive("R4->ALL  same name, someone else", into: safety)
        XCTAssertFalse(safety.isMuted(ChatFixture.impostor))
        XCTAssertEqual(visibleTexts(safety), ["R4->ALL  same name, someone else"])
    }

    func testAnEntryWithNoLogin_StillMatchesAnyLogin() throws {
        // Saved before mutes had a login: the JSON has no "login" key.
        let json = """
        {"mutes":[{"player":{"name":"Rude","server":"pickled.netrek.org"},"isMuted":true,"changed":0}],
         "showsPlayerChat":true,"showsPlayerChatChanged":-63114076800}
        """
        defaults.set(Data(json.utf8), forKey: ChatSettingsStore.storageKey)

        let safety = makeSafety()
        XCTAssertEqual(safety.muted, [MutedPlayer(name: "Rude", server: ChatFixture.server, login: nil)])
        XCTAssertTrue(safety.isMuted(ChatFixture.rude))
        XCTAssertTrue(safety.isMuted(ChatFixture.impostor))

        // Unmuting the player clears the old entry too.
        safety.unmute(ChatFixture.rude)
        XCTAssertFalse(safety.isMuted(ChatFixture.impostor))
    }

    // MARK: - Reports

    func testReport_HasTheLoginAndHost() {
        let safety = makeSafety()
        receive("R3->ALL  rude words", into: safety)
        let report = safety.report(ChatFixture.rude)

        XCTAssertTrue(report.body.contains("Player: Rude (R3)"))
        XCTAssertTrue(report.body.contains("Login: rude"))
        XCTAssertTrue(report.body.contains("Host: 10.0.0.3"))
        XCTAssertTrue(report.body.contains("R3->ALL  rude words"))

        let fromMessage = safety.report(message: safety.log[0])
        XCTAssertTrue(fromMessage?.body.contains("Login: rude") ?? false)
        XCTAssertTrue(fromMessage?.body.contains("Host: 10.0.0.3") ?? false)
    }

    func testReport_LeavesOutAHostTheServerDidNotSend() {
        let report = makeSafety().report(ChatFixture.nice)
        XCTAssertTrue(report.body.contains("Login: nice"))
        XCTAssertFalse(report.body.contains("Host:"))
    }
}
