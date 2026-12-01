//
//  ControlsGuideTests.swift
//  ParallaxCoreTests
//
//  Tutorial opens a Controls screen for the input the player is using.
//  The keyboard list is read from the keymap, so it can never disagree
//  with the keys that actually work.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class ControlsGuideTests: XCTestCase {

    private func defaultKeymap() -> [Control: Command] {
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.setDefaults()
        return keymap.keymap
    }

    private func input(for action: String, in hints: [ControlHint]) -> String? {
        hints.first { $0.action == action }?.input
    }

    // MARK: - Which controls to show

    func testAControllerInUse_IsShownOnEveryPlatform() {
        for platform in ControlsPlatform.allCases {
            XCTAssertEqual(ControlsGuide.scheme(platform: platform, controllerConnected: true,
                                                lastInputWasController: true),
                           .controller(platform == .tv ? .tv : .standard))
        }
    }

    func testWithoutAController_MacShowsKeyboard_iPadShowsOnScreenControls() {
        XCTAssertEqual(ControlsGuide.scheme(platform: .mac, controllerConnected: false, lastInputWasController: false),
                       .keyboardAndMouse)
        XCTAssertEqual(ControlsGuide.scheme(platform: .iPad, controllerConnected: false, lastInputWasController: false),
                       .controller(.onScreen))
        XCTAssertEqual(ControlsGuide.scheme(platform: .tv, controllerConnected: false, lastInputWasController: false),
                       .controller(.tv))
    }

    /// Darrell Root played the tutorial with the mouse on a Mac that had a
    /// controller paired, and was told to use the "right stick" (SSS-259).
    func testMac_APairedControllerNobodyUses_StillShowsTheMouse() {
        XCTAssertEqual(ControlsGuide.scheme(platform: .mac, controllerConnected: true, lastInputWasController: false),
                       .keyboardAndMouse)
    }

    func testMac_AfterAClickOrKey_TheMouseIsShownAgain() {
        // The controller was in use, then the player clicked: noteInput(fromController: false).
        XCTAssertEqual(ControlsGuide.scheme(platform: .mac, controllerConnected: true, lastInputWasController: false),
                       .keyboardAndMouse)
        XCTAssertEqual(ControlsGuide.scheme(platform: .mac, controllerConnected: true, lastInputWasController: true),
                       .controller(.standard))
    }

    /// The iPad has no mouse hints to fall back to, so a connected controller
    /// still decides there, used or not.
    func testiPad_AConnectedControllerIsShownBeforeItIsUsed() {
        XCTAssertEqual(ControlsGuide.scheme(platform: .iPad, controllerConnected: true, lastInputWasController: false),
                       .controller(.standard))
    }

    func testStickDrift_IsNotControllerUse() {
        XCTAssertFalse(GameControllerManager.isDeliberate(stickX: 0.1, y: -0.2))
        XCTAssertTrue(GameControllerManager.isDeliberate(stickX: 0, y: 0.8))
        XCTAssertTrue(GameControllerManager.isDeliberate(stickX: -0.6, y: 0))
    }

    // MARK: - Keyboard, from the keymap

    func testKeyboardEssentials_ComeFromTheDefaultKeymap() {
        let hints = ControlsGuide.essentials(for: .keyboardAndMouse, keymap: defaultKeymap())

        XCTAssertEqual(input(for: "Set course toward the pointer", in: hints), "Right-click or k")
        XCTAssertEqual(input(for: "Fire a torpedo toward the pointer", in: hints), "Left-click or t")
        XCTAssertEqual(input(for: "Fire the laser toward the pointer", in: hints), "Middle-click, Option-click or p")
        XCTAssertEqual(input(for: "Set speed", in: hints), "0 to 9")
        XCTAssertEqual(input(for: "Shields up or down", in: hints), "s or u")
        XCTAssertEqual(input(for: "Orbit a planet", in: hints), "o")
        XCTAssertEqual(input(for: "Self destruct and leave", in: hints), "q")
    }

    // q blows the ship up on the way out; it used to be called "Leave
    // the game". Escape is the gentle way out, through the pause menu.
    func testKeyboardEssentials_NameShiftQHonestly_AndTeachEscape() {
        let hints = ControlsGuide.essentials(for: .keyboardAndMouse, keymap: defaultKeymap())

        XCTAssertNil(input(for: "Leave the game", in: hints))
        XCTAssertEqual(input(for: "Pause, or open the menu online", in: hints), "Escape")
    }

    func testControllers_TeachThePauseMenu() {
        XCTAssertEqual(input(for: "Pause, or open the menu online",
                             in: ControlsGuide.essentials(for: .controller(.standard), keymap: [:])), "Menu")
        XCTAssertEqual(input(for: "Pause, or open the menu online",
                             in: ControlsGuide.essentials(for: .controller(.onScreen), keymap: [:])), "Pause, top left")
    }

    func testARebindingShowsTheNewKey() {
        var keymap = defaultKeymap()
        keymap[.tKey] = .nothing
        keymap[.gKey] = .fireTorpedo

        let hints = ControlsGuide.essentials(for: .keyboardAndMouse, keymap: keymap)

        XCTAssertEqual(input(for: "Fire a torpedo toward the pointer", in: hints), "Left-click or g")
    }

    func testThreeInputs_ReadAsAList() {
        var keymap = defaultKeymap()
        keymap[.aKey] = .fireTorpedo

        let hints = ControlsGuide.essentials(for: .keyboardAndMouse, keymap: keymap)

        XCTAssertEqual(input(for: "Fire a torpedo toward the pointer", in: hints), "Left-click, a or t")
    }

    func testAnUnboundCommand_IsLeftOut() {
        var keymap = defaultKeymap()
        keymap[.oKey] = .nothing

        let hints = ControlsGuide.essentials(for: .keyboardAndMouse, keymap: keymap)

        XCTAssertNil(input(for: "Orbit a planet", in: hints))
    }

    // MARK: - Every scheme

    func testEveryScheme_HasEssentialsAndMore_WithNoBlankEntries() {
        let schemes: [ControlScheme] = [.keyboardAndMouse, .controller(.onScreen), .controller(.standard), .controller(.tv)]
        for scheme in schemes {
            let essentials = ControlsGuide.essentials(for: scheme, keymap: defaultKeymap())
            let more = ControlsGuide.more(for: scheme, keymap: defaultKeymap())
            XCTAssertGreaterThanOrEqual(essentials.count, 5, "\(scheme)")
            XCTAssertFalse(more.isEmpty, "\(scheme)")
            for hint in essentials + more {
                XCTAssertFalse(hint.input.isEmpty, "\(scheme) \(hint)")
                XCTAssertFalse(hint.action.isEmpty, "\(scheme) \(hint)")
            }
        }
    }

    func testOnScreenControls_NameTheSticksAndButtons() {
        let hints = ControlsGuide.essentials(for: .controller(.onScreen), keymap: [:])
        XCTAssertEqual(input(for: "Steer", in: hints), "Left stick")
        XCTAssertEqual(input(for: "Fire a torpedo", in: hints), "Torpedo button")
        XCTAssertEqual(input(for: "Leave the game", in: hints), "Leave, top left")
    }

    func testTVController_TeachesOrbitUpFront() {
        let hints = ControlsGuide.essentials(for: .controller(.tv), keymap: [:])
        XCTAssertEqual(input(for: "Orbit a planet", in: hints), "Hold LT, press Y")
    }
}

