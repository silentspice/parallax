//
//  DistressKeysTests.swift
//  ParallaxCoreTests
//
//  RCD distress calls from the Mac keyboard (SSS-348), in place of the old
//  free-text MAYDAY and ESCORT lines: E calls for help, F reports armies,
//  and Control keys send the rest, on COW's default keys. A server that
//  offers RC_DISTRESS gets the binary call, which every client words its
//  own way; any other server gets the classic text as a team message.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class DistressKeysTests: XCTestCase {

    private var keymap: KeymapController!
    private var sender: MockNetworkSender!
    private var state: MockGameStateProvider!
    private var offersRCDistress = false
    private let universe = Universe.universe

    override func setUp() {
        super.setUp()
        sender = MockNetworkSender()
        state = MockGameStateProvider(gameState: .gameActive)
        keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.setDefaults()
        keymap.networkSender = sender
        keymap.gameStateProvider = state
        offersRCDistress = false
        keymap.serverOffersRCDistress = { [unowned self] in self.offersRCDistress }
        setUpGame()
    }

    override func tearDown() {
        universe.reset()
        keymap = nil
        sender = nil
        state = nil
        super.tearDown()
    }

    /// I am F1 in a cruiser at (10000, 10000) with 3 armies; R3 sits at
    /// (30000, 30000); planet 0 is at (10000, 12000), planet 1 at (30000, 31000).
    private func setUpGame() {
        // Start from an empty galaxy: other tests share Universe.universe.
        // Universe.reset keeps slot status, so free every slot as well, or a
        // ship another test left alive can be the call's target (SSS-246).
        universe.reset()
        for player in universe.players { player.update(sp_pstatus: 0) }
        universe.me = 1
        universe.shipInfo[.cruiser] = ShipInfo(shipType: .cruiser, torpSpeed: 12, phaserRange: 100, maxSpeed: 9,
                                               maxFuel: 10000, maxShield: 100, maxDamage: 100, maxWpnTmp: 1000,
                                               maxEngTmp: 1000, width: 20, height: 20, maxArmies: 10)
        universe.updatePlayer(playerId: 1, shipType: ShipType.cruiser.rawValue, team: Team.federation.rawValue)
        universe.updatePlayer(playerId: 1, directionNetrek: 0, speed: 0, positionX: 10000, positionY: 10000)
        universe.players[1].update(sp_pstatus: 2)
        universe.players[1].updateMe(myPlayerId: 1, hostile: 0, war: 0, armies: 3, tractor: 0, flags: 0,
                                     damage: 40, shieldStrength: 20, fuel: 6000, engineTemp: 0, weaponsTemp: 0,
                                     whyDead: 0, whoDead: 0)
        universe.updatePlayer(playerId: 3, shipType: ShipType.destroyer.rawValue, team: Team.roman.rawValue)
        universe.updatePlayer(playerId: 3, directionNetrek: 0, speed: 0, positionX: 30000, positionY: 30000)
        universe.players[3].update(sp_pstatus: 2)
        universe.planets[0].update(name: "Earth", positionX: 10000, positionY: 12000)
        universe.planets[1].update(name: "Rome", positionX: 30000, positionY: 31000)
        drainMainQueue()
    }

    /// Slot status and planet places are set on the main queue. A cold
    /// test host can hold the main queue for over a second while the app
    /// starts, so wait longer than that; it returns as soon as it drains.
    private func drainMainQueue() {
        let settled = expectation(description: "updates applied")
        DispatchQueue.main.async { settled.fulfill() }
        wait(for: [settled], timeout: 10)
    }

    // MARK: - Default keys

    func testE_CallsForHelp_F_ReportsArmies() {
        XCTAssertEqual(keymap.keymap[.EKey], .distressHelp)
        XCTAssertEqual(keymap.keymap[.FKey], .distressCarrying)
    }

    func testControlKeys_SendTheOtherCalls() {
        XCTAssertEqual(keymap.keymap[.controlTKey], .distressTaking)
        XCTAssertEqual(keymap.keymap[.controlOKey], .distressOgg)
        XCTAssertEqual(keymap.keymap[.controlBKey], .distressBomb)
        XCTAssertEqual(keymap.keymap[.controlCKey], .distressSpaceControl)
        XCTAssertEqual(keymap.keymap[.controlEKey], .distressEscorting)
        XCTAssertEqual(keymap.keymap[.controlPKey], .distressOgging)
        XCTAssertEqual(keymap.keymap[.controlMKey], .distressBombing)
        XCTAssertEqual(keymap.keymap[.controlLKey], .distressControlling)
        XCTAssertEqual(keymap.keymap[.controlFKey], .distressFreeBeer)
        XCTAssertEqual(keymap.keymap[.controlNKey], .distressNoGas)
        XCTAssertEqual(keymap.keymap[.controlHKey], .distressCrippled)
        XCTAssertEqual(keymap.keymap[.controlOneKey], .distressSavePlanet)
        XCTAssertEqual(keymap.keymap[.controlTwoKey], .distressBaseOgg)
        XCTAssertEqual(keymap.keymap[.controlThreeKey], .distressHelp1)
        XCTAssertEqual(keymap.keymap[.controlFourKey], .distressHelp2)
        XCTAssertEqual(keymap.keymap[.controlFiveKey], .distressAntiBombing)
        XCTAssertEqual(keymap.keymap[.controlSixKey], .distressDontBomb)
        XCTAssertEqual(keymap.keymap[.controlSevenKey], .distressDoing1)
        XCTAssertEqual(keymap.keymap[.controlEightKey], .distressDoing2)
        XCTAssertEqual(keymap.keymap[.controlNineKey], .distressPickup)
        XCTAssertEqual(keymap.keymap[.controlZeroKey], .distressPop)
        XCTAssertEqual(keymap.keymap[.controlAtKey], .distressOther1)
        XCTAssertEqual(keymap.keymap[.controlPoundKey], .distressOther2)
        // Shift-Control letters, as in COW.
        XCTAssertEqual(keymap.keymap[.controlShiftTKey], .distressTaking)
        XCTAssertEqual(keymap.keymap[.controlShiftOKey], .distressOgging)
        XCTAssertEqual(keymap.keymap[.controlShiftBKey], .distressBombing)
        XCTAssertEqual(keymap.keymap[.controlShiftCKey], .distressControlling)
    }

    func testEveryCallACOWClientCanSend_HasACommand() {
        let types = Command.allCases.compactMap(\.distressType)
        XCTAssertEqual(Set(types), Set(DistressType.allCases.filter { DistressType.sendable.contains($0.rawValue) }))
        XCTAssertEqual(types.count, Set(types).count)
    }

    // MARK: - Reading a key press

    func testAControlKey_IsReadWithoutTheControlCharacter() {
        XCTAssertEqual(Control.forKeyPress(characters: "\u{14}", ignoringModifiers: "t", control: true), .controlTKey)
        XCTAssertEqual(Control.forKeyPress(characters: "\u{14}", ignoringModifiers: "T", control: true),
                       .controlShiftTKey)
        XCTAssertEqual(Control.forKeyPress(characters: "\r", ignoringModifiers: "m", control: true), .controlMKey)
        XCTAssertEqual(Control.forKeyPress(characters: "1", ignoringModifiers: "1", control: true), .controlOneKey)
        XCTAssertEqual(Control.forKeyPress(characters: "@", ignoringModifiers: "@", control: true), .controlAtKey)
    }

    func testAPlainKey_IsTheKeyItTypes() {
        XCTAssertEqual(Control.forKeyPress(characters: "E", ignoringModifiers: "E", control: false), .EKey)
        XCTAssertEqual(Control.forKeyPress(characters: "t", ignoringModifiers: "t", control: false), .tKey)
        XCTAssertNil(Control.forKeyPress(characters: "\u{1a}", ignoringModifiers: "z", control: true))
    }

    // MARK: - Sending

    func testWithoutRCDistress_TheCallGoesAsTeamText() throws {
        keymap.execute(.EKey, location: nil)
        let packet = try XCTUnwrap(sender.lastSentData)
        XCTAssertEqual(packet[0], 1)                       // CP_MESSAGE
        XCTAssertEqual(packet[1], MessageFlag.team)
        XCTAssertEqual(packet[2], UInt8(Team.federation.rawValue))
        let text = String(decoding: packet[4...].prefix { $0 != 0 }, as: UTF8.self)
        XCTAssertTrue(text.contains("Help(CA)!"), text)
        XCTAssertTrue(text.contains("20% shd, 40% dmg, 60% fuel"), text)
    }

    func testWithRCDistress_TheCallGoesInBinary() throws {
        offersRCDistress = true
        keymap.execute(.FKey, location: nil)
        let packet = try XCTUnwrap(sender.lastSentData)
        XCTAssertEqual(packet[1], Distress.group)
        XCTAssertEqual(packet[2], UInt8(Team.federation.rawValue))
        let call = try XCTUnwrap(Distress.decode(clientMessage: Array(packet[4...]), from: 1, group: Distress.group))
        XCTAssertEqual(call.type, .carrying)
        XCTAssertEqual(call.armies, 3)
    }

    func testTheCallNamesWhatIsUnderThePointer() throws {
        offersRCDistress = true
        keymap.execute(.controlTKey, location: CGPoint(x: 29000, y: 30500))
        let packet = try XCTUnwrap(sender.lastSentData)
        let call = try XCTUnwrap(Distress.decode(clientMessage: Array(packet[4...]), from: 1, group: Distress.group))
        XCTAssertEqual(call.type, .take)
        XCTAssertEqual(call.targetPlanet, 1)     // Rome, under the pointer
        XCTAssertEqual(call.nearestPlanet, 0)    // Earth, nearest my ship
        XCTAssertEqual(call.targetEnemy, 3)
        XCTAssertEqual(call.targetPlayer, 3)
    }

    /// Other tests share Universe.universe. A planet and an enemy they left
    /// right under the pointer must not change what the call names (SSS-246).
    func testTheCall_IgnoresWhatEarlierTestsLeftBehind() throws {
        universe.planets[5].update(name: "Leftover", positionX: 29000, positionY: 30500)
        universe.updatePlayer(playerId: 7, shipType: ShipType.destroyer.rawValue, team: Team.roman.rawValue)
        universe.updatePlayer(playerId: 7, directionNetrek: 0, speed: 0, positionX: 29000, positionY: 30500)
        universe.players[7].update(sp_pstatus: 2)
        drainMainQueue()
        setUpGame()

        offersRCDistress = true
        keymap.execute(.controlTKey, location: CGPoint(x: 29000, y: 30500))
        let packet = try XCTUnwrap(sender.lastSentData)
        let call = try XCTUnwrap(Distress.decode(clientMessage: Array(packet[4...]), from: 1, group: Distress.group))
        XCTAssertEqual(call.targetPlanet, 1)
        XCTAssertEqual(call.targetEnemy, 3)
    }

    func testNoCall_OutsideAGame() {
        state.gameState = .loginAccepted
        keymap.execute(.EKey, location: nil)
        XCTAssertFalse(sender.didSendData)
    }

    func testNoCall_WhilePaused() {
        state.isPaused = true
        keymap.execute(.EKey, location: nil)
        XCTAssertFalse(sender.didSendData)
    }

    // MARK: - Choosing what a call is about

    func testTargets_ComeFromThePointer_NearestFromMyShip() {
        let me = DistressTargets.Ship(slot: 1, team: .federation, x: 0, y: 0)
        let ships = [
            DistressTargets.Ship(slot: 2, team: .federation, x: 1000, y: 0),
            DistressTargets.Ship(slot: 3, team: .roman, x: 9000, y: 9000),
            DistressTargets.Ship(slot: 4, team: .roman, x: 2000, y: 0),
        ]
        let planets = [DistressTargets.Place(id: 0, x: 500, y: 500), DistressTargets.Place(id: 7, x: 9500, y: 9500)]
        let targets = DistressTargets.pick(me: me, pointer: CGPoint(x: 9000, y: 9100), ships: ships, planets: planets)
        XCTAssertEqual(targets.nearestPlanet, 0)
        XCTAssertEqual(targets.targetPlanet, 7)
        XCTAssertEqual(targets.nearestEnemy, 4)
        XCTAssertEqual(targets.targetEnemy, 3)
        XCTAssertEqual(targets.nearestFriend, 2)
        XCTAssertEqual(targets.targetFriend, 2)
        XCTAssertEqual(targets.nearestPlayer, 2)
        XCTAssertEqual(targets.targetPlayer, 3)
    }

    func testTargets_WithNoOneAround_AreNone() {
        let me = DistressTargets.Ship(slot: 1, team: .federation, x: 0, y: 0)
        let targets = DistressTargets.pick(me: me, pointer: .zero, ships: [], planets: [])
        XCTAssertNil(targets.targetEnemy)
        XCTAssertNil(targets.nearestFriend)
        XCTAssertEqual(targets.targetPlanet, 0)
    }

    // MARK: - Keyboard Controls

    func testKeyboardControls_NamesControlKeys() {
        let rows = KeyboardControlsList.groups(keymap: keymap.keymap).flatMap(\.rows)
        let taking = rows.first { $0.action == KeyboardControlsList.name(for: .distressTaking) }
        XCTAssertEqual(taking?.input, "Control-Shift-T or Control-T")
        let help = rows.first { $0.action == KeyboardControlsList.name(for: .distressHelp) }
        XCTAssertEqual(help?.input, "Shift-E")
    }

    func testKeyboardControls_ListsCallsInTheirOwnGroup() {
        let group = KeyboardControlsList.groups(keymap: keymap.keymap).first { $0.kind == .distressCalls }
        XCTAssertEqual(group?.kind.title, "Distress calls")
        XCTAssertEqual(group?.rows.count, 25)
    }

    func testKeyboardControls_StillListTheGameLists() {
        // L, P and U (SSS-350, SSS-351) sit under Other, beside the calls.
        let other = KeyboardControlsList.groups(keymap: keymap.keymap).first { $0.kind == .other }
        let inputs = Set(other?.rows.map(\.input) ?? [])
        XCTAssertTrue(inputs.isSuperset(of: ["Shift-L", "Shift-P", "Shift-U"]), "\(inputs)")
    }
}
