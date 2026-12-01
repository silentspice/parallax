//
//  UnlockStoreKitTests.swift
//  ParallaxCoreTests
//
//  The real StoreKit backend through StoreKitTest's SKTestSession, so no sandbox account is needed
//  (SSS-328). The StoreKit file is written for the test (SSS-401): one non-consumable with this build's
//  UnlockProduct.id and a made-up name and price, so the tree holds no studio product or price. They skip
//  with the open-source stub: StoreKitTest's purchases do not complete in the stub's ad hoc host, so the
//  StoreKit flow is not tested in the open build. The studio's own Parallax.storekit is checked in
//  ParallaxMissions/AppTests (StudioStoreKitFileTests).
//
//  StoreKit's entitlement list and update stream lag a few seconds behind a
//  session purchase or refund on the macOS test host, so these tests poll
//  with a generous limit instead of asserting at once.
//

import StoreKit
import StoreKitTest
import XCTest
@testable import Parallax

@MainActor
final class UnlockStoreKitTests: XCTestCase {
    /// Every test that opens an SKTestSession lives in this class (see
    /// UnlockOfferStoreKitTests.swift), so none run at the same time.
    var session: SKTestSession!
    var defaults: UserDefaults!
    private let suite = "UnlockStoreKitTests"

    override func setUpWithError() throws {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        // With the open-source stub the host is signed ad hoc with a placeholder bundle ID, and StoreKitTest's
        // purchases do not complete there (seen on macOS 27.2), so the flow is tested in studio builds only.
        try skipWithTheStub()
        session = try SKTestSession(contentsOf: try Self.writeConfig())
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
    }

    override func tearDown() {
        session?.clearTransactions()
        try? FileManager.default.removeItem(at: Self.configFile)
        defaults?.removePersistentDomain(forName: suite)
    }

    static let fixtureName = "Unlock Fixture"
    static let fixturePrice = "$2.99"

    /// The one file the tests write (one name, overwritten by each setUp and removed in tearDown).
    static let configFile = FileManager.default.temporaryDirectory.appendingPathComponent("UnlockStoreKitTests.storekit")

    /// A StoreKit test file with one non-consumable: this build's unlock product, a made-up name and price.
    static func writeConfig() throws -> URL {
        let config: [String: Any] = [
            "identifier": "0B7D2A41-6C0E-4F58-9A1D-000000000401",
            "nonRenewingSubscriptions": [],
            "products": [[
                "displayPrice": "2.99", "familyShareable": true,
                "internalID": "0A9E1C77-2D4B-4E36-8F0A-000000000401",
                "localizations": [["description": "A test product.", "displayName": fixtureName, "locale": "en_US"]],
                "productID": UnlockProduct.id, "referenceName": fixtureName, "type": "NonConsumable",
            ]],
            "settings": ["_applicationInternalID": "0", "_developerTeamID": "0", "_failTransactionsEnabled": false,
                         "_lastSynchronizedDate": 0, "_locale": "en_US", "_storefront": "USA", "_storeKitErrors": []],
            "subscriptionGroups": [],
            "version": ["major": 4, "minor": 0],
        ]
        try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted]).write(to: configFile)
        return configFile
    }

    private func poll(timeout: TimeInterval = 30, _ condition: () async -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if await condition() { return true }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return await condition()
    }

    /// True once StoreKit's transaction history shows the unlock revoked.
    private static func unlockIsRevoked() async -> Bool {
        for await result in Transaction.all {
            if case .verified(let transaction) = result,
               transaction.productID == UnlockProduct.id,
               transaction.revocationDate != nil {
                return true
            }
        }
        return false
    }

    private static func inCurrentEntitlements() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == UnlockProduct.id {
                return true
            }
        }
        return false
    }

    private static func inTransactionHistory() async -> Bool {
        for await result in Transaction.all {
            if case .verified(let transaction) = result, transaction.productID == UnlockProduct.id {
                return true
            }
        }
        return false
    }

    /// Fails fast and clearly when this Mac's local StoreKit test store is
    /// broken: a purchase reaches `Transaction.all` but never
    /// `Transaction.currentEntitlements` (SSS-394). Restarting storekitagent
    /// did not clear it; a reboot did.
    private func purchaseIsVisibleInEntitlements() async -> Bool {
        if await poll(timeout: 10, { await Self.inCurrentEntitlements() }) { return true }
        if await Self.inTransactionHistory() {
            XCTFail("The local StoreKit test store is in a bad state: the purchase is in Transaction.all but never reached Transaction.currentEntitlements. This is not an app bug; rebooting the Mac clears it (SSS-394).")
        } else {
            XCTFail("The purchase reached neither Transaction.currentEntitlements nor Transaction.all, so the StoreKit test session did not record it.")
        }
        return false
    }

    func testLoadsTheProductWithItsPrice() async {
        let store = UnlockStore(backend: StoreKitUnlockBackend(), defaults: defaults)
        await store.refresh()
        XCTAssertEqual(store.productInfo?.displayPrice, Self.fixturePrice)
        XCTAssertEqual(store.productInfo?.displayName, Self.fixtureName)
    }

    func testBuyThenRefund() async throws {
        let store = UnlockStore(backend: StoreKitUnlockBackend(), defaults: defaults)
        store.startListening()
        await store.refresh()
        XCTAssertFalse(store.isUnlocked)

        await store.purchase()
        XCTAssertTrue(store.isUnlocked)

        let transaction = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: UInt(transaction.identifier))
        // Wait for StoreKit to mark the purchase revoked, not for one empty
        // entitlement read: the list reads empty for a moment right after the
        // refund call, then shows the purchase again until the refund lands
        // (about 15 s on the macOS 27.2 test host, SSS-384). Then reverify,
        // which the app calls when it comes to the front, must lock.
        let revoked = await poll(timeout: 60) { await Self.unlockIsRevoked() }
        XCTAssertTrue(revoked, "StoreKit never marked the refunded purchase revoked")
        await store.reverify()
        XCTAssertFalse(store.isUnlocked, "a refund must lock the missions again")
    }

    func testRestoreFindsAnExistingPurchase() async throws {
        try await session.buyProduct(identifier: UnlockProduct.id)
        guard await purchaseIsVisibleInEntitlements() else { return }
        let backend = StoreKitUnlockBackend()
        let visible = await poll { await backend.currentEntitlement() == true }
        XCTAssertTrue(visible, "the purchase should reach StoreKit's entitlement list")

        let store = UnlockStore(backend: backend, defaults: defaults)
        var outcomes: [UnlockOutcome] = []
        store.onOutcome = { outcomes.append($0) }
        await store.restore()
        XCTAssertTrue(store.isUnlocked)
        XCTAssertEqual(outcomes, [.restored])
    }
}