/// Tractor, pressor, lock, repair and the rest on every controller (SSS-21).
@MainActor
final class ControllerCommandHintTests: XCTestCase {

    private func defaultKeymap() -> [Control: Command] {
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.setDefaults()
        return keymap.keymap
    }

    private let controllers: [ControlScheme] = [.controller(.standard), .controller(.tv)]

    func testTractorBeamsOffAndLock_HaveANameInEveryScheme() {
        for scheme in [ControlScheme.keyboardAndMouse, .controller(.onScreen)] + controllers {
            for action in [ControlAction.tractor, .beamsOff, .lock, .plasma] {
                XCTAssertNotNil(ControlsGuide.hint(action, scheme: scheme, keymap: defaultKeymap()), "\(scheme) \(action)")
            }
        }
    }

    func testControllers_NameTheRingTheSameWay() {
        for scheme in controllers {
            XCTAssertEqual(ControlsGuide.hint(.tractor, scheme: scheme, keymap: [:])?.input, "Hold RT, right stick up")
            XCTAssertEqual(ControlsGuide.hint(.lock, scheme: scheme, keymap: [:])?.input, "Hold RT, right stick down")
            XCTAssertEqual(ControlsGuide.hint(.beamsOff, scheme: scheme, keymap: [:])?.input, "Hold RT, right stick left")
            XCTAssertEqual(ControlsGuide.hint(.plasma, scheme: scheme, keymap: [:])?.input, "Tap RT")
        }
    }

