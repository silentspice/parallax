//
//  MissionAccessTests.swift
//  ParallaxCoreTests
//
//  The purchase lock rules (SSS-328, decided in SSS-332) as pure functions,
//  plus the same rules through MissionCatalog, on the made-up FixtureLadder (SSS-401). That the real
//  content flags the same shape is held in ParallaxMissions/AppTests (MissionAccessContentTests).
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

final class MissionAccessTests: XCTestCase {

    private let paid = FixtureLadder.paid
    private let free = FixtureLadder.free

    /// The rules, with the paid flags the ladder sets: the 8 Advanced and Expert missions, the first
    /// Advanced one first.
    private func status(_ id: String, requirement: String?, completed: Set<String> = [],
                        stars: Int = 3, purchased: Bool) -> MissionCompletionStatus {
        MissionAccess.status(missionID: id, isPaid: paid.contains(id), opensOnPurchase: id == FixtureLadder.firstPaid,
                             unlockRequirement: requirement, completed: completed,
                             stars: stars, hasPurchase: purchased, unlockEverything: false)
    }

    // MARK: - The rules

    func testFreeMissionsAreNeverPurchaseLocked() {
        for id in free {
            XCTAssertEqual(status(id, requirement: nil, purchased: false), .available)
        }
    }

    @MainActor
    func testNoPaidMission_MeansNothingFirstPaid() {
        XCTAssertNil(MissionAccess.firstPaidMission(in: [MissionFixtures.basicMission()]))
        XCTAssertNil(MissionAccess.firstPaidMission(in: []))
    }

    func testPaidMissionsAreLockedWithoutPurchase() {
        for id in paid {
            XCTAssertEqual(status(id, requirement: "anything", completed: ["anything"], purchased: false),
                           .purchaseLocked, id)
        }
    }

    func testBuyingOpensTheFirstPaidMissionAtOnceEvenWithIntermediateUnfinished() {
        XCTAssertEqual(status("adv-one", requirement: "mid-four", completed: [], purchased: true), .available)
    }

    func testBuyingDoesNotOpenTheOtherSevenOutOfOrder() {
        let requirement = ["adv-two": "adv-one", "adv-three": "adv-two", "adv-four": "adv-three",
                           "adv-five": "adv-four", "exp-one": "adv-five",
                           "exp-two": "exp-one", "exp-three": "exp-two"]
        for (id, previous) in requirement {
            XCTAssertEqual(status(id, requirement: previous, completed: [], purchased: true), .locked, id)
            XCTAssertEqual(status(id, requirement: previous, completed: [previous], purchased: true), .available, id)
        }
    }

    func testFinishedPaidMissionKeepsItsStarsWhenPurchased() {
        XCTAssertEqual(status("adv-one", requirement: "mid-four", completed: ["adv-one"], stars: 2, purchased: true),
                       .completed(stars: 2))
    }

    func testFinishedPaidMissionNeedsThePurchaseToReplay() {
        XCTAssertEqual(status("adv-one", requirement: "mid-four", completed: ["adv-one"], purchased: false),
                       .purchaseLocked)
    }

    func testRefundLocksPaidMissionsAgain() {
        XCTAssertEqual(status("adv-two", requirement: "adv-one", completed: ["adv-one"], purchased: true), .available)
        XCTAssertEqual(status("adv-two", requirement: "adv-one", completed: ["adv-one"], purchased: false), .purchaseLocked)
    }

    func testDebugUnlockEverythingSkipsPurchaseAndLadder() {
        XCTAssertEqual(MissionAccess.status(missionID: "exp-three", isPaid: true, opensOnPurchase: false,
                                            unlockRequirement: "exp-two", completed: [],
                                            stars: 0, hasPurchase: false, unlockEverything: true), .available)
    }

    // MARK: - The non-blocking hint's query

