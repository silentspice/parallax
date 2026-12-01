//
//  LeftTriggerChordTests.swift
//  ParallaxCoreTests
//
//  The macOS/iPadOS controller mapping chords the left trigger like tvOS:
//  LT+Y = Orbit, LT+shoulders = Speed 0 / Max. LT alone still detonates
//  enemy torps, on release.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class LeftTriggerChordTests: XCTestCase {

    func testButtonsWithoutTrigger_ActNormally() {
        var chord = LeftTriggerChord()
        XCTAssertNil(chord.buttonPressed(.y))
        XCTAssertNil(chord.buttonPressed(.leftShoulder))
        XCTAssertNil(chord.buttonPressed(.rightShoulder))
    }

    func testHeldTrigger_MapsChordsToTvOSCommands() {
        var chord = LeftTriggerChord()
        _ = chord.triggerChanged(pressed: true)
        XCTAssertEqual(chord.buttonPressed(.y), .orbit)
        XCTAssertEqual(chord.buttonPressed(.leftShoulder), .speedZero)
        XCTAssertEqual(chord.buttonPressed(.rightShoulder), .speedMax)
    }

    func testHeldTrigger_DpadBeamsAndBombsLikeTvOS() {
        var chord = LeftTriggerChord()
        _ = chord.triggerChanged(pressed: true)
        XCTAssertEqual(chord.buttonPressed(.dpadUp), .beamUp)
        XCTAssertEqual(chord.buttonPressed(.dpadDown), .beamDown)
        XCTAssertEqual(chord.buttonPressed(.dpadLeft), .bomb)
        XCTAssertEqual(chord.buttonPressed(.dpadRight), .detOwn)
        XCTAssertNil(chord.triggerChanged(pressed: false), "a D-pad chord is not a lone tap")
    }

    func testDpadWithoutTrigger_StillSteers() {
        var chord = LeftTriggerChord()
        XCTAssertNil(chord.buttonPressed(.dpadUp))
        XCTAssertNil(chord.buttonPressed(.dpadLeft))
    }

    func testLoneTap_DetonatesOnRelease_NotOnPress() {
        var chord = LeftTriggerChord()
        XCTAssertNil(chord.triggerChanged(pressed: true))
        XCTAssertEqual(chord.triggerChanged(pressed: false), .detEnemy)
    }

    func testChordedHold_DoesNotDetonateOnRelease() {
        var chord = LeftTriggerChord()
        _ = chord.triggerChanged(pressed: true)
        _ = chord.buttonPressed(.y)
        XCTAssertNil(chord.triggerChanged(pressed: false))
    }

    func testNextTap_DetonatesAgainAfterAChord() {
        var chord = LeftTriggerChord()
        _ = chord.triggerChanged(pressed: true)
        _ = chord.buttonPressed(.rightShoulder)
        _ = chord.triggerChanged(pressed: false)
        _ = chord.triggerChanged(pressed: true)
        XCTAssertEqual(chord.triggerChanged(pressed: false), .detEnemy)
    }

    func testReleaseWithoutPress_DoesNothing() {
        var chord = LeftTriggerChord()
        XCTAssertNil(chord.triggerChanged(pressed: false))
    }

    func testReset_DropsAHeldTrigger() {
        var chord = LeftTriggerChord()
        _ = chord.triggerChanged(pressed: true)
        chord.reset()
        XCTAssertNil(chord.buttonPressed(.y))
        XCTAssertNil(chord.triggerChanged(pressed: false))
    }

    func testStandardControllerGuide_ListsOrbitAndSpeedChords() {
        let essentials = ControlsGuide.essentials(for: .controller(.standard), keymap: [:])
        XCTAssertTrue(essentials.contains { $0.action == "Orbit a planet" && $0.input == "Hold LT, press Y" })
        let more = ControlsGuide.more(for: .controller(.standard), keymap: [:])
        XCTAssertTrue(more.contains { $0.action == "Stop, or full speed" })
    }

    func testStandardController_NamesBeamAndBomb() {
        let scheme = ControlScheme.controller(.standard)
        XCTAssertEqual(ControlsGuide.hint(.bomb, scheme: scheme, keymap: [:])?.input, "Hold LT, D-pad left")
        XCTAssertEqual(ControlsGuide.hint(.beamUp, scheme: scheme, keymap: [:])?.input, "Hold LT, D-pad up")
        XCTAssertEqual(ControlsGuide.hint(.beamDown, scheme: scheme, keymap: [:])?.input, "Hold LT, D-pad down")
        let more = ControlsGuide.more(for: scheme, keymap: [:])
        XCTAssertTrue(more.contains { $0.action == "Beam armies up or down" })
        XCTAssertTrue(more.contains { $0.action == "Detonate your own torpedoes" })
    }

    // MARK: - The same chords as Apple TV (SSS-21)

    func testHeldTrigger_FaceButtonsMatchTvOS() {
        var chord = LeftTriggerChord()
        _ = chord.triggerChanged(pressed: true)
        XCTAssertEqual(chord.buttonPressed(.a), .firePlasma)
        XCTAssertEqual(chord.buttonPressed(.b), .detEnemy)
        XCTAssertEqual(chord.buttonPressed(.x), .repair)
        XCTAssertEqual(chord.buttonPressed(.y), .orbit)
        XCTAssertNil(chord.triggerChanged(pressed: false), "a chord is not a lone tap")
    }

    func testFaceButtonsWithoutTrigger_ActNormally() {
        var chord = LeftTriggerChord()
        XCTAssertNil(chord.buttonPressed(.a))
        XCTAssertNil(chord.buttonPressed(.b))
        XCTAssertNil(chord.buttonPressed(.x))
    }

    func testEveryChordNeedingAim_IsPlasma() {
        for button in ChordButton.allCases {
            XCTAssertEqual(LeftTriggerChord.needsAim(button), button == .a, "\(button)")
        }
    }
}
