//
//  UnlockStoreTests.swift
//  ParallaxCoreTests
//
//  UnlockStore's decisions, driven through a fake backend so no StoreKit
//  runs (SSS-328).
//

import Combine
import XCTest
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class FakeUnlockBackend: UnlockBackend {
    var product: UnlockProductInfo? = UnlockProductInfo(displayName: "Advanced & Expert Missions", displayPrice: "$2.99")
    var loadError: Error?
    var purchaseResult: Result<UnlockPurchaseResult, Error> = .success(.purchased)
    var syncError: Error?
    /// What the device holds. `reachable == false` makes the answer nil (StoreKit can't say).
    var entitled = false
    var reachable = true
    /// Answers the next entitlement reads give after a sync, before
    /// `entitled` again: StoreKit's list reads empty for a moment while
    /// AppStore.sync() rebuilds it (SSS-246).
    var readsAfterSync: [Bool?] = []
    /// What the device holds once the sync is done, when that differs from
    /// before it: a fresh install on another device has nothing until the
    /// sync brings the purchase down.
    var entitledAfterSync: Bool?
    /// Held until `syncGate` is resumed, to test calls made during a sync.
    var holdSync = false
    var syncGate: CheckedContinuation<Void, Never>?
    private var pendingReads: [Bool?] = []
    /// Held until the purchase "completes", to test overlapping calls.
    var purchaseGate: CheckedContinuation<Void, Never>?
    var holdPurchase = false
    private(set) var syncCalls = 0
    private(set) var loadCalls = 0
    private(set) var updatesCalls = 0
    private var continuation: AsyncStream<UnlockTransactionUpdate>.Continuation?
    private var stream: AsyncStream<UnlockTransactionUpdate>?

    func loadProduct() async throws -> UnlockProductInfo? {
        loadCalls += 1
        if let loadError { throw loadError }
        return product
    }
    func purchase() async throws -> UnlockPurchaseResult {
        if holdPurchase { await withCheckedContinuation { purchaseGate = $0 } }
        return try purchaseResult.get()
    }
    func sync() async throws {
        syncCalls += 1
        if holdSync { await withCheckedContinuation { syncGate = $0 } }
        if let syncError { throw syncError }
        if let entitledAfterSync { entitled = entitledAfterSync }
        pendingReads = readsAfterSync
    }
    func currentEntitlement() async -> Bool? {
        if !pendingReads.isEmpty { return pendingReads.removeFirst() }
        return reachable ? entitled : nil
    }
    func updates() -> AsyncStream<UnlockTransactionUpdate> {
        updatesCalls += 1
        if let stream { return stream }
        let made = AsyncStream<UnlockTransactionUpdate> { self.continuation = $0 }
        stream = made
        return made
    }
    func send(_ update: UnlockTransactionUpdate) { continuation?.yield(update) }
    /// Answers the next entitlement reads give, before `entitled` again,
    /// with no sync at all: the list also reads empty for a moment on its
    /// own while StoreKit takes in a transaction (SSS-331).
    func queueReads(_ reads: [Bool?]) { pendingReads = reads }
}

