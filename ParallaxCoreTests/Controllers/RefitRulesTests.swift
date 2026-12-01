//
//  RefitRulesTests.swift
//  ParallaxCoreTests
//
//  Refit from the controller (SSS-288): when the RT menu's Refit wedge
//  opens the ship picker and when it says why not, which classes the
//  picker offers, how a server's reply reads in plain words, and how the
//  picker steps with a stick or D-pad.
//
//  The rules follow the classic server's do_refit (ntserv/interface.c):
//  orbit your own team's home planet, or dock at your team's starbase;
//  shields and fuel at three quarters; damage under three quarters (the
//  default LAME_REFIT=1); no armies aboard. NetrekServerLib, which runs
//  missions and Skirmish, refits only at the home planet and wants damage
//  under a quarter.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class RefitRulesTests: XCTestCase {

    /// Rigel and Regulus, as a classic server numbers them.
    private let rigelID = 1
    private let regulusID = 13

    /// Earth as a classic server sends it: home flag set, Federation owned.
    private let earth = RefitPlanet(id: 0, homeFlag: true, owner: .federation)
    /// Rome likewise.
    private let rome = RefitPlanet(id: 10, homeFlag: true, owner: .roman)

    /// A healthy Federation ship orbiting Earth on an online server.
    private func atHome(_ change: (inout RefitSituation) -> Void = { _ in }) -> RefitSituation {
        var situation = RefitSituation(alive: true, team: .federation, orbiting: earth,
                                       docked: false, armies: 0, shieldFraction: 1, fuelFraction: 1,
                                       damageFraction: 0, refitting: false, builtInServer: false)
        change(&situation)
        return situation
    }

    // MARK: - Where

    func testEachTeamsHomePlanet_IsTheClassicOne() {
        XCTAssertEqual(RefitRules.homePlanetID(of: .federation), 0)
        XCTAssertEqual(RefitRules.homePlanetID(of: .roman), 10)
        XCTAssertEqual(RefitRules.homePlanetID(of: .kazari), 20)
        XCTAssertEqual(RefitRules.homePlanetID(of: .orion), 30)
        XCTAssertNil(RefitRules.homePlanetID(of: .independent))
        XCTAssertNil(RefitRules.homePlanetID(of: .ogg))
    }

    func testOrbitingYourHomePlanet_OffersAllSixClasses() {
        XCTAssertEqual(RefitRules.availability(atHome()), .allowed(RefitRules.flyable))
        XCTAssertEqual(RefitRules.flyable, [.scout, .destroyer, .cruiser, .battleship, .assault, .starbase])
    }

    func testTheBuiltInServer_AlsoRefitsAtTheHomePlanet() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.builtInServer = true }), .allowed(RefitRules.flyable))
    }

    func testOutInSpace_SaysToOrbitTheHomePlanet() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = nil }),
                       .unavailable("Orbit your home planet to change ship"))
    }

    func testOrbitingAnotherPlanet_SaysToOrbitTheHomePlanet() {
        let rigel = RefitPlanet(id: rigelID, homeFlag: false, owner: .federation)
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = rigel }),
                       .unavailable("Orbit your home planet to change ship"))
    }

    func testAnotherTeamsHomePlanet_IsNotYours() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = rome }),
                       .unavailable("Orbit your home planet to change ship"))
        XCTAssertEqual(RefitRules.availability(atHome { $0.team = .roman; $0.orbiting = rome }),
                       .allowed(RefitRules.flyable))
    }

    func testOnline_TheServersHomeFlagDecides() {
        // A classic server sends PLHOME in SP_PLANET's flags; a planet
        // without it is not a home planet, whatever its number.
        let unflaggedEarth = RefitPlanet(id: 0, homeFlag: false, owner: .federation)
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = unflaggedEarth }),
                       .unavailable("Orbit your home planet to change ship"))
    }

    func testOnline_AHomeFlagInAnotherTeamsSpace_IsNotYours() {
        let flaggedRigel = RefitPlanet(id: rigelID, homeFlag: true, owner: .federation)
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = flaggedRigel }), .allowed(RefitRules.flyable))
        let flaggedRegulus = RefitPlanet(id: regulusID, homeFlag: true, owner: .federation)
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = flaggedRegulus }),
                       .unavailable("Orbit your home planet to change ship"))
    }

    func testOnline_EnemyHeldEarth_IsStillTheFederationHome_AsDoRefitChecksIt() {
        // do_refit tests PLHOME and the planet's own team bits (pl_flags &
        // p_team), which never change on capture; it never reads pl_owner.
        let takenEarth = RefitPlanet(id: 0, homeFlag: true, owner: .roman)
        XCTAssertEqual(RefitRules.availability(atHome { $0.orbiting = takenEarth }), .allowed(RefitRules.flyable))
        XCTAssertEqual(RefitRules.availability(atHome { $0.team = .roman; $0.orbiting = takenEarth }),
                       .unavailable("Orbit your home planet to change ship"))
    }

    func testTheBuiltInServer_UsesTheTeamsHomeworld_WithNoFlagOnTheWire() {
        // NetrekServerLib sends no home flag; missions and Skirmish make the
        // team's home planet the player's homeworld.
        let unflaggedEarth = RefitPlanet(id: 0, homeFlag: false, owner: .federation)
        XCTAssertEqual(RefitRules.availability(atHome { $0.builtInServer = true; $0.orbiting = unflaggedEarth }),
                       .allowed(RefitRules.flyable))
        let rigel = RefitPlanet(id: rigelID, homeFlag: false, owner: .federation)
        XCTAssertEqual(RefitRules.availability(atHome { $0.builtInServer = true; $0.orbiting = rigel }),
                       .unavailable("Orbit your home planet to change ship"))
    }

    func testDockedAtYourStarbase_OnlineOffersEveryClassButAStarbase() {
        let docked = atHome { $0.orbiting = nil; $0.docked = true }
        XCTAssertEqual(RefitRules.availability(docked),
                       .allowed([.scout, .destroyer, .cruiser, .battleship, .assault]))
    }

    func testDockedOnTheBuiltInServer_SaysItNeedsTheHomePlanet() {
        // NetrekServerLib refits only in orbit of the home planet.
        let docked = atHome { $0.orbiting = nil; $0.docked = true; $0.builtInServer = true }
        XCTAssertEqual(RefitRules.availability(docked),
                       .unavailable("Orbit your home planet to change ship (starbase refits are online only)"))
    }

    // MARK: - The ship's state

    func testArmiesAboard_MustBeBeamedDownFirst() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.armies = 2 }),
                       .unavailable("Beam your armies down first"))
    }

    func testLowShieldsOrFuel_MustBeTopUpFirst() {
        let low = RefitAvailability.unavailable("Repair and refuel first: shields and fuel at 75%, damage under 75%")
        XCTAssertEqual(RefitRules.availability(atHome { $0.shieldFraction = 0.74 }), low)
        XCTAssertEqual(RefitRules.availability(atHome { $0.fuelFraction = 0.74 }), low)
        XCTAssertEqual(RefitRules.availability(atHome { $0.shieldFraction = 0.75; $0.fuelFraction = 0.75 }),
                       .allowed(RefitRules.flyable))
    }

    func testDamage_OnlineAllowsUpToThreeQuarters() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.damageFraction = 0.75 }), .allowed(RefitRules.flyable))
        XCTAssertEqual(RefitRules.availability(atHome { $0.damageFraction = 0.76 }),
                       .unavailable("Repair and refuel first: shields and fuel at 75%, damage under 75%"))
    }

    func testDamage_TheBuiltInServerAllowsUpToAQuarter() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.builtInServer = true; $0.damageFraction = 0.25 }),
                       .allowed(RefitRules.flyable))
        XCTAssertEqual(RefitRules.availability(atHome { $0.builtInServer = true; $0.damageFraction = 0.3 }),
                       .unavailable("Repair and refuel first: shields and fuel at 75%, damage under 25%"))
    }

    func testWhereComesBeforeTheShipsState() {
        let away = atHome { $0.orbiting = nil; $0.armies = 3; $0.shieldFraction = 0 }
        XCTAssertEqual(RefitRules.availability(away), .unavailable("Orbit your home planet to change ship"))
    }

    func testNoShipInPlay_OrAChangeUnderWay_IsNotOffered() {
        XCTAssertEqual(RefitRules.availability(atHome { $0.alive = false }),
                       .unavailable("Wait for your ship to launch"))
        XCTAssertEqual(RefitRules.availability(atHome { $0.refitting = true }),
                       .unavailable("Changing ship, one moment"))
    }

    // MARK: - The server's reply

    func testTheClassicServersRefusals_ReadInPlainWords() {
        XCTAssertEqual(RefitRules.reply(to: "You must orbit your HOME planet to apply for command reassignment!"),
                       .refused("Orbit your home planet to change ship."))
        XCTAssertEqual(RefitRules.reply(to: "You must orbit your home planet to apply for command reassignment!"),
                       .refused("Orbit your home planet to change ship."))
        XCTAssertEqual(RefitRules.reply(to: "Must orbit home planet or dock your starbase to apply for command reassignment!"),
                       .refused("Orbit your home planet to change ship."))
        XCTAssertEqual(RefitRules.reply(to: "You must dock YOUR starbase to apply for command reassignment!"),
                       .refused("Dock at your own team's starbase to change ship."))
        XCTAssertEqual(RefitRules.reply(to: "Can only refit to starbase on your home planet."),
                       .refused("A starbase can only be picked at your home planet."))
        XCTAssertEqual(RefitRules.reply(to: "Central Command refuses to accept a ship in this condition!"),
                       .refused("Central Command won't take a damaged ship. Repair and refuel first."))
        XCTAssertEqual(RefitRules.reply(to: "You must beam your armies down before moving to your new ship"),
                       .refused("Beam your armies down first."))
        XCTAssertEqual(RefitRules.reply(to: "Your side already has a starbase!"),
                       .refused("Your team already has a starbase."))
        XCTAssertEqual(RefitRules.reply(to: "That ship hasn't been designed yet."),
                       .refused("This server doesn't allow that ship."))
        XCTAssertEqual(RefitRules.reply(to: "Your team is not capable of defending such an expensive ship"),
                       .refused("Your team needs at least 4 players for a starbase."))
        XCTAssertEqual(RefitRules.reply(to: "Your team's stuggling economy cannot support such an expenditure!"),
                       .refused("Your team needs more planets for a starbase."))
    }

    func testRankAndOffenseRefusals_KeepTheServersNumbers() {
        XCTAssertEqual(RefitRules.reply(to: "You need a rank of Commander or higher to command a starbase!"),
                       .refused("You need a rank of Commander or higher to command a starbase."))
        XCTAssertEqual(RefitRules.reply(to: "You need an offense of 1.5 or higher to command a battleship!"),
                       .refused("You need an offense of 1.5 or higher to command a battleship."))
        XCTAssertEqual(RefitRules.reply(to: "Not constructed yet. 12 minutes required for completion"),
                       .refused("Your team's starbase isn't built yet: 12 minutes to go."))
    }

    func testTheBuiltInServersRefusals_ReadInPlainWords() {
        XCTAssertEqual(RefitRules.reply(to: "You must be orbiting your homeworld to change ships"),
                       .refused("Orbit your home planet to change ship."))
        XCTAssertEqual(RefitRules.reply(to: "You must beam your armies down before being transported to your new ship"),
                       .refused("Beam your armies down first."))
        XCTAssertEqual(RefitRules.reply(to: "Central command refuses to accept a ship in this condition!"),
                       .refused("Central Command won't take a damaged ship. Repair and refuel first."))
        XCTAssertEqual(RefitRules.reply(to: "Your team already has a starbase!"),
                       .refused("Your team already has a starbase."))
        XCTAssertEqual(RefitRules.reply(to: "You must have 2 kills to be reassigned to a starbase"),
                       .refused("You need 2 kills in this life to fly a starbase."))
    }

    func testTheGoAhead_IsAccepted() {
        XCTAssertEqual(RefitRules.reply(to: "You are being transported to your new vessel .... "), .accepted)
        XCTAssertEqual(RefitRules.reply(to: "You are being transported to your new vessel"), .accepted)
    }

    func testOtherMessages_AreNotAReply() {
        XCTAssertNil(RefitRules.reply(to: "F0->ALL hello"))
        XCTAssertNil(RefitRules.reply(to: "Course set for planet Earth"))
        XCTAssertNil(RefitRules.reply(to: ""))
    }

    func testAPlayersChat_IsNeverAReply() {
        XCTAssertNil(RefitRules.reply(to: "F2->FED  Your side already has a starbase!"))
        XCTAssertNil(RefitRules.reply(to: "R3->ALL you need a hand? Central Command refuses to accept a ship in this condition!"))
        XCTAssertNil(RefitRules.reply(to: "Ka->FED You are being transported to your new vessel"))
    }

    func testTheWatcher_SkipsChat_AndStillReadsTheRealReply() {
        let lines = [
            "F2->FED  you need a hand? Your side already has a starbase!",
            "Course set for planet Earth",
            "You are being transported to your new vessel .... ",
        ]
        XCTAssertEqual(RefitRules.firstReply(in: lines), .accepted)
        XCTAssertNil(RefitRules.firstReply(in: ["F2->FED  Your side already has a starbase!"]))
    }

    func testOnlyTheServersOwnRankAndOffenseLines_AreRefusals() {
        XCTAssertNil(RefitRules.reply(to: "You need a break, captain"))
        XCTAssertNil(RefitRules.reply(to: "You need an escort to Rigel"))
        XCTAssertNil(RefitRules.reply(to: "You need a rank of Commander to vote"))
    }

    func testStarbaseBuildTime_ReadsTheMinutes_NotANumberInAHeader() {
        XCTAssertEqual(RefitRules.reply(to: "GOD->F3   Not constructed yet. 12 minutes required for completion"),
                       .refused("Your team's starbase isn't built yet: 12 minutes to go."))
        XCTAssertEqual(RefitRules.reply(to: "Not constructed yet. 7 minutes required for completion"),
                       .refused("Your team's starbase isn't built yet: 7 minutes to go."))
    }

    func testAReplyWithAMessageHeaderOrNewline_StillReads() {
        XCTAssertEqual(RefitRules.reply(to: "GOD->F0   Your side already has a starbase!\n"),
                       .refused("Your team already has a starbase."))
    }
}

