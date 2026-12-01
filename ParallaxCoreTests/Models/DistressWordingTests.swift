//
//  DistressWordingTests.swift
//  ParallaxCoreTests
//
//  Ask the server for RC_DISTRESS and show distress calls in Parallax's own
//  words (SSS-349). With the feature on, a classic server relays calls in
//  binary and each client words them itself, as COW does with its own
//  texts. Parallax uses plain words and full planet names.
//

import XCTest
import NetrekProtocol
@testable import Parallax

@MainActor
final class DistressWordingTests: XCTestCase {

    // MARK: - Asking for the feature

    func testTheClientAsksForRCDistress() {
        let manager = ServerConnectionManager()
        XCTAssertTrue(manager.clientFeatures.contains("RC_DISTRESS"))
        XCTAssertTrue(GameConstants.clientFeatures.contains("RC_DISTRESS"))
    }

    func testThePacketAnalyzer_ShowsCallsAsText_NotRawBytes() {
        let manager = ServerConnectionManager()
        manager.createPacketAnalyzer()
        XCTAssertEqual(manager.analyzer?.expandsDistressCalls, true)
    }

    // MARK: - The words

    /// Planet 0 is Earth, 1 is Rome with 6 armies; slot 1 is F1, slot 3 R3.
    private let names = DistressNames(
        planet: { [0: "Earth", 1: "Rome"][$0] },
        ship: { [1: "F1", 2: "F2", 3: "R3"][$0] },
        armiesAt: { $0 == 1 ? 6 : nil },
        senderShip: .cruiser)

    private func words(_ type: DistressType, armies: Int = 3, status: DistressStatus = [],
                       senderShip: ShipType? = .cruiser) -> String {
        var names = self.names
        names.senderShip = senderShip
        let call = Distress(type: type, sender: 1, damage: 40, shields: 20, fuel: 60, armies: armies, status: status,
                            nearestPlanet: 0, targetPlanet: 1, targetEnemy: 3, targetFriend: 2, targetPlayer: 3)
        return DistressWording.sentence(call, names: names)
    }

    func testHelp_GivesTheShipsState() {
        XCTAssertEqual(words(.generic), "Help! Cruiser, shields 20%, damage 40%, fuel 60%, 3 armies")
        XCTAssertEqual(words(.generic, armies: 1, status: [.enginesOverheated, .weaponsOverheated]),
                       "Help! Cruiser, shields 20%, damage 40%, fuel 60%, 1 army, engines too hot, weapons too hot")
    }

    func testCarrying_SaysHowManyArmies() {
        XCTAssertEqual(words(.carrying), "Carrying 3 armies")
        XCTAssertEqual(words(.carrying, armies: 0), "Carrying no armies")
        XCTAssertEqual(words(.carrying, armies: 1, senderShip: .starbase), "Starbase carrying 1 army")
    }

    func testCallsAboutAPlanet_UseItsFullName() {
        XCTAssertEqual(words(.take), "Taking Rome with 3 armies, 6 there")
        XCTAssertEqual(words(.bomb), "Help bomb Rome, 6 armies there")
        XCTAssertEqual(words(.savePlanet), "Emergency at Rome!")
        XCTAssertEqual(words(.spaceControl), "Help hold space at Rome")
        XCTAssertEqual(words(.controlling), "Holding space at Rome")
        XCTAssertEqual(words(.asbomb), "Don't bomb Rome, leave it to me")
        XCTAssertEqual(words(.pop), "Rome has 6 armies")
    }

    func testCallsAboutAShip_NameIt() {
        XCTAssertEqual(words(.ogg), "Help attack R3 near Rome")
        XCTAssertEqual(words(.ogging), "Attacking R3")
        XCTAssertEqual(words(.escorting), "Escorting F2 (shields 20%, damage 40%, fuel 60%)")
        XCTAssertEqual(words(.baseOgg), "Attack the starbase with F2 now!")
        XCTAssertEqual(words(.asw), "Stopping R3 from bombing near Earth")
        XCTAssertEqual(words(.freeBeer), "R3 is an easy kill")
        XCTAssertEqual(words(.noGas), "R3 near Rome is out of fuel")
        XCTAssertEqual(words(.crippled), "R3 near Rome is badly damaged")
        XCTAssertEqual(words(.pickup), "R3 picked up armies near Rome")
    }

