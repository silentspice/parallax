//
//  UnlockCoordinatorTests.swift
//  ParallaxCoreTests
//
//  The one place Buy and Restore go through (SSS-329): which funnel events
//  each ending sends, with which source, and what the install remembers so
//  the first paid mission can say how the player got the unlock.
//

import XCTest
@testable import Parallax

@MainActor
final class UnlockCoordinatorTests: XCTestCase {
    private var store: FakeUnlockStore!
    private var spy: FunnelSpy!
    private var defaults: UserDefaults!
    private var record: UnlockFunnelRecord!
    private var coordinator: UnlockCoordinator!
    private let suite = "UnlockCoordinatorTests"
    /// The coordinator's clock, moved by hand.
    private var now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3600

    override func setUp() async throws {
        try await super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = FakeUnlockStore()
        spy = FunnelSpy()
        record = UnlockFunnelRecord(defaults: defaults)
        coordinator = makeCoordinator()
    }

    private func makeCoordinator() -> UnlockCoordinator {
        UnlockCoordinator(store: store, record: record, analytics: spy, now: { [unowned self] in self.now })
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    // MARK: - Buy

    func testABuyThatGoesThrough_SendsTapThenSuccessWithItsSource() async {
        store.purchaseOutcome = .purchased
        let result = await coordinator.buy(source: .briefing)

        XCTAssertEqual(result, .purchased)
        XCTAssertEqual(spy.events, [.unlockBuyTapped(.briefing), .unlockPurchaseSucceeded(.briefing)])
        XCTAssertEqual(record.acquisition, .purchase)
        XCTAssertEqual(coordinator.activity, .idle)
    }

    func testACancelledBuy_IsItsOwnEvent_NotAFailure() async {
        store.purchaseOutcome = .failed(.cancelled)
        let result = await coordinator.buy(source: .lockedRow)

        XCTAssertEqual(result, .cancelled)
        XCTAssertEqual(spy.events, [.unlockBuyTapped(.lockedRow), .unlockPurchaseCancelled(.lockedRow)])
        XCTAssertEqual(record.acquisition, .other)
    }

    func testAskToBuy_IsPending_AndRemembered() async {
        store.purchaseOutcome = .failed(.pending)
        let result = await coordinator.buy(source: .endOfIntermediate)

        XCTAssertEqual(result, .pending)
        XCTAssertEqual(spy.events, [.unlockBuyTapped(.endOfIntermediate), .unlockPurchasePending(.endOfIntermediate)])
        XCTAssertTrue(record.isPurchasePending(at: now))
    }

    func testAFailedBuy_SendsTheReasonAsOurOwnCategory() async {
        let cases: [(UnlockFailureReason, UnlockFailureCategory)] = [
            (.network, .network), (.notAvailable, .notAvailable), (.unverified, .unverified), (.other, .other),
        ]
        for (reason, category) in cases {
            spy.events = []
            store.purchaseOutcome = .failed(reason)
            let result = await coordinator.buy(source: .briefing)
            XCTAssertEqual(result, .purchaseFailed(category))
            XCTAssertEqual(spy.events, [.unlockBuyTapped(.briefing),
                                        .unlockPurchaseFailed(.briefing, reason: category)])
        }
    }

    func testASecondBuyWhileOneRuns_IsDropped_NotShownAsAnError() async {
        store.holdsPurchase = true
        store.purchaseOutcome = .purchased
        let first = Task { await coordinator.buy(source: .briefing) }
        await Task.yield()
        while store.purchaseCalls == 0 { await Task.yield() }
        XCTAssertEqual(coordinator.activity, .purchasing)

        // The store turns the second call away; nothing is sent or shown.
        let second = await coordinator.buy(source: .lockedRow)
        let restore = await coordinator.restore(source: .settings)
        XCTAssertEqual(second, .busy)
        XCTAssertEqual(restore, .busy)
        XCTAssertEqual(coordinator.activity, .purchasing, "the first call is still the one running")

        store.finishHeldPurchase()
        let firstResult = await first.value
        XCTAssertEqual(firstResult, .purchased)
        XCTAssertEqual(coordinator.activity, .idle)
        XCTAssertEqual(spy.events, [.unlockBuyTapped(.briefing), .unlockPurchaseSucceeded(.briefing)])
    }

    // MARK: - Restore

    func testRestoreThatFindsThePurchase_SaysWhereItWasTapped() async {
        store.restoreOutcome = .restored
        let result = await coordinator.restore(source: .settings)

        XCTAssertEqual(result, .restored)
        XCTAssertEqual(spy.events, [.unlockRestoreTapped(.settings),
                                    .unlockRestoreResult(.restored, source: .settings)])
        XCTAssertEqual(record.acquisition, .restore)
    }

    func testRestoreThatFindsNothing() async {
        store.restoreOutcome = .restoreFoundNothing
        let result = await coordinator.restore(source: .offer)

        XCTAssertEqual(result, .restoreFoundNothing)
        XCTAssertEqual(spy.events, [.unlockRestoreTapped(.offer),
                                    .unlockRestoreResult(.nothingToRestore, source: .offer)])
        XCTAssertEqual(record.acquisition, .other)
    }

    func testRestoreThatFails_CarriesTheReason() async {
        store.restoreOutcome = .failed(.network)
        let result = await coordinator.restore(source: .offer)

        XCTAssertEqual(result, .restoreFailed(.network))
        XCTAssertEqual(spy.events, [.unlockRestoreTapped(.offer),
                                    .unlockRestoreResult(.failed, source: .offer, reason: .network)])
    }

    func testRestoreAfterBuyingHere_KeepsPurchaseAsTheWayIn() async {
        store.purchaseOutcome = .purchased
        _ = await coordinator.buy(source: .briefing)
        store.restoreOutcome = .restored
        _ = await coordinator.restore(source: .settings)

        XCTAssertEqual(record.acquisition, .purchase)
    }

    // MARK: - Outside the app's own flow

    func testAnApprovalThatArrivesLater_IsASuccessWithSourceDeferred() async {
        store.purchaseOutcome = .failed(.pending)
        _ = await coordinator.buy(source: .briefing)
        spy.events = []

        store.setUnlocked(true)   // Transaction.updates, after the parent approves

        XCTAssertEqual(spy.events, [.unlockPurchaseSucceeded(.deferred)])
        XCTAssertEqual(record.acquisition, .purchase)
        XCTAssertFalse(record.isPurchasePending(at: now))
    }

    func testAnApprovalWhileTheAppWasClosed_IsStillCounted() {
        record.markPurchasePending(at: now)
        now += 20 * hour
        store = FakeUnlockStore(isUnlocked: true)
        coordinator = makeCoordinator()

        XCTAssertEqual(spy.events, [.unlockPurchaseSucceeded(.deferred)])
        XCTAssertFalse(record.isPurchasePending(at: now))
    }

    func testARequestThatWasDeclinedOrExpired_IsForgotten_SoALaterUnlockIsNotThatPurchase() async {
        store.purchaseOutcome = .failed(.pending)
        _ = await coordinator.buy(source: .briefing)
        spy.events = []

        // Apple drops an unanswered Ask to Buy request after 24 hours. Well
        // past that, the unlock arrives another way (Family Sharing).
        now += UnlockFunnelRecord.pendingLifetime + hour
        XCTAssertFalse(record.isPurchasePending(at: now))
        store.setUnlocked(true)

        XCTAssertEqual(spy.events, [])
        XCTAssertEqual(record.acquisition, .other)
    }

    func testAnExpiredRequest_ThenARestore_IsARestore() async {
        store.purchaseOutcome = .failed(.pending)
        _ = await coordinator.buy(source: .briefing)
        now += UnlockFunnelRecord.pendingLifetime + hour
        spy.events = []

        store.restoreOutcome = .restored
        _ = await coordinator.restore(source: .settings)

        XCTAssertEqual(spy.events, [.unlockRestoreTapped(.settings),
                                    .unlockRestoreResult(.restored, source: .settings)])
        XCTAssertEqual(record.acquisition, .restore)
    }

    func testAnApprovalThatARestoreFinds_IsStillTheDeferredPurchase() async {
        store.purchaseOutcome = .failed(.pending)
        _ = await coordinator.buy(source: .briefing)
        now += 2 * hour
        spy.events = []

        // The parent approved; the player taps Restore before the update arrives.
        store.restoreOutcome = .restored
        let result = await coordinator.restore(source: .offer)

        XCTAssertEqual(result, .restored)
        XCTAssertEqual(spy.events, [.unlockRestoreTapped(.offer),
                                    .unlockPurchaseSucceeded(.deferred),
                                    .unlockRestoreResult(.restored, source: .offer)])
        XCTAssertEqual(record.acquisition, .purchase, "bought here, not restored")
        XCTAssertFalse(record.isPurchasePending(at: now))
    }

    func testThePendingLifetime_CoversApples24Hours() {
        XCTAssertGreaterThanOrEqual(UnlockFunnelRecord.pendingLifetime, 24 * hour)
        XCTAssertLessThanOrEqual(UnlockFunnelRecord.pendingLifetime, 96 * hour)
    }

    func testAnUnlockFromFamilySharing_SendsNothing_AndIsOther() {
        store.setUnlocked(true)

        XCTAssertEqual(spy.events, [])
        XCTAssertEqual(record.acquisition, .other)
    }

    func testAnOutcomeNobodyHereAskedFor_SendsNothing() {
        store.send(.failed(.other))
        store.send(.restored)

        XCTAssertEqual(spy.events, [])
    }

    // MARK: - What the install remembers

    func testTheRecord_StartsEmpty_AndPersists() {
        XCTAssertEqual(record.acquisition, .other)
        XCTAssertFalse(record.isPurchasePending(at: now))
        XCTAssertFalse(record.firstPaidMissionStarted)

        record.acquisition = .restore
        record.firstPaidMissionStarted = true
        record.markPurchasePending(at: now)

        let again = UnlockFunnelRecord(defaults: defaults)
        XCTAssertEqual(again.acquisition, .restore)
        XCTAssertTrue(again.firstPaidMissionStarted)
        XCTAssertTrue(again.isPurchasePending(at: now + hour))
        again.clearPurchasePending()
        XCTAssertFalse(record.isPurchasePending(at: now + hour))
    }

    func testTheStoresReasons_MapToAnalyticsCategories() {
        XCTAssertNil(UnlockFailureCategory(UnlockFailureReason.cancelled))
        XCTAssertNil(UnlockFailureCategory(UnlockFailureReason.pending))
        XCTAssertNil(UnlockFailureCategory(UnlockFailureReason.busy))
        XCTAssertEqual(UnlockFailureCategory(UnlockFailureReason.network), .network)
        XCTAssertEqual(UnlockFailureCategory(UnlockFailureReason.notAvailable), .notAvailable)
        XCTAssertEqual(UnlockFailureCategory(UnlockFailureReason.unverified), .unverified)
        XCTAssertEqual(UnlockFailureCategory(UnlockFailureReason.other), .other)
    }
}