final class RefitMapKeyTests: XCTestCase {

    func testWithThePickerOpen_EscapeCancels_AndReturnChooses() {
        XCTAssertEqual(RefitMapKey.action(keyCode: 53, pickerOpen: true), .cancelPicker)
        XCTAssertEqual(RefitMapKey.action(keyCode: 36, pickerOpen: true), .choose)
        XCTAssertEqual(RefitMapKey.action(keyCode: 76, pickerOpen: true), .choose)
        XCTAssertEqual(RefitMapKey.action(keyCode: 123, pickerOpen: true), .move(-1))
        XCTAssertEqual(RefitMapKey.action(keyCode: 124, pickerOpen: true), .move(1))
    }

    func testWithThePickerClosed_EscapePauses_AndOtherKeysPlay() {
        XCTAssertEqual(RefitMapKey.action(keyCode: 53, pickerOpen: false), .pauseMenu)
        XCTAssertEqual(RefitMapKey.action(keyCode: 36, pickerOpen: false), .game)
        XCTAssertEqual(RefitMapKey.action(keyCode: 123, pickerOpen: false), .game)
    }

    func testOtherKeys_StillGoToTheGame_WhichHoldsThemOff() {
        XCTAssertEqual(RefitMapKey.action(keyCode: 0, pickerOpen: true), .game)
    }
}

