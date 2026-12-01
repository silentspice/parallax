//
//  MissionPurchaseGateTests.swift
//  ParallaxCoreTests
//
//  A paid mission can't be started by any route without the purchase
//  (SSS-328): not from a row, the briefing, the results' Next button or
//  Retry. The gate is in MissionCatalog, not in one view's tap handler.
//

import Combine
import NetrekProtocol
import XCTest
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class MissionPurchaseGateTests: XCTestCase {

    private func catalogWithLadder() -> MissionCatalog {
        let catalog = makeCatalog()
        catalog.missions = FixtureLadder.missions()
        return catalog
    }

    private func mission(_ id: String, in catalog: MissionCatalog) -> ClientMission {
        catalog.missions.first { $0.id == id }!
    }

    func testLaunchIsRefusedForAPaidMissionWithoutPurchase() {
        let catalog = catalogWithLadder()
        let launched = catalog.launchMission(mission("adv-one", in: catalog))
        XCTAssertFalse(launched)
        XCTAssertNil(catalog.activeMission)
        XCTAssertNil(catalog.missionStartTime)
    }

    func testStartIsRefusedForAPaidMissionWithoutPurchase() {
        let catalog = catalogWithLadder()
        XCTAssertFalse(catalog.startMission(mission("adv-two", in: catalog)))
        XCTAssertNil(catalog.activeMission)
    }

    func testStartAndLaunchWorkForAFreeMission() {
        let catalog = catalogWithLadder()
        XCTAssertTrue(catalog.startMission(mission("tut-one", in: catalog)))
        XCTAssertEqual(catalog.activeMission?.id, "tut-one")
        catalog.endMission()
    }

    func testAfterTheLastIntermediateWithoutPurchaseNextIsNotOfferedAsPlayable() {
        let catalog = catalogWithLadder()
        catalog.progress.recordCompletion(missionID: "mid-four", time: 60, deaths: 0)
        catalog.activeMission = mission("mid-four", in: catalog)

        XCTAssertNil(catalog.nextMission, "the next mission is paid")
        XCTAssertTrue(catalog.nextMissionNeedsPurchase, "the results screen can offer the unlock instead")
        catalog.goToNextMission()
        XCTAssertEqual(catalog.activeMission?.id, "mid-four", "Next must not move to the paid mission")
    }

    func testAfterTheLastIntermediateWithPurchaseNextIsTheFirstPaid() {
        let catalog = catalogWithLadder()
        catalog.isUnlockPurchased = true
        catalog.activeMission = mission("mid-four", in: catalog)

        XCTAssertEqual(catalog.nextMission?.id, "adv-one")
        XCTAssertFalse(catalog.nextMissionNeedsPurchase)
    }

    func testNextInsideTheFreeLadderIsUnchanged() {
        let catalog = catalogWithLadder()
        catalog.activeMission = mission("mid-one", in: catalog)
        XCTAssertEqual(catalog.nextMission?.id, "mid-two")
        XCTAssertFalse(catalog.nextMissionNeedsPurchase)
    }

    func testRetryOnAPaidMissionIsRefusedAfterARefund() {
        let stateManager = GameStateManager()
        let connectionManager = ServerConnectionManager()
        connectionManager.gameStateManager = stateManager
        stateManager.connectionManager = connectionManager
        let catalog = catalogWithLadder()
        catalog.gameStateManager = stateManager
        catalog.connectionManager = connectionManager

        catalog.isUnlockPurchased = true
        catalog.activeMission = mission("adv-one", in: catalog)
        catalog.isUnlockPurchased = false   // refunded

        catalog.retryMission()

        XCTAssertNil(catalog.missionStartTime)
        XCTAssertFalse(stateManager.inTrainingMission)
        XCTAssertEqual(stateManager.gameState, .noServerSelected)
    }

    func testBindingTheSameStoreTwiceKeepsOneObservation() {
        let catalog = makeCatalog()
        let store = FakeUnlockStore(isUnlocked: false)
        catalog.bind(to: store)
        catalog.bind(to: store)
        store.setUnlocked(true)
        XCTAssertTrue(catalog.isUnlockPurchased)
        store.setUnlocked(false)
        XCTAssertFalse(catalog.isUnlockPurchased)
    }

    func testBindingAnotherStoreReplacesTheFirst() {
        let catalog = makeCatalog()
        let first = FakeUnlockStore(isUnlocked: false)
        let second = FakeUnlockStore(isUnlocked: true)
        catalog.bind(to: first)
        catalog.bind(to: second)
        XCTAssertTrue(catalog.isUnlockPurchased)
        first.setUnlocked(true)
        second.setUnlocked(false)
        XCTAssertFalse(catalog.isUnlockPurchased, "only the second store counts now")
    }

    func testBindingDoesNotTakeOverTheStoresOtherListeners() {
        let catalog = makeCatalog()
        let store = FakeUnlockStore(isUnlocked: false)
        var other: [Bool] = []
        let token = store.isUnlockedPublisher.sink { other.append($0) }
        catalog.bind(to: store)
        store.setUnlocked(true)
        XCTAssertEqual(other, [false, true])
        token.cancel()
    }
}
