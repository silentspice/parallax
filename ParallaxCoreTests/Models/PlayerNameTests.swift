//
//  PlayerNameTests.swift
//  ParallaxCoreTests
//
//  The player's Netrek name (SSS-286): the name rules, the loose blocklist,
//  the generated password, which login to send or whether to ask, the
//  servers that refused a name, and what the name screen leads to.
//
//  The blocklist tests read the words from NameBlocklist and name them only
//  by position in failure messages.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class PlayerNameTests: XCTestCase {

    // MARK: - Name rules

    func testOrdinaryNames_Pass() {
        for name in ["Spock", "Kirk", "Ripley", "[DH]Spock", "Mr.X", "Captain Kirk", "R2-D2", "O'Neill",
                     "Torpedo", "Grape", "Peacock", "Therapist", "Dickens", "Raccoon", "Analyst", "Hancock",
                     "Classic", "Spicer", "Kassandra", "abcdefghijklmno"] {
            XCTAssertNil(PlayerNameRule.problem(with: name), "\(name) should pass")
        }
    }

    func testSpacesAtTheEnds_AreTrimmed() {
        XCTAssertEqual(PlayerNameRule.cleaned("  Spock "), "Spock")
        XCTAssertNil(PlayerNameRule.problem(with: "  Spock "))
    }

    func testEmptyName_AsksForOne() {
        XCTAssertEqual(PlayerNameRule.problem(with: "   "), PlayerNameRule.empty)
    }

    func testFifteenCharacters_Fit_SixteenDoNot() {
        // SP_PL_LOGIN keeps 16 bytes with the NUL.
        XCTAssertNil(PlayerNameRule.problem(with: String(repeating: "k", count: 15)))
        XCTAssertEqual(PlayerNameRule.problem(with: String(repeating: "k", count: 16)), PlayerNameRule.tooLong)
    }

    func testOnlyPlainCharacters() {
        for name in ["Spöck", "Kirk🚀", "a/b", "a\\b", "a\"b", "a<b>", "a|b", "a;b", "a\tb"] {
            XCTAssertEqual(PlayerNameRule.problem(with: name), PlayerNameRule.differentName, name)
        }
    }

    func testGuestNames_AreRefused() {
        for name in ["guest", "Guest", "GUEST7", "guest12", "Guest 2", "guest-3"] {
            XCTAssertEqual(PlayerNameRule.problem(with: name), PlayerNameRule.differentName, name)
        }
        XCTAssertNil(PlayerNameRule.problem(with: "Guesthouse"))
    }

    func testRobotNames_AreRefused() {
        for name in ["Robot", "robot", "R0B0T", "robotmk2", "TrainingBot", "Pre_T_Robot!"] {
            XCTAssertEqual(PlayerNameRule.problem(with: name), PlayerNameRule.differentName, name)
        }
    }

    // MARK: - Blocklist

    /// Look-alikes a player might swap in.
    private func disguised(_ word: String) -> String {
        let swaps: [Character: Character] = ["o": "0", "i": "1", "e": "3", "a": "4", "s": "5", "t": "7"]
        return String(word.map { swaps[$0] ?? $0 })
    }

    private func stretched(_ word: String) -> String {
        word.map { String(repeating: String($0), count: 3) }.joined()
    }

    func testEveryWord_IsRefused_Loosely() {
        let all = NameBlocklist.anywhere + NameBlocklist.wholeWord
        for (index, word) in all.enumerated() {
            for variant in [word, word.uppercased(), disguised(word), stretched(word),
                            word.map(String.init).joined(separator: ".")] where variant.count <= 15 {
                XCTAssertTrue(NameBlocklist.matches(variant), "blocklist word #\(index) slipped through")
                XCTAssertEqual(PlayerNameRule.problem(with: variant), PlayerNameRule.differentName,
                               "blocklist word #\(index) slipped through")
            }
        }
    }

    func testAnywhereWords_MatchInsideANName() {
        for (index, word) in NameBlocklist.anywhere.enumerated() {
            XCTAssertTrue(NameBlocklist.matches("xx" + word.capitalized + "99"), "anywhere word #\(index)")
        }
    }

    func testWholeWords_MatchAsAWordOnly() {
        for (index, word) in NameBlocklist.wholeWord.enumerated() {
            XCTAssertTrue(NameBlocklist.matches("Big " + word), "whole word #\(index) as a word")
            XCTAssertTrue(NameBlocklist.matches("[" + disguised(word) + "]"), "whole word #\(index) in brackets")
        }
    }

    func testRealWords_ThatFoldIntoAListedWord_Pass() {
        for name in ["Niger", "NIGERIA", "Nigerian Pilot", "Niagara"] {
            XCTAssertFalse(NameBlocklist.matches(name), name)
        }
    }

    func testRealWords_AllowedOnlyAsTyped() {
        // Every listed word that folds like an allowed word stays refused, in
        // any case and with look-alikes, next to an allowed word too.
        let all = NameBlocklist.anywhere + NameBlocklist.wholeWord
        let lookalikes = all.enumerated().filter { _, word in
            NameBlocklist.alwaysAllowed.contains { NameBlocklist.folded($0) == NameBlocklist.folded(word) }
        }
        XCTAssertFalse(lookalikes.isEmpty)
        for (index, word) in lookalikes {
            XCTAssertTrue(NameBlocklist.matches(word), "word #\(index)")
            XCTAssertTrue(NameBlocklist.matches(word.uppercased()), "word #\(index) in capitals")
            XCTAssertTrue(NameBlocklist.matches(disguised(word)), "word #\(index) disguised")
            XCTAssertTrue(NameBlocklist.matches("Niger " + word), "word #\(index) beside an allowed word")
        }
    }

    func testFolding() {
        XCTAssertEqual(NameBlocklist.folded("Hellooo W0rld!"), "heioworidi")
        XCTAssertEqual(NameBlocklist.folded("$7@r"), "star")
    }

    // MARK: - Password

    func testGeneratedPassword_FitsCPLogin() {
        for _ in 0..<200 {
            let password = NetrekPassword.generate()
            XCTAssertEqual(password.utf8.count, 15)
            XCTAssertNil(NetrekPassword.problem(with: password))
            XCTAssertTrue(password.allSatisfy { NetrekPassword.alphabet.contains($0) })
        }
    }

    func testGeneratedPassword_SurvivesThePacket() throws {
        let password = NetrekPassword.generate()
        let packet = MakePacket.cpLogin(name: "Spock", password: password, login: NetrekUserInfo.neutral)
        // CP_LOGIN: type, query, two pad bytes, name[16], password[16], login[16].
        let field = packet.subdata(in: 20..<36)
        XCTAssertEqual(field.last, 0)
        XCTAssertEqual(String(decoding: field.prefix { $0 != 0 }, as: UTF8.self), password)
    }

    func testAlphabet_HasNoSpacesQuotesOrLookAlikes() {
        for character in " \"'`\\0Oo1Il" {
            XCTAssertFalse(NetrekPassword.alphabet.contains(character), "\(character)")
        }
        XCTAssertGreaterThan(NetrekPassword.alphabet.count, 80)
    }

    func testPasswords_DifferEachTime() {
        let many = Set((0..<50).map { _ in NetrekPassword.generate() })
        XCTAssertEqual(many.count, 50)
    }

    func testTypedPasswords() {
        XCTAssertNil(NetrekPassword.problem(with: "my old pass"))
        XCTAssertNotNil(NetrekPassword.problem(with: ""))
        XCTAssertNotNil(NetrekPassword.problem(with: String(repeating: "x", count: 16)))
        XCTAssertNotNil(NetrekPassword.problem(with: "pässword"))
    }

    // MARK: - Which login

    private func facts(name: String = "", password: String? = nil, askedForName: Bool = false,
                       askedForPassword: Bool = false, taken: Bool = false) -> PlayerNameFacts {
        PlayerNameFacts(name: name, password: password, askedForName: askedForName,
                        askedForPassword: askedForPassword, takenOnThisServer: taken)
    }

    // MARK: Missions and Skirmish (SSS-307)

    func testLocalLogin_UsesTheName_WithNoPassword() {
        XCTAssertEqual(OnlineLoginPlanner.localLogin(name: "Spock"), .named(name: "Spock", password: ""))
        XCTAssertEqual(OnlineLoginPlanner.localLogin(name: "  Spock "), .named(name: "Spock", password: ""))
    }

    func testLocalLogin_IsGuest_WithNoUsableName() {
        XCTAssertEqual(OnlineLoginPlanner.localLogin(name: ""), .guest)
        XCTAssertEqual(OnlineLoginPlanner.localLogin(name: "guest3"), .guest)
        XCTAssertEqual(OnlineLoginPlanner.localLogin(name: String(repeating: "a", count: 16)), .guest)
    }

    func testLocalLogin_Packet_HasTheNameAndAnEmptyPassword() {
        guard case .named(let name, let password) = OnlineLoginPlanner.localLogin(name: "Spock") else {
            return XCTFail("expected a named login")
        }
        let packet = MakePacket.cpLogin(name: name, password: password, login: NetrekUserInfo.neutral)
        // CP_LOGIN: type, query, 2 pad, then 16-byte name, password, login.
        XCTAssertEqual(String(decoding: packet[4..<20].prefix { $0 != 0 }, as: UTF8.self), "Spock")
        XCTAssertTrue(packet[20..<36].allSatisfy { $0 == 0 })
    }

    func testFirstTime_Asks() {
        XCTAssertEqual(OnlineLoginPlanner.plan(facts()), .ask(.firstTime))
    }

    func testAskedOnce_PlaysAsGuestAfter() {
        XCTAssertEqual(OnlineLoginPlanner.plan(facts(askedForName: true)), .login(.guest))
    }

    func testNameAndPassword_LogIn() {
        XCTAssertEqual(OnlineLoginPlanner.plan(facts(name: "Spock", password: "pw", askedForName: true)),
                       .login(.named(name: "Spock", password: "pw")))
        // A name from iCloud needs no first-time question.
        XCTAssertEqual(OnlineLoginPlanner.plan(facts(name: "Spock", password: "pw")),
                       .login(.named(name: "Spock", password: "pw")))
    }

    func testNameWithoutPassword_AsksOnceForIt() {
        XCTAssertEqual(OnlineLoginPlanner.plan(facts(name: "Spock")), .ask(.needsPassword(name: "Spock")))
        XCTAssertEqual(OnlineLoginPlanner.plan(facts(name: "Spock", askedForPassword: true)), .login(.guest))
    }

    func testTakenOnThisServer_PlaysAsGuestWithoutAsking() {
        XCTAssertEqual(OnlineLoginPlanner.plan(facts(name: "Spock", password: "pw", taken: true)), .login(.guest))
    }

    func testNameRefused_OnlyForANamedLoginAtSlotFound() {
        let named = OnlineLogin.named(name: "Spock", password: "pw")
        XCTAssertTrue(OnlineLoginPlanner.isNameRefused(from: .serverSlotFound, to: .noServerSelected, sent: named))
        XCTAssertFalse(OnlineLoginPlanner.isNameRefused(from: .serverSlotFound, to: .noServerSelected, sent: .guest))
        XCTAssertFalse(OnlineLoginPlanner.isNameRefused(from: .serverSlotFound, to: .noServerSelected, sent: nil))
        XCTAssertFalse(OnlineLoginPlanner.isNameRefused(from: .serverSlotFound, to: .loginAccepted, sent: named))
        XCTAssertFalse(OnlineLoginPlanner.isNameRefused(from: .gameActive, to: .noServerSelected, sent: named))
    }

    func testLoggingInText() {
        XCTAssertEqual(OnlineLogin.loggingIn(.named(name: "Spock", password: "x")), "Logging in as Spock")
        XCTAssertEqual(OnlineLogin.loggingIn(.guest), "Logging in as guest")
        XCTAssertFalse(OnlineLogin.loggingIn(.named(name: "Spock", password: "secret")).contains("secret"))
    }

    // MARK: - Taken names

    func testTakenNames_PerNameAndServer() {
        var taken = TakenNames()
        taken.markTaken("Spock", on: "Pickled.netrek.org")
        XCTAssertTrue(taken.isTaken("Spock", on: "pickled.netrek.org"))
        XCTAssertFalse(taken.isTaken("Spock", on: "continuum.us.netrek.org"))
        XCTAssertFalse(taken.isTaken("Kirk", on: "pickled.netrek.org"))
        taken.clear("Spock", on: "pickled.netrek.org")
        XCTAssertFalse(taken.isTaken("Spock", on: "pickled.netrek.org"))
        XCTAssertEqual(taken, TakenNames())
    }

    // MARK: - Synced name

    func testNewestNameWins() {
        let old = PlayerIdentity(name: "Spock", changed: Date(timeIntervalSince1970: 100))
        let new = PlayerIdentity(name: "Kirk", changed: Date(timeIntervalSince1970: 200))
        XCTAssertEqual(old.merged(with: new), new)
        XCTAssertEqual(new.merged(with: old), new)
        XCTAssertEqual(new.merged(with: nil), new)
    }

    // MARK: - The name screen

    func testScreen_KnownNameNeedsItsPassword() {
        XCTAssertEqual(NameScreenRule.problem(name: "Spock", typedPassword: "", reason: .needsPassword(name: "Spock"),
                                              hasPasswordHere: false), NameScreenRule.needsItsPassword)
        XCTAssertNil(NameScreenRule.problem(name: "Spock", typedPassword: "pw", reason: .needsPassword(name: "Spock"),
                                            hasPasswordHere: false))
        XCTAssertNil(NameScreenRule.problem(name: "Kirk", typedPassword: "", reason: .needsPassword(name: "Spock"),
                                            hasPasswordHere: false))
        // The server refused this device's password, so it can't be reused.
        XCTAssertEqual(NameScreenRule.problem(name: "Spock", typedPassword: "", reason: .nameTaken(name: "Spock"),
                                              hasPasswordHere: true), NameScreenRule.needsItsPassword)
        XCTAssertNil(NameScreenRule.problem(name: "Kirk", typedPassword: "", reason: .nameTaken(name: "Spock"),
                                            hasPasswordHere: false))
    }

    func testScreen_ChecksTheNameFirst() {
        XCTAssertEqual(NameScreenRule.problem(name: "guest", typedPassword: "", reason: .firstTime,
                                              hasPasswordHere: false), PlayerNameRule.differentName)
        XCTAssertNil(NameScreenRule.problem(name: "Spock", typedPassword: "", reason: .firstTime,
                                            hasPasswordHere: false))
    }

    func testFollowUp() {
        let joining = NamePrompt(reason: .firstTime, host: "pickled.netrek.org")
        XCTAssertEqual(NamePromptFollowUp.after(joining, .named("Spock")), .connect(host: "pickled.netrek.org"))
        XCTAssertEqual(NamePromptFollowUp.after(joining, .guest), .connect(host: "pickled.netrek.org"))
        XCTAssertEqual(NamePromptFollowUp.after(joining, .cancelled), .nothing)

        let teamSelect = NamePrompt(reason: .chosen, host: "pickled.netrek.org", rejoins: true)
        XCTAssertEqual(NamePromptFollowUp.after(teamSelect, .named("Spock")), .rejoin(host: "pickled.netrek.org"))
        XCTAssertEqual(NamePromptFollowUp.after(teamSelect, .cancelled), .nothing)

        let settings = NamePrompt(reason: .chosen, host: nil)
        XCTAssertEqual(NamePromptFollowUp.after(settings, .named("Spock")), .nothing)
    }

    func testScreenText_HasNoLongDashes() {
        let reasons: [NamePromptReason] = [.firstTime, .chosen, .needsPassword(name: "Spock"), .nameTaken(name: "Spock")]
        for reason in reasons {
            for text in [PlayerNameText.title(for: reason), PlayerNameText.message(for: reason)] {
                XCTAssertFalse(text.contains("\u{2014}"), text)
            }
        }
        XCTAssertEqual(PlayerNameText.message(for: .nameTaken(name: "Spock")),
                       "That name belongs to another player on this server. Pick another name or enter its password.")
    }
}