final class RefitControllerTests: XCTestCase {

    func testAPickThatCannotBeSent_SaysSo_AndKeepsThePickerOpen() {
        let refit = RefitController()
        refit.show(ships: RefitRules.flyable, current: .cruiser, builtInServer: true, provider: nil) { _ in false }
        refit.choose(.destroyer)
        XCTAssertEqual(refit.phase, .refused(RefitController.notSent))
        XCTAssertTrue(refit.isOpen)
    }

    func testAPickThatIsSent_WaitsForTheServer() {
        let refit = RefitController()
        var sent: [ShipType] = []
        refit.show(ships: RefitRules.flyable, current: .cruiser, builtInServer: true, provider: nil) { ship in
            sent.append(ship)
            return true
        }
        refit.choose(.destroyer)
        XCTAssertEqual(refit.phase, .asking(.destroyer))
        XCTAssertEqual(sent, [.destroyer])
        refit.choose(.scout)
        XCTAssertEqual(sent, [.destroyer], "one question at a time")
        refit.cancel()
    }
}

final class RefitPickerCursorTests: XCTestCase {

    func testItStartsOnTheCurrentShip_WhenOffered() {
        let cursor = RefitPickerCursor(ships: RefitRules.flyable, current: .battleship)
        XCTAssertEqual(cursor.ship, .battleship)
    }

