//
//  OnScreenControlsTests.swift
//  ParallaxCoreTests
//
//  The iPad's in-game controls (SSS-216, SSS-215): the on-screen
//  controller shows only in a game with no real controller, planet actions
//  appear only when they would work, and targeted commands wait for a tap.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class OnScreenControlsTests: XCTestCase {

    // MARK: - The on-screen controller

    func testItShowsInAGame_WithoutARealController() {
        XCTAssertTrue(OnScreenController.shows(inGame: true, physicalControllerConnected: false))
    }

    func testARealController_OrAMenu_HidesIt() {
        XCTAssertFalse(OnScreenController.shows(inGame: true, physicalControllerConnected: true))
        XCTAssertFalse(OnScreenController.shows(inGame: false, physicalControllerConnected: false))
    }

    func testTheOnScreenController_IsRecognisedByName_DrawnEitherWay() {
        XCTAssertTrue(GameControllerManager.isOnScreenVendorName("Apple Touch Controller"))
        XCTAssertTrue(GameControllerManager.isOnScreenVendorName("Touch Controller"))
        XCTAssertFalse(GameControllerManager.isOnScreenVendorName("Xbox Wireless Controller"))
        XCTAssertFalse(GameControllerManager.isOnScreenVendorName(nil))
    }

    // MARK: - Planet actions

    private func near(_ owner: Team, armies: Int, orbiting: Bool = false, aboard: Int = 0) -> PlanetContext {
        PlanetContext(orbiting: orbiting, myTeam: .federation, armiesAboard: aboard,
                      planetName: "Altair", planetOwner: owner, planetArmies: armies)
    }

    func testNoPlanetNearby_OffersNothing() {
        XCTAssertEqual(PlanetActions.available(PlanetContext()), [])
    }

    func testNearAPlanet_OffersOrbitByName() {
        let actions = PlanetActions.available(near(.roman, armies: 10))
        XCTAssertEqual(actions, [.orbit("Altair")])
        XCTAssertEqual(actions.first?.title, "Orbit Altair")
    }

    func testOrbitingYourOwnPlanet_OffersBeamUp_WhenItHasSpareArmies() {
        XCTAssertEqual(PlanetActions.available(near(.federation, armies: 8, orbiting: true)), [.beamUp])
        XCTAssertEqual(PlanetActions.available(near(.federation, armies: 4, orbiting: true)), [],
                       "the engine keeps 4 armies back")
    }

    func testCarryingArmies_OffersBeamDown_AnywhereInOrbit() {
        XCTAssertEqual(PlanetActions.available(near(.federation, armies: 2, orbiting: true, aboard: 3)), [.beamDown])
        XCTAssertEqual(PlanetActions.available(near(.roman, armies: 2, orbiting: true, aboard: 3)), [.beamDown])
    }

    func testOrbitingAnEnemyPlanet_OffersBomb_NotBeamUp() {
        XCTAssertEqual(PlanetActions.available(near(.roman, armies: 9, orbiting: true)), [.bomb])
        XCTAssertEqual(PlanetActions.available(near(.independent, armies: 6, orbiting: true, aboard: 2)),
                       [.beamDown, .bomb])
    }

    func testAToggleThatIsOn_StaysOfferedSoItCanBeTurnedOff() {
        var context = near(.roman, armies: 3, orbiting: true)
        context.bombing = true
        XCTAssertEqual(PlanetActions.available(context), [.bomb])
        XCTAssertTrue(PlanetActions.isOn(.bomb, in: context))
        XCTAssertFalse(PlanetActions.isOn(.beamUp, in: context))
    }

    func testBeamingThatIsOn_StaysOfferedSoItCanBeTurnedOff() {
        // The engine stops a transporter when asked for the same direction
        // again (NetrekServerLib c50b118), so a lit Beam button turns it off.
        var context = near(.federation, armies: 3, orbiting: true)
        context.beamingUp = true
        XCTAssertEqual(PlanetActions.available(context), [.beamUp])
        XCTAssertTrue(PlanetActions.isOn(.beamUp, in: context))
        context = near(.federation, armies: 3, orbiting: true)
        context.beamingDown = true
        XCTAssertEqual(PlanetActions.available(context), [.beamDown], "on even with nothing left aboard")
        XCTAssertTrue(PlanetActions.isOn(.beamDown, in: context))
    }

    func testAShipWithNoRoomForArmies_IsNotOfferedBeamUp() {
        var context = near(.federation, armies: 8, orbiting: true)
        context.roomForArmies = false
        XCTAssertEqual(PlanetActions.available(context), [])
    }

    func testArmyCapacity_FollowsKillsUpToTheClassLimit() {
        XCTAssertEqual(PlanetActions.armyCapacity(kills: 0, assault: false, classLimit: 10), 0)
        XCTAssertEqual(PlanetActions.armyCapacity(kills: 1.5, assault: false, classLimit: 10), 3)
        XCTAssertEqual(PlanetActions.armyCapacity(kills: 2, assault: true, classLimit: 20), 6)
        XCTAssertEqual(PlanetActions.armyCapacity(kills: 9, assault: false, classLimit: 10), 10)
        XCTAssertEqual(PlanetActions.armyCapacity(kills: 2, assault: false, classLimit: nil), 4)
    }

    func testEachActionSendsItsCommand() {
        XCTAssertEqual(PlanetAction.orbit("Earth").command, .orbit)
        XCTAssertEqual(PlanetAction.beamUp.command, .beamUp)
        XCTAssertEqual(PlanetAction.beamDown.command, .beamDown)
        XCTAssertEqual(PlanetAction.bomb.command, .bomb)
    }

    // MARK: - Targeted commands

    func testSteering_HasNoPrompt_ATargetedCommandAsksForATap() {
        XCTAssertNil(MapTapMode.steer.prompt)
        for command in MapTapMode.targeted {
            XCTAssertNotNil(MapTapMode.target(command).prompt, "\(command)")
        }
    }
}
