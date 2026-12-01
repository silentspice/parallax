//
//  UnlockOfferModelTests.swift
//  ParallaxCoreTests
//
//  The offer card's states (SSS-329): loading, ready with StoreKit's price,
//  purchasing, waiting for approval, failed in plain words, and done. Also
//  the wording rules for everything the card and Settings say.
//

import XCTest
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class UnlockOfferModelTests: XCTestCase {
    private var store: FakeUnlockStore!
    private var spy: FunnelSpy!
    private var defaults: UserDefaults!
    private var coordinator: UnlockCoordinator!
    private let suite = "UnlockOfferModelTests"
    private let product = UnlockProductInfo(displayName: "Advanced & Expert Missions", displayPrice: "5,49 €")

    override func setUp() async throws {
        try await super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        store = FakeUnlockStore()
        store.productInfo = product
        spy = FunnelSpy()
        coordinator = UnlockCoordinator(store: store, record: UnlockFunnelRecord(defaults: defaults), analytics: spy)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try await super.tearDown()
    }

    private func model(_ source: UnlockOfferSource = .lockedRow) -> UnlockOfferModel {
        UnlockOfferModel(source: source, coordinator: coordinator, analytics: spy)
    }

    // MARK: - Appearing

    func testItShowsThePriceStoreKitGives_NeverOneOfItsOwn() async {
        let offer = model()
        await offer.appear()

        XCTAssertEqual(offer.phase, .ready)
        XCTAssertEqual(offer.buyTitle, "Unlock for 5,49 €")
        XCTAssertNil(offer.message)
    }

    func testAnEmptyPrice_IsNeverShownAsHalfASentence() async {
        store.productInfo = UnlockProductInfo(displayName: "Advanced & Expert Missions", displayPrice: "")
        let offer = model()
        await offer.appear()

        XCTAssertEqual(offer.phase, .ready)
        XCTAssertEqual(offer.buyTitle, "Unlock")
    }

    func testAppearing_SendsOfferShownOnce_WithTheSource() async {
        let offer = model(.endOfIntermediate)
        await offer.appear()
        await offer.appear()

        XCTAssertEqual(spy.events, [.unlockOfferShown(.endOfIntermediate)])
    }

    func testWithoutAProduct_ItLoads_ThenIsReady() async {
        store.productInfo = nil
        store.productAfterRefresh = product
        let offer = model()
        XCTAssertEqual(offer.phase, .loading)
        XCTAssertEqual(offer.buyTitle, "Unlock")

        await offer.appear()

        XCTAssertEqual(store.refreshCalls, 1)
        XCTAssertEqual(offer.phase, .ready)
        XCTAssertEqual(offer.buyTitle, "Unlock for 5,49 €")
    }

    func testWhenTheProductWontLoad_ItSaysSo_AndTryAgainLoadsIt() async {
        store.productInfo = nil
        let offer = model()
        await offer.appear()

        XCTAssertEqual(offer.phase, .unavailable)
        XCTAssertEqual(offer.message, UnlockCopy.storeUnreachable)
        XCTAssertEqual(offer.buyTitle, "Try Again")
        XCTAssertFalse(offer.canBuy)

        store.productAfterRefresh = product
        await offer.primaryAction()

        XCTAssertEqual(offer.phase, .ready)
        XCTAssertNil(offer.message)
        XCTAssertEqual(store.purchaseCalls, 0, "Try Again loads the price; it does not buy")
    }

    func testAlreadyUnlocked_IsDoneAtOnce() async {
        store.setUnlocked(true)
        let offer = model()
        await offer.appear()

        XCTAssertEqual(offer.phase, .done)
    }

    // MARK: - Buying

    func testABuyThatGoesThrough_IsDone() async {
        store.purchaseOutcome = .purchased
        let offer = model()
        await offer.appear()
        await offer.primaryAction()

        XCTAssertEqual(offer.phase, .done)
    }

    func testWhileThePaymentSheetIsUp_ItIsPurchasing_AndCantBeDismissed() async {
        store.holdsPurchase = true
        store.purchaseOutcome = .purchased
        let offer = model()
        await offer.appear()
        XCTAssertTrue(offer.canDismiss)

        let buying = Task { await offer.primaryAction() }
        while store.purchaseCalls == 0 { await Task.yield() }

        XCTAssertEqual(offer.phase, .purchasing)
        XCTAssertFalse(offer.canDismiss)
        XCTAssertFalse(offer.canBuy)
        XCTAssertFalse(offer.canRestore)

        store.finishHeldPurchase()
        await buying.value
        XCTAssertEqual(offer.phase, .done)
    }

    func testACancel_GoesBackToReady_WithNoMessage() async {
        store.purchaseOutcome = .failed(.cancelled)
        let offer = model()
        await offer.appear()
        await offer.primaryAction()

        XCTAssertEqual(offer.phase, .ready)
        XCTAssertNil(offer.message)
    }

    func testAskToBuy_SaysItIsWaitingForApproval() async {
        store.purchaseOutcome = .failed(.pending)
        let offer = model()
        await offer.appear()
        await offer.primaryAction()

        XCTAssertEqual(offer.phase, .pending)
        XCTAssertEqual(offer.message, UnlockCopy.waitingForApproval)
        XCTAssertTrue(offer.message?.contains("approv") == true)
        XCTAssertFalse(offer.canBuy, "no second request while one waits")
        XCTAssertTrue(offer.canDismiss)
    }

    func testAnApprovalWhileTheCardIsOpen_IsDone() async {
        store.purchaseOutcome = .failed(.pending)
        let offer = model()
        await offer.appear()
        await offer.primaryAction()

        store.setUnlocked(true)

        XCTAssertEqual(offer.phase, .done)
    }

    func testAFailure_SaysWhyInPlainWords_AndCanBeTriedAgain() async {
        let cases: [(UnlockFailureReason, String)] = [
            (.network, UnlockCopy.storeUnreachable),
            (.notAvailable, UnlockCopy.notAvailable),
            (.unverified, UnlockCopy.unverified),
            (.other, UnlockCopy.somethingWentWrong),
        ]
        for (reason, text) in cases {
            store.purchaseOutcome = .failed(reason)
            let offer = model()
            await offer.appear()
            await offer.primaryAction()

            XCTAssertEqual(offer.phase, .ready, "\(reason)")
            XCTAssertEqual(offer.message, text, "\(reason)")
            XCTAssertTrue(offer.canBuy)
        }
    }

    func testTheNextBuy_ClearsTheLastMessage() async {
        store.purchaseOutcome = .failed(.network)
        let offer = model()
        await offer.appear()
        await offer.primaryAction()
        XCTAssertNotNil(offer.message)

        store.purchaseOutcome = .failed(.cancelled)
        await offer.primaryAction()
        XCTAssertNil(offer.message)
    }

    // MARK: - Restoring

    func testRestoreThatFindsThePurchase_IsDone_AndCountsAsFromTheOffer() async {
        store.restoreOutcome = .restored
        let offer = model()
        await offer.appear()
        await offer.restore()

        XCTAssertEqual(offer.phase, .done)
        XCTAssertTrue(spy.events.contains(.unlockRestoreTapped(.offer)))
        XCTAssertTrue(spy.events.contains(.unlockRestoreResult(.restored, source: .offer)))
    }

    func testRestoreThatFindsNothing_SaysSo_AndBuyIsStillThere() async {
        store.restoreOutcome = .restoreFoundNothing
        let offer = model()
        await offer.appear()
        await offer.restore()

        XCTAssertEqual(offer.phase, .ready)
        XCTAssertEqual(offer.message, UnlockCopy.nothingToRestore)
        XCTAssertTrue(offer.canBuy)
    }

    func testRestoreThatFails_SaysWhy() async {
        store.restoreOutcome = .failed(.network)
        let offer = model()
        await offer.appear()
        await offer.restore()

        XCTAssertEqual(offer.phase, .ready)
        XCTAssertEqual(offer.message, UnlockCopy.storeUnreachable)
    }

    func testRestoreWhileWaitingForApproval_FindsNothing_StillSaysItIsWaiting() async {
        store.purchaseOutcome = .failed(.pending)
        store.restoreOutcome = .restoreFoundNothing
        let offer = model()
        await offer.appear()
        await offer.primaryAction()
        await offer.restore()

        XCTAssertEqual(offer.phase, .pending)
        XCTAssertEqual(offer.message, UnlockCopy.stillWaitingForApproval)
        XCTAssertTrue(offer.message?.contains("approv") == true, "Buy is hidden, so the card must still say why")
    }

    func testRestoreWhileWaitingForApproval_Fails_KeepsTheWaitingTextAndSaysWhy() async {
        store.purchaseOutcome = .failed(.pending)
        store.restoreOutcome = .failed(.network)
        let offer = model()
        await offer.appear()
        await offer.primaryAction()
        await offer.restore()

        XCTAssertEqual(offer.phase, .pending)
        XCTAssertTrue(offer.message?.contains(UnlockCopy.waitingForApproval) == true)
        XCTAssertTrue(offer.message?.contains(UnlockCopy.storeUnreachable) == true)
    }

    func testRestoreWorks_EvenWhenThePriceWontLoad() async {
        store.productInfo = nil
        store.restoreOutcome = .restored
        let offer = model()
        await offer.appear()
        XCTAssertTrue(offer.canRestore)
        await offer.restore()

        XCTAssertEqual(offer.phase, .done)
    }

    // MARK: - Settings

    func testSettingsRestore_ReportsItsOwnSource_AndItsOwnWords() async {
        let settings = UnlockSettingModel(coordinator: coordinator)
        XCTAssertEqual(settings.statusText, UnlockCopy.settingsLocked)

        store.restoreOutcome = .restoreFoundNothing
        await settings.restore()
        XCTAssertEqual(settings.message, UnlockCopy.nothingToRestore)

        store.restoreOutcome = .restored
        await settings.restore()
        XCTAssertEqual(settings.message, UnlockCopy.restored)
        XCTAssertEqual(settings.statusText, UnlockCopy.settingsUnlocked)
        XCTAssertEqual(spy.events.first, .unlockRestoreTapped(.settings))
        XCTAssertEqual(spy.events.last, .unlockRestoreResult(.restored, source: .settings))
    }

    // MARK: - Wording

    func testTheWording_FollowsTheHouseRules() {
        for text in UnlockCopy.everything {
            let lower = text.lowercased()
            XCTAssertFalse(text.contains("\u{2014}"), "no em dash: \(text)")
            XCTAssertFalse(text.contains("\u{2013}"), "no en dash: \(text)")
            XCTAssertFalse(lower.contains("phaser"), "say laser: \(text)")
            XCTAssertFalse(lower.contains("multiplayer"), "multiplayer is never paid: \(text)")
            XCTAssertFalse(lower.contains("online"), "online play is never paid: \(text)")
            XCTAssertFalse(lower.contains("clever"), text)
            XCTAssertFalse(lower.contains("elided"), text)
            XCTAssertNil(text.rangeOfCharacter(from: CharacterSet(charactersIn: "$€£¥")), "no price in our own text: \(text)")
        }
    }

    func testTheOffer_SaysWhatIsIncluded() {
        let all = ([UnlockCopy.offerTitle, UnlockCopy.offerSummary] + UnlockCopy.offerPoints).joined(separator: " ")
        XCTAssertTrue(all.contains("8"))
        XCTAssertTrue(all.contains("Advanced"))
        XCTAssertTrue(all.contains("Expert"))
        XCTAssertTrue(all.contains("One purchase"))
        XCTAssertTrue(all.contains("Apple devices"))
        XCTAssertTrue(all.contains("Family Sharing"))
    }
}