    func testItStartsOnTheFirst_WhenTheCurrentShipIsNotOffered() {
        let cursor = RefitPickerCursor(ships: [.scout, .destroyer], current: .starbase)
        XCTAssertEqual(cursor.ship, .scout)
    }

    func testItStopsAtTheEnds() {
        var cursor = RefitPickerCursor(ships: [.scout, .destroyer, .cruiser], current: .scout)
        cursor.move(by: -1)
        XCTAssertEqual(cursor.ship, .scout)
        cursor.move(by: 1)
        cursor.move(by: 1)
        cursor.move(by: 1)
        XCTAssertEqual(cursor.ship, .cruiser)
    }

    func testPickingAShip_MovesTheCursorThere() {
        var cursor = RefitPickerCursor(ships: RefitRules.flyable, current: .scout)
        cursor.select(.assault)
        XCTAssertEqual(cursor.ship, .assault)
        cursor.select(.battlecruiser)
        XCTAssertEqual(cursor.ship, .assault)
    }
}

final class StickStepperTests: XCTestCase {

    func testAPushPastHalfway_StepsOnce() {
        var stepper = StickStepper()
        XCTAssertEqual(stepper.update(0.4), 0)
        XCTAssertEqual(stepper.update(0.6), 1)
        XCTAssertEqual(stepper.update(0.9), 0)
        XCTAssertEqual(stepper.update(0.7), 0)
    }