    func testTheHints_MatchTheRing() {
        XCTAssertEqual(RadialMenuCommand.tractorOn.directionName, "up")
        XCTAssertEqual(RadialMenuCommand.lockStarbasePlanet.directionName, "down")
        XCTAssertEqual(RadialMenuCommand.tractorPressorOff.directionName, "left")
        XCTAssertEqual(RadialMenuCommand.pressorOn.directionName, "right")
    }

    func testTheKeyboard_KeepsTheClassicKeys() {
        let keymap = defaultKeymap()
        XCTAssertEqual(ControlsGuide.hint(.tractor, scheme: .keyboardAndMouse, keymap: keymap)?.input, "_")
        XCTAssertEqual(ControlsGuide.hint(.beamsOff, scheme: .keyboardAndMouse, keymap: keymap)?.input, "$")
    }

    func testTheOnScreenControls_UseTheMoreMenu() {
        XCTAssertEqual(ControlsGuide.hint(.tractor, scheme: .controller(.onScreen), keymap: [:])?.input,
                       "More, then Tractor Beam, then tap it")
        XCTAssertEqual(ControlsGuide.hint(.beamsOff, scheme: .controller(.onScreen), keymap: [:])?.input,
                       "More, then Beams Off")
    }

    func testMoreControls_TeachRepairAndTheRing_OnEveryController() {
        for scheme in controllers {
            let more = ControlsGuide.more(for: scheme, keymap: [:])
            XCTAssertTrue(more.contains { $0.input == "Hold LT, press X" && $0.action == "Repair" }, "\(scheme)")
            XCTAssertTrue(more.contains { $0.input == "Hold LT, press A" && $0.action == "Fire plasma" }, "\(scheme)")
            XCTAssertTrue(more.contains { $0.input.hasPrefix("Hold RT") && $0.action.lowercased().contains("pressor") }, "\(scheme)")
            XCTAssertTrue(more.contains { $0.action.contains("Docking") || $0.action.contains("docking") }, "\(scheme)")
        }
    }

    func testNoHint_UsesAnEmDashOrSaysPhaser() {
        for scheme in [ControlScheme.keyboardAndMouse, .controller(.onScreen)] + controllers {
            let all = ControlsGuide.essentials(for: scheme, keymap: defaultKeymap())
                + ControlsGuide.more(for: scheme, keymap: defaultKeymap())
                + ControlAction.allCases.compactMap { ControlsGuide.hint($0, scheme: scheme, keymap: defaultKeymap()) }
            for hint in all {
                XCTAssertFalse(hint.input.contains("—") || hint.action.contains("—"), "\(hint)")
                XCTAssertFalse(hint.action.lowercased().contains("phaser"), "\(hint)")
            }
        }
    }
}
