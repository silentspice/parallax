//
//  KeyboardControlsListTests.swift
//  ParallaxCoreTests
//
//  Help > Keyboard Controls lists the keymap in use now, grouped by what
//  the commands do (SSS-312).
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class KeyboardControlsListTests: XCTestCase {

    private func defaultKeymap() -> [Control: Command] {
        let controller = KeymapController(defaults: makeScratchDefaults())
        controller.setDefaults()
        return controller.keymap
    }

    private func row(_ action: String, in groups: [KeyboardControlsGroup]) -> KeyboardControlsRow? {
        groups.flatMap(\.rows).first { $0.action == action }
    }

    private func group(_ kind: KeyboardControlsGroup.Kind, in groups: [KeyboardControlsGroup]) -> KeyboardControlsGroup? {
        groups.first { $0.kind == kind }
    }

    func testGroupsAreInReadingOrderAndNeverEmpty() {
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        XCTAssertEqual(groups.map(\.kind), [.flying, .weapons, .shieldsAndRepair, .lockingAndTractors, .planetsAndArmies, .other,
                                         .distressCalls, .game])
        XCTAssertTrue(groups.allSatisfy { !$0.rows.isEmpty })
    }

    func testEmptyGroupsAreLeftOut() {
        let groups = KeyboardControlsList.groups(keymap: [.tKey: .fireTorpedo])
        XCTAssertEqual(groups.map(\.kind), [.weapons, .game])
    }

    func testDefaultKeysAndMouseButtonsAreListed() {
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        XCTAssertEqual(row("Fire a torpedo toward the pointer", in: groups)?.input, "Left-click or t")
        XCTAssertEqual(row("Steer toward the pointer", in: groups)?.input, "Right-click or k")
        XCTAssertEqual(row("Fire the laser toward the pointer", in: groups)?.input.hasPrefix("Middle-click"), true)
    }

    func testCommandsAreSortedIntoGroups() {
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        XCTAssertNotNil(group(.weapons, in: groups)?.rows.first { $0.action == "Fire plasma" })
        XCTAssertNotNil(group(.shieldsAndRepair, in: groups)?.rows.first { $0.action == "Shields up or down" })
        XCTAssertNotNil(group(.planetsAndArmies, in: groups)?.rows.first { $0.action == "Orbit a planet" })
        XCTAssertNotNil(group(.lockingAndTractors, in: groups)?.rows.first { $0.action == "Lock onto what is under the pointer" })
        XCTAssertNotNil(group(.flying, in: groups)?.rows.first { $0.action == "Speed 10" })
    }

    func testKeysWithNoCommandAreLeftOut() {
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        XCTAssertNil(row("Nothing", in: groups))
        XCTAssertFalse(groups.flatMap(\.rows).contains { $0.input.contains("Space") })
    }

    func testChangedKeyShowsInTheList() {
        var keymap = defaultKeymap()
        keymap[.tKey] = Command.nothing
        keymap[.zKey] = .fireTorpedo
        let groups = KeyboardControlsList.groups(keymap: keymap)
        XCTAssertEqual(row("Fire a torpedo toward the pointer", in: groups)?.input, "Left-click or z")
    }

    func testNamesComeFromTheControlsGuide() {
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        XCTAssertEqual(row("Allow docking", in: groups)?.input, "e")
        XCTAssertNotNil(row("Beams off", in: groups))
        XCTAssertNotNil(row("Send in a practice robot", in: groups))
        XCTAssertNotNil(row("Slower", in: groups))
        XCTAssertNotNil(row("Faster", in: groups))
    }

    func testNoRawInternalNamesShow() {
        let actions = KeyboardControlsList.groups(keymap: defaultKeymap()).flatMap(\.rows).map(\.action)
        XCTAssertFalse(actions.contains { $0.contains("unused") || $0.contains("Toggle") || $0.contains("Decrease") })
    }

    func testCommandsThatDoNothingAreLeftOut() {
        XCTAssertEqual(KeyboardControlsList.doNothing, [.nothing])
    }

    func testRefitWorksNow_AndIsListedWithPlanetsAndArmies() {
        // SSS-288: r opens the ship picker at the home planet.
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        let refit = group(.planetsAndArmies, in: groups)?.rows.first { $0.action == "Change ship (orbit your home planet)" }
        XCTAssertEqual(refit?.input, "r")
        XCTAssertEqual(KeyboardControlsList.name(for: .refit), "Change ship (orbit your home planet)")
    }

    func testEveryCommandIsInExactlyOneGroup() {
        let kinds = KeyboardControlsGroup.Kind.allCases.filter { $0 != .game }
        for command in Command.allCases {
            let owners = kinds.filter { $0.commands.contains(command) }
            if command == .nothing || KeyboardControlsList.doNothing.contains(command) {
                XCTAssertTrue(owners.isEmpty, "\(command) should be left out")
            } else {
                XCTAssertEqual(owners.count, 1, "\(command) should be in exactly one group")
            }
        }
    }

    func testUnchangedNumberKeysCollapseToOneRow() {
        let groups = KeyboardControlsList.groups(keymap: defaultKeymap())
        XCTAssertEqual(row("Speed 0 to 9", in: groups)?.input, "0 to 9")
        XCTAssertNil(row("Speed 5", in: groups))
    }

    func testChangedNumberKeyListsSpeedsOneByOne() {
        var keymap = defaultKeymap()
        keymap[.fiveKey] = Command.nothing
        keymap[.zKey] = .speedFive
        let groups = KeyboardControlsList.groups(keymap: keymap)
        XCTAssertNil(row("Speed 0 to 9", in: groups))
        XCTAssertEqual(row("Speed 5", in: groups)?.input, "z")
        XCTAssertEqual(row("Speed 4", in: groups)?.input, "4")
    }

    func testGameGroupHasTheMenuShortcuts() {
        let game = group(.game, in: KeyboardControlsList.groups(keymap: defaultKeymap()))
        XCTAssertEqual(game?.rows.first { $0.action.hasPrefix("Pause") }?.input, "Escape or Command-P")
        XCTAssertEqual(game?.rows.first { $0.action.hasPrefix("How To Play") }?.input, "Command-?")
    }
}
