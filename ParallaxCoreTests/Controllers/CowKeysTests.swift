//
//  CowKeysTests.swift
//  ParallaxCoreTests
//
//  The Mac's default keys act like the COW client's (SSS-342), so a
//  Netrek veteran's fingers work. COW: input.c and interface.c.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class CowKeysTests: XCTestCase {

    private var keymap: KeymapController!
    private var sender: MockNetworkSender!
    private var state: MockGameStateProvider!
    /// This test's own defaults: the test hosts run side by side (SSS-246).
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        sender = MockNetworkSender()
        state = MockGameStateProvider(gameState: .gameActive)
        defaults = makeScratchDefaults()
        keymap = KeymapController(defaults: defaults)
        keymap.setDefaults()
        keymap.networkSender = sender
        keymap.gameStateProvider = state
        setMyFlags(0)
    }

    override func tearDown() {
        setMyFlags(0)
        keymap = nil
        sender = nil
        state = nil
        defaults = nil
        super.tearDown()
    }

    /// Sets the flags the server reports for my ship.
    private func setMyFlags(_ flags: UInt32) {
        let universe = Universe.universe
        universe.players[universe.me].updateMe(
            myPlayerId: universe.me, hostile: 0, war: 0, armies: 0, tractor: 0, flags: flags,
            damage: 0, shieldStrength: 100, fuel: 10000, engineTemp: 0, weaponsTemp: 0, whyDead: 0, whoDead: 0)
    }

    // MARK: - Default keys

    func testCurlyBrackets_LeftCloaksRightUncloaks() {
        XCTAssertEqual(keymap.keymap[.leftCurly], .cloakUp)
        XCTAssertEqual(keymap.keymap[.rightCurly], .cloakDown)
    }

    func testOrbitBombAndRepairKeys_OnlySwitchOn() {
        XCTAssertEqual(keymap.keymap[.oKey], .orbitOn)
        XCTAssertEqual(keymap.keymap[.bKey], .bombOn)
        XCTAssertEqual(keymap.keymap[.RKey], .repairOn)
    }

    func testU_TogglesShields() {
        XCTAssertEqual(keymap.keymap[.uKey], .toggleShields)
    }

    func testShiftTAndY_TurnABeamOnOrBothOff() {
        XCTAssertEqual(keymap.keymap[.TKey], .tractorOrBeamsOff)
        XCTAssertEqual(keymap.keymap[.yKey], .pressorOrBeamsOff)
    }

    func testSemicolon_LocksOntoAPlanetOrStarbase() {
        XCTAssertEqual(keymap.keymap[.semicolon], .lockStarbasePlanet)
    }

    func testLeftParen_SetsSpeedTen() {
        XCTAssertEqual(keymap.keymap[.leftParenKey], .speedTen)
        XCTAssertEqual(keymap.keymap[.rightParenKey], .speedTen)
    }

    // MARK: - Characters to keys

    func testCharacters_FindTheirKeys() {
        XCTAssertEqual(Control.forKey("("), .leftParenKey)
        XCTAssertEqual(Control.forKey(")"), .rightParenKey)
        XCTAssertEqual(Control.forKey(";"), .semicolon)
        XCTAssertEqual(Control.forKey("{"), .leftCurly)
        XCTAssertEqual(Control.forKey("o"), .oKey)
        XCTAssertEqual(Control.forKey("O"), .OKey)
        XCTAssertEqual(Control.forKey(" "), .spacebarKey)
        XCTAssertEqual(Control.forKey("*"), .asteriskKey)
        XCTAssertNil(Control.forKey("~"))
    }

    func testEveryKeyHasACharacter() {
        // Control keys come from a key press with Control held (SSS-348).
        for control in Control.allCases where control.rawValue.hasSuffix(" key")
            && !control.rawValue.hasPrefix("Control-") {
            let name = String(control.rawValue.dropLast(4))
            let character: Character = name == "spacebar" ? " " : name.first!
            XCTAssertEqual(Control.forKey(character), control, "\(control) should be reachable from the keyboard")
        }
    }

    // MARK: - On only

    func testOrbitOn_WhileOrbiting_StaysInOrbit() {
        setMyFlags(PlayerStatus.orbit.rawValue)
        keymap.execute(.orbitOn, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpOrbit(state: true)])
    }

    func testOrbitKey_TwiceOnApproach_AsksForOrbitBothTimes() {
        keymap.execute(.oKey, location: nil)
        setMyFlags(PlayerStatus.orbit.rawValue)
        keymap.execute(.oKey, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpOrbit(state: true), MakePacket.cpOrbit(state: true)])
    }

    func testBombOn_StartsBombing() {
        keymap.execute(.bombOn, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpBomb(state: true)])
    }

    func testBombOn_WhileBombing_KeepsBombing() {
        setMyFlags(PlayerStatus.bomb.rawValue)
        keymap.execute(.bombOn, location: nil)
        XCTAssertFalse(sender.sentData.contains(MakePacket.cpBomb(state: false)))
    }

    func testRepairOn_WhileRepairing_KeepsRepairing() {
        setMyFlags(PlayerStatus.repair.rawValue)
        keymap.execute(.repairOn, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpRepair(state: true)])
    }

    func testRepairOn_GameNotActive_DoesNotSend() {
        state.transition(to: .loginAccepted)
        keymap.execute(.repairOn, location: nil)
        XCTAssertTrue(sender.sentData.isEmpty)
    }

    // The controller and the iPad still toggle.
    func testOrbitToggle_WhileOrbiting_StillBreaksOrbit() {
        setMyFlags(PlayerStatus.orbit.rawValue)
        keymap.execute(.orbit, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpOrbit(state: false)])
    }

    func testBombToggle_WhileBombing_StillStops() {
        setMyFlags(PlayerStatus.bomb.rawValue)
        keymap.execute(.bomb, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpBomb(state: false)])
    }

    func testRepairToggle_WhileRepairing_StillStops() {
        setMyFlags(PlayerStatus.repair.rawValue)
        keymap.execute(.repair, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpRepair(state: false)])
    }

    // MARK: - T and y

    private func placeTarget() -> (id: Int, at: CGPoint) {
        let universe = Universe.universe
        let id = universe.me == 7 ? 8 : 7
        universe.players[id].update(directionNetrek: 0, speed: 0, positionX: 12345, positionY: 23456)
        // The position lands on the main queue, which a busy test host can
        // hold up for over a second (SSS-246).
        let moved = expectation(description: "position set")
        DispatchQueue.main.async { moved.fulfill() }
        wait(for: [moved], timeout: 10)
        return (id, CGPoint(x: 12345, y: 23456))
    }

    func testShiftT_WithNoBeamOn_TractorsTheShipUnderThePointer() {
        let target = placeTarget()
        keymap.execute(.tractorOrBeamsOff, location: target.at)
        XCTAssertEqual(sender.sentData, [MakePacket.cpTractor(on: true, playerID: UInt8(target.id))])
    }

    func testY_WithNoBeamOn_PressorsTheShipUnderThePointer() {
        let target = placeTarget()
        keymap.execute(.pressorOrBeamsOff, location: target.at)
        XCTAssertEqual(sender.sentData, [MakePacket.cpPressor(on: true, playerID: UInt8(target.id))])
    }

    func testShiftT_WithThePressorOn_TurnsBeamsOff() {
        let target = placeTarget()
        setMyFlags(PlayerStatus.pressor.rawValue)
        keymap.execute(.tractorOrBeamsOff, location: target.at)
        XCTAssertFalse(sender.sentData.isEmpty)
        XCTAssertFalse(sender.sentData.contains(MakePacket.cpTractor(on: true, playerID: UInt8(target.id))))
        XCTAssertTrue(sender.sentData.contains(MakePacket.cpTractor(on: false, playerID: 0)))
    }

    func testY_WithTheTractorOn_TurnsBeamsOff() {
        let target = placeTarget()
        setMyFlags(PlayerStatus.tractor.rawValue)
        keymap.execute(.pressorOrBeamsOff, location: target.at)
        XCTAssertFalse(sender.sentData.contains(MakePacket.cpPressor(on: true, playerID: UInt8(target.id))))
        XCTAssertTrue(sender.sentData.contains(MakePacket.cpPressor(on: false, playerID: 0)))
    }

    // MARK: - Help lists the new keys

    private func listed(_ action: String) -> String? {
        KeyboardControlsList.groups(keymap: keymap.keymap).flatMap(\.rows).first { $0.action == action }?.input
    }

    func testHelp_ListsTheCowKeys() {
        XCTAssertEqual(listed("Orbit a planet"), "o")
        XCTAssertEqual(listed("Bomb a planet"), "b")
        XCTAssertEqual(listed("Repair"), "Shift-R")
        XCTAssertEqual(listed("Cloak on"), "{")
        XCTAssertEqual(listed("Cloak off"), "}")
        XCTAssertEqual(listed("Shields up or down"), "s or u")
        XCTAssertEqual(listed("Lock onto a planet or starbase near the pointer"), ";")
        XCTAssertEqual(listed("Speed 10"), "( or )")
        XCTAssertEqual(listed("Tractor the ship under the pointer, or turn beams off"), "Shift-T")
        XCTAssertEqual(listed("Pressor the ship under the pointer, or turn beams off"), "y")
    }

    func testControlsScreen_FindsTheOnKeys() {
        let inputs = [ControlAction.orbit, .bomb].map {
            ControlsGuide.hint($0, scheme: .keyboardAndMouse, keymap: keymap.keymap)?.input
        }
        XCTAssertEqual(inputs, ["o", "b"])
    }

    // MARK: - Q and q (SSS-343)

    func testShiftQ_SelfDestructs_AndqQuitsFast() {
        XCTAssertEqual(keymap.keymap[.QKey], .selfDestruct)
        XCTAssertEqual(keymap.keymap[.qKey], .quitGame)
    }

    // Shift-Q (SSS-386): a classic server never gives a ship back after a
    // self destruct, so the ship goes first and then the player leaves.
    func testSelfDestruct_AsksTheServer_AndStaysWhileTheShipFlies() {
        var left = 0
        keymap.onQuit = { left += 1 }
        keymap.execute(.selfDestruct, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpQuit()])
        keymap.shipTick(status: .alive, selfDestructing: true)
        keymap.shipTick(status: .explode, selfDestructing: false)
        XCTAssertEqual(left, 0)
    }

    func testSelfDestruct_LeavesOnceTheShipIsGone() {
        var left = 0
        keymap.onQuit = { left += 1 }
        keymap.execute(.selfDestruct, location: nil)
        keymap.shipTick(status: .alive, selfDestructing: true)
        keymap.shipTick(status: .explode, selfDestructing: false)
        keymap.shipTick(status: .outfit, selfDestructing: false)
        keymap.shipTick(status: .outfit, selfDestructing: false)
        XCTAssertEqual(left, 1)
    }

    func testSelfDestructCancelled_AnOrdinaryDeathLaterStays() {
        var left = 0
        keymap.onQuit = { left += 1 }
        keymap.execute(.selfDestruct, location: nil)
        keymap.shipTick(status: .alive, selfDestructing: true)
        keymap.shipTick(status: .alive, selfDestructing: false)
        keymap.shipTick(status: .explode, selfDestructing: false)
        keymap.shipTick(status: .outfit, selfDestructing: false)
        XCTAssertEqual(left, 0)
    }

    func testSelfDestruct_OutsideAGame_SendsNothing() {
        state.transition(to: .loginAccepted)
        var left = 0
        keymap.onQuit = { left += 1 }
        keymap.execute(.selfDestruct, location: nil)
        keymap.shipTick(status: .outfit, selfDestructing: false)
        XCTAssertFalse(sender.didSendData)
        XCTAssertEqual(left, 0)
    }

    func testSelfDestructName_SaysItLeaves() {
        XCTAssertEqual(Command.selfDestruct.rawValue, "Self destruct, then leave the server")
    }

    func testOldSavedSelfDestructName_StillLoads() {
        let key = Control.xKey.rawValue
        defaults.set("Self destruct and stay on the server", forKey: key)
        keymap.loadSavedKeymaps()
        XCTAssertEqual(keymap.keymap[.xKey], .selfDestruct)
    }

    func testFastQuit_AsksTheServer_AndLeaves() {
        var left = 0
        keymap.onQuit = { left += 1 }
        keymap.execute(.qKey, location: nil)
        XCTAssertEqual(sender.sentData, [MakePacket.cpQuit()])
        XCTAssertEqual(left, 1)
    }

    func testOldSavedQuitName_StillLoads() {
        let key = Control.zKey.rawValue
        defaults.set("Self destruct and quit game", forKey: key)
        keymap.loadSavedKeymaps()
        XCTAssertEqual(keymap.keymap[.zKey], .quitGame)
    }

    func testHelp_ListsBothQuits() {
        XCTAssertEqual(listed("Self destruct, then leave once the ship is gone"), "Shift-Q")
        XCTAssertEqual(listed("Self destruct and leave"), "q")
    }

    // MARK: - Option-click fires the laser (SSS-346)

    func testOptionClick_FiresTheLaser() {
        XCTAssertEqual(keymap.keymap[.optionLeftMouse], .fireLaser)
        XCTAssertEqual(keymap.keymap[.otherMouse], .fireLaser, "the middle button still does")
    }

    func testClicks_FindTheirControls() {
        XCTAssertEqual(Control.forMouseDown(.left, option: false, control: false), .leftMouse)
        XCTAssertEqual(Control.forMouseDown(.left, option: true, control: false), .optionLeftMouse)
        XCTAssertEqual(Control.forMouseDown(.right, option: false, control: false), .rightMouse)
        XCTAssertEqual(Control.forMouseDown(.right, option: true, control: false), .rightMouse)
        XCTAssertEqual(Control.forMouseDown(.other, option: false, control: false), .otherMouse)
        XCTAssertEqual(Control.forMouseDown(.other, option: true, control: false), .otherMouse)
    }

    // Control-click is the Mac's right-click, so it steers.
    func testControlClick_Steers() {
        XCTAssertEqual(Control.forMouseDown(.left, option: false, control: true), .rightMouse)
        XCTAssertEqual(Control.forMouseDown(.left, option: true, control: true), .rightMouse)
    }

    func testOptionClick_FiresOnce_NotAStreamWhenDragged() {
        XCTAssertEqual(Control.forMouseDrag(.left, option: false), .leftMouse)
        XCTAssertNil(Control.forMouseDrag(.left, option: true))
        XCTAssertEqual(Control.forMouseDrag(.right, option: false), .leftMouse)
    }

    // MARK: - I and h (SSS-356)

    func testShiftI_ShowsExtendedInfo_AndhOpensKeyboardControls() {
        XCTAssertEqual(keymap.keymap[.IKey], .extendedInformation)
        XCTAssertEqual(keymap.keymap[.hKey], .keyboardControls)
        XCTAssertEqual(keymap.keymap[.iKey], .information, "i keeps the short pop-up")
    }

    func testh_AsksForKeyboardControls() {
        let asked = expectation(forNotification: .keyboardControlsRequested, object: nil)
        keymap.execute(.hKey, location: nil)
        wait(for: [asked], timeout: 2)
    }

    func testh_WorksWhilePaused() {
        state.isPaused = true
        let asked = expectation(forNotification: .keyboardControlsRequested, object: nil)
        keymap.execute(.hKey, location: nil)
        wait(for: [asked], timeout: 2)
    }

    func testHelp_ListsIAndh() {
        XCTAssertEqual(listed("Full information on the ship under the pointer"), "Shift-I")
        XCTAssertEqual(listed("Show this list of keys"), "h")
    }

    func testHelp_ListsOptionClick() {
        XCTAssertEqual(listed("Fire the laser toward the pointer"), "Middle-click, Option-click or p")
    }
}