    func testStatusCalls_SayWhereAndWhat() {
        XCTAssertEqual(words(.help1), "Help me! Shields 20%, damage 40%, fuel 60%, 3 armies")
        XCTAssertEqual(words(.doing1), "At Rome with 3 armies (shields 20%, damage 40%, fuel 60%)")
        XCTAssertEqual(words(.other2, armies: 0), "At Rome (shields 20%, damage 40%, fuel 60%)")
    }

    func testThePlainWordsRule_NoEmDashesOrPhasers() {
        for type in DistressType.allCases where DistressType.sendable.contains(type.rawValue) {
            let text = words(type)
            XCTAssertFalse(text.contains("\u{2014}"), text)
            XCTAssertFalse(text.lowercased().contains("phaser"), text)
        }
    }

    func testTheLine_KeepsTheServersAddress() {
        let call = Distress(type: .carrying, sender: 1, armies: 2)
        let body = Array(" F1->FED  ".utf8) + call.encode()
        let message = ReceivedMessage(flags: MessageFlag.relayedTeamDistress, recipient: 1, sender: 1, body: body)
        XCTAssertEqual(DistressWording.line(for: call, message: message, names: names), " F1->FED  Carrying 2 armies")
        XCTAssertEqual(MessageStream.of(DistressWording.line(for: call, message: message, names: names)), .team)
        XCTAssertEqual(ChatSender.slot(in: DistressWording.line(for: call, message: message, names: names)), 1)
    }

    // MARK: - In the message list

    func testAReceivedCall_ShowsInTheAppsOwnWords() {
        let universe = Universe()
        universe.updatePlayer(playerId: 1, shipType: ShipType.cruiser.rawValue, team: Team.federation.rawValue)
        universe.players[1].update(rank: 0, name: "Ann", login: "ann")
        let safety = ChatSafety(universe: universe, defaults: makeScratchDefaults())
        let call = Distress(type: .carrying, sender: 1, armies: 4)
        let body = Array(" F1->FED  ".utf8) + call.encode()
        let message = ReceivedMessage(flags: MessageFlag.relayedTeamDistress, recipient: 1, sender: 1, body: body)

        // The package puts the classic text in the list, then reports the call.
        let classic = NetrekMath.sanitizeString(universe.defaultText(for: call) ?? "")
        universe.gotMessage(classic)
        drainMainQueue()
        safety.showDistress(call, message: message, in: universe)
        drainMainQueue()

        XCTAssertEqual(safety.log.last?.text, " F1->FED  Carrying 4 armies")
        XCTAssertEqual(safety.log.last?.stream, .team)
    }

    func testAReceivedCall_IsReworded_EvenBeforeTheListCatchesUp() {
        let universe = Universe()
        universe.updatePlayer(playerId: 1, shipType: ShipType.cruiser.rawValue, team: Team.federation.rawValue)
        let safety = ChatSafety(universe: universe, defaults: makeScratchDefaults())
        let call = Distress(type: .carrying, sender: 1, armies: 0)
        let body = Array(" F1->FED  ".utf8) + call.encode()
        let message = ReceivedMessage(flags: MessageFlag.relayedTeamDistress, recipient: 1, sender: 1, body: body)
        let classic = NetrekMath.sanitizeString(universe.defaultText(for: call) ?? "")

        safety.sync(with: [classic])                     // already read
        safety.showDistress(call, message: message, in: universe, messages: [classic])
        XCTAssertEqual(safety.log.last?.text, " F1->FED  Carrying no armies")

        let later = ChatSafety(universe: nil, defaults: makeScratchDefaults())
        later.showDistress(call, message: message, in: universe, messages: [classic])
        later.sync(with: [classic])                      // read after
        XCTAssertEqual(later.log.last?.text, " F1->FED  Carrying no armies")
    }

    func testAnotherLine_IsNeverReworded() {
        let universe = Universe()
        let safety = ChatSafety(universe: nil, defaults: makeScratchDefaults())
        let call = Distress(type: .carrying, sender: 1, armies: 4)
        let message = ReceivedMessage(flags: MessageFlag.relayedTeamDistress, recipient: 1, sender: 1,
                                      body: Array(" F1->FED  ".utf8) + call.encode())
        safety.sync(with: ["GOD->ALL  something else"])
        safety.showDistress(call, message: message, in: universe, messages: ["GOD->ALL  something else"])
        XCTAssertEqual(safety.log.last?.text, "GOD->ALL  something else")
    }

    private func drainMainQueue() {
        let done = expectation(description: "main queue")
        DispatchQueue.main.async { DispatchQueue.main.async { done.fulfill() } }
        wait(for: [done], timeout: 1)
    }
}
