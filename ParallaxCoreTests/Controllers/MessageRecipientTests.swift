//
//  MessageRecipientTests.swift
//  ParallaxCoreTests
//
//  Address a message as COW's m does (SSS-347): after m, one key picks who
//  gets it. A everyone, T your own team, F R K O a team, and a player's
//  slot letter (0-9, then a-v) one player.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class MessageRecipientTests: XCTestCase {

    /// Slots 3 and 12 are in the game; everything else is free.
    private func inGame(_ slot: Int) -> Bool { slot == 3 || slot == 12 }

    private func key(_ character: Character, myTeam: Team = .federation) -> MessageRecipient? {
        MessageRecipient.forKey(character, myTeam: myTeam, slotInGame: inGame)
    }

    // MARK: - The address key

    func testA_IsEveryone() {
        XCTAssertEqual(key("A"), .all)
    }

    func testT_IsMyOwnTeam() {
        XCTAssertEqual(key("T", myTeam: .roman), .team(.roman))
        XCTAssertEqual(key("t", myTeam: .orion), .team(.orion))
    }

    func testTeamLetters_PickThatTeam() {
        XCTAssertEqual(key("F"), .team(.federation))
        XCTAssertEqual(key("R"), .team(.roman))
        XCTAssertEqual(key("K"), .team(.kazari))
        XCTAssertEqual(key("O"), .team(.orion))
    }

    func testSlotLetters_PickOnePlayer() {
        XCTAssertEqual(key("3"), .player(3))
        XCTAssertEqual(key("c"), .player(12))
    }

    func testAFreeSlot_IsNoOne() {
        XCTAssertNil(key("4"))
        XCTAssertNil(key("v"))
    }

    func testOtherKeys_AreNoOne() {
        XCTAssertNil(key("w"))   // slot 32 does not exist
        XCTAssertNil(key("Z"))
        XCTAssertNil(key("?"))
    }

    func testT_WithNoTeamYet_IsNoOne() {
        XCTAssertNil(key("T", myTeam: .independent))
    }

    // MARK: - The packet

    private func groupAndIndiv(_ data: Data) -> (UInt8, UInt8) {
        (data[1], data[2])
    }

    func testEveryone_SendsToAll() {
        let packet = MessageRecipient.all.packet(message: "hi")
        XCTAssertEqual(groupAndIndiv(packet).0, MessageFlag.all)
    }

    func testATeam_SendsToThatTeam() {
        let packet = MessageRecipient.team(.kazari).packet(message: "hi")
        XCTAssertEqual(groupAndIndiv(packet).0, MessageFlag.team)
        XCTAssertEqual(groupAndIndiv(packet).1, UInt8(Team.kazari.rawValue))
    }

    func testAPlayer_SendsToThatSlot() {
        let packet = MessageRecipient.player(12).packet(message: "hi")
        XCTAssertEqual(groupAndIndiv(packet).0, MessageFlag.individual)
        XCTAssertEqual(groupAndIndiv(packet).1, 12)
    }

    // MARK: - What the field says

    func testTitles_ArePlainWords() {
        XCTAssertEqual(MessageRecipient.all.title(myTeam: .federation, label: { _ in nil }), "Everyone")
        XCTAssertEqual(MessageRecipient.team(.federation).title(myTeam: .federation, label: { _ in nil }),
                       "Your team")
        XCTAssertEqual(MessageRecipient.team(.roman).title(myTeam: .federation, label: { _ in nil }), "Roman team")
        XCTAssertEqual(MessageRecipient.player(3).title(myTeam: .federation, label: { _ in "R3 Rude" }), "R3 Rude")
    }

    // MARK: - Your copy

    /// "R3" for slot 3, "F1" for slot 1.
    private func label(_ slot: Int) -> String? { slot == 3 ? "R3" : slot == 1 ? "F1" : nil }

    func testServersDoNotEchoMessagesToOthers_SoTheAppKeepsACopy() {
        // As COW: a message to another team or another player shows here too.
        XCTAssertEqual(MessageRecipient.player(3).copyForMe(text: "watch out", mySlot: 1, myTeam: .federation, label: label),
                       "F1->R3   watch out")
        XCTAssertEqual(MessageRecipient.team(.roman).copyForMe(text: "peace?", mySlot: 1, myTeam: .federation, label: label),
                       "F1->ROM  peace?")
        // The server sends these back itself.
        XCTAssertNil(MessageRecipient.all.copyForMe(text: "hi", mySlot: 1, myTeam: .federation, label: label))
        XCTAssertNil(MessageRecipient.team(.federation).copyForMe(text: "hi", mySlot: 1, myTeam: .federation, label: label))
        XCTAssertNil(MessageRecipient.player(1).copyForMe(text: "hi", mySlot: 1, myTeam: .federation, label: label))
    }

    func testTheCopy_IsInTheRightStream() {
        let toPlayer = MessageRecipient.player(3).copyForMe(text: "x", mySlot: 1, myTeam: .federation, label: label) ?? ""
        let toTeam = MessageRecipient.team(.roman).copyForMe(text: "x", mySlot: 1, myTeam: .federation, label: label) ?? ""
        XCTAssertEqual(MessageStream.of(toPlayer), .toYou)
        XCTAssertEqual(MessageStream.of(toTeam), .team)
    }

    // MARK: - The key after m

    private func addressKey(_ keyCode: UInt16, _ characters: String) -> MessageAddressKey {
        MessageAddressKey.action(keyCode: keyCode, characters: characters, myTeam: .federation, slotInGame: inGame)
    }

    func testAfterM_ALetterPicksTheRecipient() {
        XCTAssertEqual(addressKey(0, "A"), .pick(.all))
        XCTAssertEqual(addressKey(8, "c"), .pick(.player(12)))
    }

    func testAfterM_EscapeLeaves_ReturnKeepsTheLastRecipient() {
        XCTAssertEqual(addressKey(53, "\u{1b}"), .leave)
        XCTAssertEqual(addressKey(36, "\r"), .keep)
    }

    func testAfterM_AnyOtherKey_IsNotARecipient() {
        XCTAssertEqual(addressKey(13, "w"), .notARecipient)
        XCTAssertEqual(addressKey(21, "4"), .notARecipient)
    }
}
