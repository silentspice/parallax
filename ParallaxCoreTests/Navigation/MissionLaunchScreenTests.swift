//
//  MissionLaunchScreenTests.swift
//  ParallaxCoreTests
//
//  A mission or Skirmish goes through the same game states as an online
//  game, so the server, slot and team select screens flashed on every
//  launch. A local game covers them; online play keeps them (SSS-308).
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class MissionLaunchScreenTests: XCTestCase {

    private let connectionScreens: [GameScreen] = [.serverSelected, .serverConnected, .serverSlotFound, .loginAccepted]

    func testLocalGame_CoversEveryConnectionScreen() {
        for screen in connectionScreens {
            for slot in [SlotStatus.free, .outfit, .alive, .dead] {
                XCTAssertTrue(GameScreen.coversConnectionScreens(screen, slot: slot, localGame: true), "\(screen) \(slot)")
            }
        }
    }

    func testLocalGame_KeepsTheExplosionOnTheTacticalScreen() {
        XCTAssertFalse(GameScreen.coversConnectionScreens(.loginAccepted, slot: .explode, localGame: true))
    }

    func testOnline_KeepsTheConnectionScreens() {
        for screen in connectionScreens {
            XCTAssertFalse(GameScreen.coversConnectionScreens(screen, slot: .outfit, localGame: false), "\(screen)")
        }
    }

    func testOtherScreens_AreNeverCovered() {
        for screen in GameScreen.allCases where !connectionScreens.contains(screen) {
            XCTAssertFalse(GameScreen.coversConnectionScreens(screen, slot: .outfit, localGame: true), "\(screen)")
            XCTAssertFalse(GameScreen.coversConnectionScreens(screen, slot: .alive, localGame: true), "\(screen)")
        }
    }

    // MARK: - One test for a local game

    @MainActor
    func testIsLocalGame_FollowsTheMissionFlag() {
        let gsm = GameStateManager()
        XCTAssertFalse(gsm.isLocalGame)
        gsm.inTrainingMission = true
        XCTAssertTrue(gsm.isLocalGame)
    }

    @MainActor
    func testStateManager_CoversTheConnectionScreens_OnlyForALocalGame() {
        let gsm = GameStateManager()
        gsm.gameScreen = .serverSlotFound
        XCTAssertFalse(gsm.coversConnectionScreens(slot: .outfit))
        gsm.inTrainingMission = true
        XCTAssertTrue(gsm.coversConnectionScreens(slot: .outfit))
    }
}