    func testItStepsAgain_OnlyAfterComingBackNearTheCentre() {
        var stepper = StickStepper()
        XCTAssertEqual(stepper.update(-0.8), -1)
        XCTAssertEqual(stepper.update(-0.4), 0)
        XCTAssertEqual(stepper.update(-0.8), 0)
        XCTAssertEqual(stepper.update(0.1), 0)
        XCTAssertEqual(stepper.update(-0.8), -1)
    }

    func testAStickAlreadyPushedWhenThePickerOpens_DoesNotStep() {
        var stepper = StickStepper(startingAt: 0.9)
        XCTAssertEqual(stepper.update(0.9), 0)
        XCTAssertEqual(stepper.update(0), 0)
        XCTAssertEqual(stepper.update(0.9), 1)
    }
}

final class RefitReadoutTests: XCTestCase {

    func testTheRefitWedge_SaysWhyWhenItCannot() {
        XCTAssertEqual(RadialMenuReadout.text(selection: .refit, target: nil,
                                              refitBlocked: "Orbit your home planet to change ship"),
                       "Refit: Orbit your home planet to change ship")
    }

    func testTheRefitWedge_OffersThePickerWhenItCan() {
        XCTAssertEqual(RadialMenuReadout.text(selection: .refit, target: nil, refitBlocked: nil),
                       "Release: Refit (pick a ship)")
    }

