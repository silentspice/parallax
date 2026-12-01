//
//  BriefingControlsRuleTests.swift
//  ParallaxCoreTests
//
//  The rules behind a briefing's controls list (SSS-276), on made-up missions (SSS-401): a tutorial
//  mission's briefing names its own controls, every control has a name in every scheme, and the
//  keyboard shows the classic keys. The real briefings are checked in ParallaxMissions/AppTests.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class BriefingControlsRuleTests: XCTestCase {

    private func defaultKeymap() -> [Control: Command] {
        let keymap = KeymapController(defaults: makeScratchDefaults())
        keymap.setDefaults()
        return keymap.keymap
    }

    func testOnTheKeyboard_TheClassicKeys() {
        let keymap = defaultKeymap()
        let inputs = [ControlAction.bomb, .beamUp, .beamDown, .plasma].map {
            ControlsGuide.hint($0, scheme: .keyboardAndMouse, keymap: keymap)?.input
        }
        XCTAssertEqual(inputs, ["b", "z", "x", "f"])
    }

    func testTutorialMissions_KeepTheirOwnControls() {
        var tutorial = MissionFixtures.basicMission(id: "tut-one")
        tutorial.tutorialSteps = [MissionFixtures.tutorialStep]
        tutorial.missionControls = [.plasma]
        XCTAssertEqual(Array(tutorial.briefingControls.prefix(tutorial.tutorialControls.count)), tutorial.tutorialControls)
        XCTAssertEqual(tutorial.briefingControls.filter { !tutorial.tutorialControls.contains($0) }, [.plasma])
    }

    func testEveryControl_HasANameInEveryScheme() {
        for control in ControlAction.allCases {
            for scheme in [ControlScheme.keyboardAndMouse, .controller(.onScreen), .controller(.standard), .controller(.tv)] {
                XCTAssertNotNil(ControlsGuide.hint(control, scheme: scheme, keymap: defaultKeymap()), "\(control) \(scheme)")
            }
        }
    }
}
