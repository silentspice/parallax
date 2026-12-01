//
//  DeathReasonTests.swift
//  ParallaxCoreTests
//
//  A death online dropped the player back to ship selection with no reason,
//  so it looked like a lost connection (SSS-310). Every classic whydead code
//  gets a plain sentence; a ghostbust reads unlike a kill.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class DeathReasonTests: XCTestCase {

    private func sentence(_ code: Int, killer: String? = "Lismond (R3)", planet: String? = "Rigel",
                          team: String? = "Roman") -> String? {
        DeathReason.sentence(whyDead: code, killer: killer, planet: planet, winningTeam: team)
    }

    func testNoDeathYet_SaysNothing() {
        XCTAssertNil(sentence(0))
    }

    func testEveryClassicCode_HasASentence() {
        for code in 1...18 {
            let text = sentence(code)
            XCTAssertNotNil(text, "code \(code)")
            XCTAssertFalse(text!.contains("reason \(code)"), "code \(code) fell through to the unknown sentence")
        }
    }

    func testWeaponKills_NameTheKiller() {
        XCTAssertEqual(sentence(2), "A torpedo from Lismond (R3) destroyed your ship.")
        XCTAssertEqual(sentence(3), "A laser from Lismond (R3) destroyed your ship.")
        XCTAssertEqual(sentence(11), "A plasma torpedo from Lismond (R3) destroyed your ship.")
        XCTAssertEqual(sentence(5), "The explosion of Lismond (R3)'s ship destroyed yours.")
    }

    func testTheSecondCodes_ReadAsTheirClassicTwins() {
        XCTAssertEqual(sentence(16), sentence(2))
        XCTAssertEqual(sentence(17), sentence(5))
        XCTAssertEqual(sentence(18), sentence(11))
    }

    func testAPlanetKill_NamesThePlanet() {
        XCTAssertEqual(sentence(4), "The defenses of Rigel destroyed your ship.")
        XCTAssertEqual(sentence(4, planet: nil), "Planet defenses destroyed your ship.")
    }

    func testAConquest_NamesTheWinningTeam() {
        XCTAssertEqual(sentence(7), "Roman conquered the galaxy. The game has restarted.")
    }

    func testWithNoKillerKnown_TheSentenceStillReads() {
        XCTAssertEqual(sentence(2, killer: nil), "A torpedo destroyed your ship.")
        XCTAssertEqual(sentence(5, killer: nil), "A nearby ship exploded and destroyed yours.")
    }

    func testAGhostbust_ReadsUnlikeAKill() {
        let ghost = sentence(8)!
        XCTAssertTrue(ghost.hasPrefix("Ghostbusted"))
        XCTAssertFalse(ghost.contains("destroyed"))
        XCTAssertFalse(ghost.contains("Lismond"))
    }

    func testAnUnknownCode_GivesTheNumber() {
        XCTAssertEqual(sentence(42), "Your ship was destroyed (reason 42).")
    }

    func testWordsFollowTheStudioStyle() {
        for code in 0...18 {
            guard let text = sentence(code) else { continue }
            XCTAssertFalse(text.lowercased().contains("phaser"), "code \(code): say laser")
            XCTAssertFalse(text.contains("\u{2014}"), "code \(code): no em-dash")
        }
    }

    func testKillerName_UsesTheClassicTeamLetterAndSlot() {
        XCTAssertEqual(DeathReason.killerName(name: "Lismond", team: .roman, slot: 3), "Lismond (R3)")
        XCTAssertEqual(DeathReason.killerName(name: "Bot", team: .orion, slot: 11), "Bot (Ob)")
    }

    @MainActor
    func testLeavingTheServer_ClearsTheReason() {
        let gsm = GameStateManager()
        gsm.lastDeath = "A torpedo destroyed your ship."
        gsm.newGameState(.noServerSelected)
        XCTAssertNil(gsm.lastDeath)
    }

    // MARK: - Review fixes (SSS-310)

    func testAKillerWhoHasLeft_IsLeftOut() {
        XCTAssertNil(DeathReason.killerName(name: "", team: .independent, slot: 3))
        XCTAssertNil(DeathReason.killerName(name: "   ", team: .roman, slot: 3))
        XCTAssertNil(DeathReason.killerName(name: "Lismond", team: .roman, slot: 3, slotInUse: false))
        XCTAssertEqual(sentence(2, killer: DeathReason.killerName(name: "", team: .independent, slot: 3)),
                       "A torpedo destroyed your ship.")
    }

    func testSlotLabel_IsTheOneLabelEverywhere() {
        XCTAssertEqual(NetrekMath.slotLabel(team: .roman, slot: 3), "R3")
        XCTAssertEqual(NetrekMath.slotLabel(team: .federation, slot: 10), "Fa")
        XCTAssertEqual(RadialMenuReadout.shipLabel(team: "R", slot: 3, shipName: nil, playerName: ""), "R3")
        XCTAssertEqual(RadialMenuReadout.shipLabel(team: "O", slot: 11, shipName: nil, playerName: ""), "Ob")
    }

    @MainActor
    func testTwoDeathsWithTheSameReason_CountAsTwo() {
        let gsm = GameStateManager()
        gsm.shipDied(reason: "A torpedo destroyed your ship.")
        gsm.shipDied(reason: "A torpedo destroyed your ship.")
        XCTAssertEqual(gsm.deathCount, 2)
    }

    @MainActor
    func testTheSecondRead_ReplacesTheFirst_ForTheSameDeath() {
        // The first read can still hold the previous death's sticky reason.
        let gsm = GameStateManager()
        gsm.shipDied(reason: "The server reset your ship.")
        gsm.updateDeathReason("A laser from Bot (Ob) destroyed your ship.", forDeath: gsm.deathCount)
        XCTAssertEqual(gsm.lastDeath, "A laser from Bot (Ob) destroyed your ship.")
    }

    @MainActor
    func testALateRead_NeverOverwritesANewerDeath() {
        let gsm = GameStateManager()
        gsm.shipDied(reason: "first")
        let firstDeath = gsm.deathCount
        gsm.shipDied(reason: "second")
        gsm.updateDeathReason("stale", forDeath: firstDeath)
        XCTAssertEqual(gsm.lastDeath, "second")
    }

    @MainActor
    func testASecondReadWithNoReason_KeepsTheFirst() {
        let gsm = GameStateManager()
        gsm.shipDied(reason: "A torpedo destroyed your ship.")
        gsm.updateDeathReason(nil, forDeath: gsm.deathCount)
        XCTAssertEqual(gsm.lastDeath, "A torpedo destroyed your ship.")
    }
}