    func testOtherWedges_IgnoreTheRefitReason() {
        XCTAssertEqual(RadialMenuReadout.text(selection: .coup, target: nil, refitBlocked: "Orbit your home planet"),
                       "Release: Coup")
    }

    func testOnAppleTV_ThePickerTakesTheControllerForTheFocusEngine() {
        XCTAssertTrue(FlightControls.gameTakesControllerInput(gameOnScreen: true, isPaused: false,
                                                              controllerConnected: true, refitPickerOpen: false))
        XCTAssertFalse(FlightControls.gameTakesControllerInput(gameOnScreen: true, isPaused: false,
                                                               controllerConnected: true, refitPickerOpen: true))
    }

    func testTheOldLaunchMenuReminder_IsGone() {
        XCTAssertFalse(Command.refit.rawValue.contains("launch"))
    }
}

/// With the Mac's picker open, COW's refit letters pick a ship (SSS-344).
final class RefitLetterKeyTests: XCTestCase {

    private func action(_ characters: String, open: Bool = true) -> RefitMapKey {
        RefitMapKey.action(keyCode: 0, characters: characters, pickerOpen: open)
    }

    func testTheLetters_PickTheirShips() {
        XCTAssertEqual(action("s"), .chooseShip(.scout))
        XCTAssertEqual(action("d"), .chooseShip(.destroyer))
        XCTAssertEqual(action("c"), .chooseShip(.cruiser))
        XCTAssertEqual(action("b"), .chooseShip(.battleship))
        XCTAssertEqual(action("a"), .chooseShip(.assault))
        XCTAssertEqual(action("o"), .chooseShip(.starbase))
    }

    func testCapitalLetters_PickToo() {
        XCTAssertEqual(action("B"), .chooseShip(.battleship))
    }

    func testOtherLetters_StillGoToTheGame_WhichHoldsThemOff() {
        XCTAssertEqual(action("x"), .game)
        XCTAssertEqual(action(""), .game)
    }

    func testWithThePickerClosed_TheLettersPlay() {
        XCTAssertEqual(action("s", open: false), .game)
        XCTAssertEqual(action("o", open: false), .game)
    }

    func testEscapeAndReturn_StillWin_WhateverTheCharacters() {
        XCTAssertEqual(RefitMapKey.action(keyCode: 53, characters: "\u{1b}", pickerOpen: true), .cancelPicker)
        XCTAssertEqual(RefitMapKey.action(keyCode: 36, characters: "\r", pickerOpen: true), .choose)
    }

    func testALetter_ChangesShip() {
        let refit = RefitController()
        var sent: [ShipType] = []
        refit.show(ships: RefitRules.flyable, current: .cruiser, builtInServer: true, provider: nil) { ship in
            sent.append(ship)
            return true
        }
        refit.press(.chooseShip(.battleship))
        XCTAssertEqual(sent, [.battleship])
        XCTAssertEqual(refit.phase, .asking(.battleship))
        refit.cancel()
    }

    func testALetterForAShipNotOffered_DoesNothing() {
        let refit = RefitController()
        var sent: [ShipType] = []
        refit.show(ships: [.scout, .destroyer, .cruiser], current: .cruiser, builtInServer: true, provider: nil) { ship in
            sent.append(ship)
            return true
        }
        refit.press(.chooseShip(.starbase))
        XCTAssertEqual(sent, [])
        XCTAssertEqual(refit.phase, .choosing)
        XCTAssertEqual(refit.cursor.ship, .cruiser)
        refit.cancel()
    }

    func testThePickerKeys_AreInHelp() {
        let game = KeyboardControlsList.gameShortcuts
        XCTAssertTrue(game.contains {
            $0.input == "s, d, c, b, a or o" && $0.action.contains("scout") && $0.action.contains("starbase")
        })
    }
}