@MainActor
final class UnlockStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var backend: FakeUnlockBackend!
    private let suite = "UnlockStoreTests"
    private var cancellables: Set<AnyCancellable> = []

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        backend = FakeUnlockBackend()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        cancellables = []
        super.tearDown()
    }

    private func makeStore(foreground: Notification.Name? = nil) -> UnlockStore {
        // The store's rereads (SSS-331), without the real waits between them.
        UnlockStore(
            backend: backend,
            defaults: defaults,
            foregroundNotification: foreground,
            rereadDelays: [0, 0, 0]
        )
    }

    private func outcomes(of store: UnlockStore) -> OutcomeLog {
        let log = OutcomeLog()
        store.outcomePublisher.sink { log.items.append($0) }.store(in: &cancellables)
        return log
    }

    private final class OutcomeLog { var items: [UnlockOutcome] = [] }

    private func waitFor(_ condition: @autoclosure () -> Bool, timeout: TimeInterval = 2) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition() && Date() < end { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    /// Literal on purpose: renaming the key would drop returning buyers' offline entitlement.
    private let cacheKey = "entitlement.advancedMissionsUnlocked"

    /// The studio's real product ID is held in ParallaxMissions/AppTests/Config
    /// (the open tree names none); here only that there is one.
    func testProductIDIsNotEmpty() {
        XCTAssertFalse(UnlockProduct.id.isEmpty)
    }

    func testStartsLockedWithEmptyCache() {
        XCTAssertFalse(makeStore().isUnlocked)
    }

    func testReadsCachedEntitlementAtInit() {
        defaults.set(true, forKey: cacheKey)
        XCTAssertTrue(makeStore().isUnlocked)
    }

    // MARK: - Launch reconcile (refund while the app was closed)

    func testRefreshLoadsProductAndEntitlement() async {
        backend.entitled = true
        let store = makeStore()
        await store.refresh()
        XCTAssertEqual(store.productInfo?.displayPrice, "$2.99")
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(defaults.bool(forKey: cacheKey))
    }

    func testCachedTrueButStoreKitSaysNoLocksAtLaunch() async {
        defaults.set(true, forKey: cacheKey)
        backend.entitled = false
        let store = makeStore()
        await store.refresh()
        XCTAssertFalse(store.isUnlocked, "a refund while the app was closed must lock the missions")
        XCTAssertFalse(defaults.bool(forKey: cacheKey))
    }

    func testCachedTrueAndStoreKitUnreachableStaysUnlocked() async {
        defaults.set(true, forKey: cacheKey)
        backend.loadError = URLError(.notConnectedToInternet)
        backend.reachable = false
        let store = makeStore()
        await store.refresh()
        XCTAssertTrue(store.isUnlocked, "no trustworthy answer: keep what was cached")
        XCTAssertNil(store.productInfo)
    }

    func testPublisherEmitsTheValueThenEachChangeOnce() async {
        let store = makeStore()
        var seen: [Bool] = []
        store.isUnlockedPublisher.sink { seen.append($0) }.store(in: &cancellables)
        backend.entitled = true
        await store.refresh()
        await store.refresh()
        XCTAssertEqual(seen, [false, true])
    }

    // MARK: - Start once, foreground

    func testStartRunsOncePerStore() async {
        let store = makeStore()
        await store.start()
        await store.start()
        XCTAssertEqual(backend.updatesCalls, 1)
        XCTAssertEqual(backend.loadCalls, 1)
    }

    func testComingToTheFrontReverifies() async {
        let name = Notification.Name("UnlockStoreTests.foreground")
        let store = makeStore(foreground: name)
        backend.entitled = true
        await store.start()
        XCTAssertTrue(store.isUnlocked)

        backend.entitled = false   // refunded while the app sat in the background
        NotificationCenter.default.post(name: name, object: nil)
        await waitFor(!store.isUnlocked)
        XCTAssertFalse(store.isUnlocked)
    }

    // MARK: - Purchase

    func testPurchaseSuccessUnlocksAndReports() async {
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        await store.purchase()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(log.items, [.purchased])
    }

    func testOnOutcomeClosureStillWorks() async {
        let store = makeStore()
        var seen: [UnlockOutcome] = []
        store.onOutcome = { seen.append($0) }
        await store.refresh()
        await store.purchase()
        XCTAssertEqual(seen, [.purchased])
    }

    func testPurchaseCancelledReportsAndStaysLocked() async {
        backend.purchaseResult = .success(.cancelled)
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        await store.purchase()
        XCTAssertFalse(store.isUnlocked)
        XCTAssertEqual(log.items, [.failed(.cancelled)])
    }

    func testPurchasePendingUnverifiedAndUnknown() async {
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        backend.purchaseResult = .success(.pending)
        await store.purchase()
        backend.purchaseResult = .success(.unverified)
        await store.purchase()
        backend.purchaseResult = .success(.unknown)
        await store.purchase()
        XCTAssertEqual(log.items, [.failed(.pending), .failed(.unverified), .failed(.other)])
        XCTAssertFalse(store.isUnlocked)
    }

    func testPurchaseWithoutProductReportsNotAvailable() async {
        backend.product = nil
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        await store.purchase()
        XCTAssertEqual(log.items, [.failed(.notAvailable)])
    }

    func testPurchaseReloadsAProductThatFailedToLoadAtLaunch() async {
        backend.loadError = URLError(.notConnectedToInternet)
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        XCTAssertNil(store.productInfo)

        backend.loadError = nil   // the network is back
        await store.purchase()
        XCTAssertEqual(store.productInfo?.displayPrice, "$2.99")
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(log.items, [.purchased])
    }

    func testPurchaseWhenTheReloadFailsReportsNetwork() async {
        backend.loadError = URLError(.notConnectedToInternet)
        let store = makeStore()
        let log = outcomes(of: store)
        await store.purchase()
        XCTAssertEqual(log.items, [.failed(.network)])
        XCTAssertFalse(store.isProcessing)
    }

    func testPurchaseThrowingMapsToABoundedReason() async {
        backend.purchaseResult = .failure(URLError(.notConnectedToInternet))
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        await store.purchase()
        XCTAssertEqual(log.items, [.failed(.network)])
        XCTAssertFalse(store.isProcessing)
    }

    func testOverlappingCallsAreTurnedAwayWithAnOutcome() async {
        let store = makeStore()
        let log = outcomes(of: store)
        await store.refresh()
        backend.holdPurchase = true
        let first = Task { await store.purchase() }
        await waitFor(store.isProcessing && backend.purchaseGate != nil)

        let secondBuy = await store.purchase()   // turned away
        let restore = await store.restore()      // turned away
        XCTAssertEqual(secondBuy, .failed(.busy), "not a real failure: nothing to show")
        XCTAssertEqual(restore, .failed(.busy))
        XCTAssertEqual(log.items, [.failed(.busy), .failed(.busy)])

        backend.holdPurchase = false
        backend.purchaseGate?.resume()
        let firstOutcome = await first.value
        XCTAssertEqual(firstOutcome, .purchased, "each call returns its own outcome")
        XCTAssertEqual(log.items.last, .purchased)
        XCTAssertEqual(log.items.count, 3)
    }

    // MARK: - Restore

    func testRestoreFindsPurchase() async {
        let store = makeStore()
        let log = outcomes(of: store)
        backend.entitled = true
        await store.restore()
        XCTAssertEqual(backend.syncCalls, 1)
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(log.items, [.restored])
    }

    func testRestoreWithNothingToRestore() async {
        let store = makeStore()
        let log = outcomes(of: store)
        await store.restore()
        XCTAssertFalse(store.isUnlocked)
        XCTAssertEqual(log.items, [.restoreFoundNothing])
    }

    /// Seen on the macOS test host about 1 run in 7: right after
    /// AppStore.sync() the entitlement list reads empty for a few tenths
    /// of a second, then shows the purchase again. A Restore must not tell
    /// a paying player "nothing to restore", or lock them, in that moment.
    func testRestoreWhileSyncRebuildsTheList_StillFindsThePurchase() async {
        let store = makeStore()
        let log = outcomes(of: store)
        backend.entitled = true
        backend.readsAfterSync = [false]
        await store.restore()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(log.items, [.restored])
    }

    func testRestoreWhileSyncRebuildsTheList_KeepsAnUnlockedPlayerUnlocked() async {
        defaults.set(true, forKey: cacheKey)
        let store = makeStore()
        let log = outcomes(of: store)
        backend.entitled = true
        backend.readsAfterSync = [false]
        await store.restore()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(defaults.bool(forKey: cacheKey))
        XCTAssertEqual(log.items, [.restored])
    }

    /// A fresh install on another device: nothing is on the device until
    /// the sync brings the purchase down, and the first read after it lands
    /// in the empty moment. Seen about 1 full test run in 12 (SSS-331).
    func testRestoreOnAFreshInstall_WhenTheFirstReadAfterTheSyncIsEmpty_StillFindsThePurchase() async {
        let store = makeStore()
        let log = outcomes(of: store)
        backend.entitled = false
        backend.entitledAfterSync = true
        backend.readsAfterSync = [false, false]
        await store.restore()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(log.items, [.restored])
    }

    /// Both reads land in an empty list (or the purchase is really gone):
    /// Restore may say it found nothing, but it never locks a player who
    /// was unlocked. A refund is the foreground re-check's job.
    func testRestoreThatFindsNothing_NeverLocksAnUnlockedPlayer() async {
        defaults.set(true, forKey: cacheKey)
        let store = makeStore()
        let log = outcomes(of: store)
        backend.entitled = false
        await store.restore()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(defaults.bool(forKey: cacheKey))
        XCTAssertEqual(log.items, [.restoreFoundNothing])
    }

    /// On a device, AppStore.sync() asks for the Apple Account password,
    /// so the app comes back to the front mid-restore and re-checks while
    /// the list is being rebuilt. That re-check must not lock the player.
    func testComingToTheFrontDuringARestore_DoesNotLockThePlayer() async {
        let name = Notification.Name("UnlockStoreTests.foregroundDuringRestore")
        defaults.set(true, forKey: cacheKey)
        let store = makeStore(foreground: name)
        backend.entitled = true
        await store.start()
        backend.holdSync = true
        let restore = Task { await store.restore() }
        await waitFor(self.backend.syncGate != nil)

        backend.entitled = false   // the list reads empty while it is rebuilt
        NotificationCenter.default.post(name: name, object: nil)
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(store.isUnlocked, "a re-check during a restore must wait for the restore's answer")

        backend.entitled = true
        backend.syncGate?.resume()
        let outcome = await restore.value
        XCTAssertEqual(outcome, .restored)
        XCTAssertTrue(store.isUnlocked)
    }

    func testRestoreFailureReports() async {
        backend.syncError = URLError(.notConnectedToInternet)
        let store = makeStore()
        let log = outcomes(of: store)
        await store.restore()
        XCTAssertEqual(log.items, [.failed(.network)])
    }

    // MARK: - Updates and Family Sharing

    func testTransactionUpdatesGrantAndRevoke() async {
        let store = makeStore()
        store.startListening()
        backend.send(.entitled(true))
        await waitFor(store.isUnlocked)
        XCTAssertTrue(store.isUnlocked)

        backend.entitled = false   // the refund removed the last entitlement
        backend.send(.entitled(false))
        await waitFor(!store.isUnlocked)
        XCTAssertFalse(store.isUnlocked, "a refund must remove the entitlement")
        XCTAssertFalse(defaults.bool(forKey: cacheKey))
    }

    func testRevokedFamilyTransactionDoesNotLockAnOwnPurchase() async {
        let store = makeStore()
        store.startListening()
        backend.entitled = true
        backend.send(.entitled(true))
        await waitFor(store.isUnlocked)

        // A shared transaction is revoked, but the player's own purchase is
        // still among the current entitlements.
        backend.send(.entitled(false))
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(store.isUnlocked)
    }

    /// Seen in a full test run: the list held the purchase, and the very
    /// next read, with no sync, took half a second and came back empty.
    /// One empty read must not lock a paying player.
    func testReverifyDuringAnEmptyMoment_DoesNotLockAPayingPlayer() async {
        defaults.set(true, forKey: cacheKey)
        let store = makeStore()
        backend.entitled = true
        backend.queueReads([false])
        await store.reverify()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertTrue(defaults.bool(forKey: cacheKey))
    }

    func testReverifyLocksWhenTheEntitlementIsGoneAndUnlocksWhenBack() async {
        defaults.set(true, forKey: cacheKey)
        backend.entitled = false
        let store = makeStore()
        await store.reverify()
        XCTAssertFalse(store.isUnlocked)
        backend.entitled = true
        await store.reverify()
        XCTAssertTrue(store.isUnlocked)
    }

    // MARK: - Launch (SSS-329 review)

    func testLaunch_StartsTheCoordinatorBeforeTheStore_SoAnApprovalFoundAtLaunchIsCounted() async {
        // Ask to Buy was approved while the app was closed: the cache says
        // locked, StoreKit says owned.
        backend.entitled = true
        let store = makeStore()
        let record = UnlockFunnelRecord(defaults: defaults)
        record.markPurchasePending(at: Date())
        let spy = FunnelSpy()
        // A paid mission is what makes the unlock show (the open build has none).
        var paid = MissionFixtures.basicMission(id: "paid", difficulty: .advanced)
        paid.isPaid = true
        let catalog = MissionCatalog(defaults: defaults, provider: FakeSinglePlayerProvider(missions: [paid]))
        var coordinator: UnlockCoordinator?

        await UnlockStore.launch(catalog: catalog, store: store, startsStoreKit: true) {
            coordinator = UnlockCoordinator(store: store, record: record, analytics: spy)
        }

        XCTAssertNotNil(coordinator)
        XCTAssertTrue(catalog.isUnlockPurchased)
        XCTAssertEqual(spy.events, [.unlockPurchaseSucceeded(.deferred)])
        XCTAssertEqual(record.acquisition, .purchase, "known before the first paid mission starts")
    }
}