    @MainActor
    func testFinishedIntermediate() {
        let ladder = ["mid-one", "mid-two", "mid-three", "mid-four"].map {
            MissionFixtures.basicMission(id: $0, difficulty: .intermediate)
        } + [MissionFixtures.basicMission(id: "adv-one", difficulty: .advanced)]
        let all: Set<String> = ["mid-one", "mid-two", "mid-three", "mid-four"]
        XCTAssertTrue(MissionAccess.hasFinishedIntermediate(all, ladder: ladder))
        XCTAssertTrue(MissionAccess.hasFinishedIntermediate(all.union(["adv-one"]), ladder: ladder))
        for missing in all {
            XCTAssertFalse(MissionAccess.hasFinishedIntermediate(all.subtracting([missing]), ladder: ladder), missing)
        }
        XCTAssertFalse(MissionAccess.hasFinishedIntermediate([], ladder: ladder))
        XCTAssertFalse(MissionAccess.hasFinishedIntermediate(all, ladder: []), "no Intermediate missions, none finished")
    }

    // MARK: - Through MissionCatalog, with missions of our own

    @MainActor
    func testCatalogReadsThePaidFlagFromTheMission() {
        var paidOne = MissionFixtures.basicMission(id: "paid-one", unlockRequirement: "free-one")
        paidOne.isPaid = true
        var paidTwo = MissionFixtures.basicMission(id: "paid-two", unlockRequirement: "paid-one")
        paidTwo.isPaid = true
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(missions: []))
        catalog.missions = [MissionFixtures.basicMission(id: "free-one"), paidOne, paidTwo]

        XCTAssertEqual(catalog.firstPaidMission?.id, "paid-one")
        XCTAssertEqual(catalog.completionStatus(paidOne), .purchaseLocked)
        catalog.isUnlockPurchased = true
        XCTAssertEqual(catalog.completionStatus(paidOne), .available, "the first paid mission opens at once")
        XCTAssertEqual(catalog.completionStatus(paidTwo), .locked)
    }

    // MARK: - Through MissionCatalog

    @MainActor
    func testCatalogLocksPaidMissionsByDefaultAndOpensOnPurchase() {
        let catalog = makeCatalog()
        catalog.missions = FixtureLadder.missions()
        let firstPaid = catalog.missions.first { $0.id == "adv-one" }!
        let secondPaid = catalog.missions.first { $0.id == "adv-two" }!

        XCTAssertEqual(catalog.completionStatus(firstPaid), .purchaseLocked)
        XCTAssertFalse(catalog.isUnlockPurchased)

        catalog.isUnlockPurchased = true
        XCTAssertEqual(catalog.completionStatus(firstPaid), .available)
        XCTAssertEqual(catalog.completionStatus(secondPaid), .locked)
        XCTAssertFalse(catalog.hasFinishedIntermediate)
    }

    @MainActor
    func testCatalogKeepsStarsFromBeforeThePurchase() {
        let catalog = makeCatalog()
        catalog.missions = FixtureLadder.missions()
        catalog.progress.recordCompletion(missionID: "adv-one", time: 100, deaths: 0)
        let firstPaid = catalog.missions.first { $0.id == "adv-one" }!

        XCTAssertEqual(catalog.completionStatus(firstPaid), .purchaseLocked)
        XCTAssertEqual(catalog.progress.starRating(for: "adv-one"), 3)
        catalog.isUnlockPurchased = true
        XCTAssertEqual(catalog.completionStatus(firstPaid), .completed(stars: 3))
    }

    @MainActor
    func testCatalogFollowsTheStoreEntitlement() {
        let catalog = makeCatalog()
        let store = FakeUnlockStore(isUnlocked: true)
        catalog.bind(to: store)
        XCTAssertTrue(catalog.isUnlockPurchased)
        store.setUnlocked(false)
        XCTAssertFalse(catalog.isUnlockPurchased)
        store.setUnlocked(true)
        XCTAssertTrue(catalog.isUnlockPurchased)
    }
}
