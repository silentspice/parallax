//
//  UnlockFlow.swift
//  Parallax
//
//  The rules behind the unlock screens (SSS-329), with no SwiftUI, so tests
//  drive them with a fake store:
//
//  - UnlockCopy: every word the offer, the locked list and Settings say.
//  - UnlockFunnelRecord: what this install remembers for the funnel events.
//  - UnlockCoordinator: the one place Buy and Restore go through. It sends
//    the funnel events and lets one call run at a time.
//  - UnlockOfferModel: the offer card's states.
//  - UnlockSettingModel: Restore Purchases in Settings.
//
//  The price is never written here: it comes from StoreKit's displayPrice.
//

import Foundation
import Combine

// MARK: - Wording

/// Plain, short wording. Skirmish and online play are free and are not
/// mentioned. No price: the Buy button adds StoreKit's.
enum UnlockCopy {
    static let offerTitle = "Advanced and Expert Missions"
    static let offerSummary = "8 more missions: 5 Advanced and 3 Expert."
    static let offerPoints = [
        "One purchase. No subscription.",
        "Works on all your Apple devices: iPad, Mac and Apple TV.",
        "Family Sharing included.",
    ]
    /// Above the title when the offer follows the last Intermediate mission.
    static let endOfIntermediateLead = "You've finished the Intermediate missions."

    static let buy = "Unlock"
    static func buy(price: String) -> String { "Unlock for \(price)" }
    static let tryAgain = "Try Again"
    static let restore = "Restore Purchases"
    static let notNow = "Not Now"
    static let close = "Close"

    static let loadingPrice = "Loading the price..."
    static let purchasing = "Waiting for the App Store..."
    static let restoring = "Looking for your purchase..."
    static let waitingForApproval = "Waiting for approval. The missions open as soon as the purchase is approved."
    /// Restore found nothing while an Ask to Buy request waits.
    static let stillWaitingForApproval = "Still waiting for approval. There is nothing to restore yet."

    static let storeUnreachable = "Can't reach the App Store. Check your connection and try again."
    static let notAvailable = "This purchase isn't available right now. Try again later."
    static let unverified = "The App Store couldn't confirm the purchase. Try Restore Purchases, or try again later."
    static let somethingWentWrong = "Something went wrong. Try again."
    static let nothingToRestore = "No purchase found for this Apple Account."
    static let restored = "Purchase restored. The Advanced and Expert missions are open."

    // The mission list
    static let listHeaderTitle = "Advanced and Expert"
    static func listHeaderDetail(count: Int) -> String { "\(count) missions. One purchase opens them all." }
    static let rowPill = "Unlock"

    // The read-only briefing
    static let previewNote = "This mission comes with the Advanced and Expert unlock."
    static let previewButton = "Unlock"

    // The results screen, in place of Next
    /// The first paid mission and how many there are come from the content (SSS-401).
    static func resultsLead(firstPaidTitle: String, paidCount: Int) -> String {
        "Next is \(firstPaidTitle), the first of \(paidCount) Advanced and Expert missions."
    }
    static let resultsButton = "Unlock Advanced and Expert"

    /// The first paid mission's briefing, bought before Intermediate is finished
    /// (SSS-332). Advice, not a gate.
    static let intermediateHint = "Recommended: finish the Intermediate missions first."

    // Settings
    static let settingsTitle = "Advanced and Expert Missions"
    static let settingsUnlocked = "Unlocked on this device."
    static let settingsLocked = "Not unlocked. If you bought them before, or a family member shares them, restore the purchase here."

    static func message(for category: UnlockFailureCategory) -> String {
        switch category {
        case .network: return storeUnreachable
        case .notAvailable: return notAvailable
        case .unverified: return unverified
        case .other: return somethingWentWrong
        }
    }

    /// Everything above, for the wording test.
    static var everything: [String] {
        [offerTitle, offerSummary, endOfIntermediateLead, buy, buy(price: ""), tryAgain, restore, notNow, close,
         loadingPrice, purchasing, restoring, waitingForApproval, stillWaitingForApproval, storeUnreachable, notAvailable, unverified,
         somethingWentWrong, nothingToRestore, restored, listHeaderTitle, listHeaderDetail(count: 8), rowPill,
         previewNote, previewButton, resultsLead(firstPaidTitle: "", paidCount: 8), resultsButton, intermediateHint, settingsTitle,
         settingsUnlocked, settingsLocked] + offerPoints
    }
}

// MARK: - What the install remembers

extension UnlockFailureCategory {
    /// The store's reason as an analytics category. A cancel and an Ask to
    /// Buy wait are their own events, so they have none.
    init?(_ reason: UnlockFailureReason) {
        switch reason {
        case .cancelled, .pending, .busy: return nil
        case .network: self = .network
        case .notAvailable: self = .notAvailable
        case .unverified: self = .unverified
        case .other: self = .other
        }
    }
}

/// What this install remembers about the unlock, for the funnel events only.
/// It never decides whether a mission opens: that is the store's entitlement.
struct UnlockFunnelRecord {
    let defaults: UserDefaults

    private static let acquisitionKey = "unlock.acquisition"
    private static let pendingSinceKey = "unlock.purchasePendingSince"

    /// How long an Ask to Buy request is remembered. Apple gives the
    /// organizer 24 hours: "If you dismiss the request or don't approve
    /// within 24 hours, the child will need to make the request again"
    /// (support.apple.com/en-us/105055). The app only learns of an approval
    /// when it next runs, so two more days are allowed for the player to
    /// come back. After that the request is forgotten, and a later unlock
    /// (Family Sharing, a restore) is not counted as this purchase.
    static let pendingLifetime: TimeInterval = (24 + 48) * 3600
    private static let firstPaidKey = "unlock.firstPaidMissionStarted"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// How the player got the unlock: bought here, restored here, or neither
    /// (Family Sharing, a reinstall, a buy on another device).
    var acquisition: UnlockAcquisition {
        get { defaults.string(forKey: Self.acquisitionKey).flatMap(UnlockAcquisition.init(rawValue:)) ?? .other }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.acquisitionKey) }
    }

    /// An Ask to Buy request was made at `date` and is waiting.
    func markPurchasePending(at date: Date) {
        defaults.set(date.timeIntervalSince1970, forKey: Self.pendingSinceKey)
    }

    func clearPurchasePending() {
        defaults.removeObject(forKey: Self.pendingSinceKey)
    }

    /// An Ask to Buy request is still waiting, so an unlock that arrives now
    /// is that purchase. A request older than `pendingLifetime` was declined
    /// or ran out, and is dropped.
    func isPurchasePending(at now: Date) -> Bool {
        guard let since = defaults.object(forKey: Self.pendingSinceKey) as? Double else { return false }
        let age = now.timeIntervalSince1970 - since
        if age >= 0, age < Self.pendingLifetime { return true }
        clearPurchasePending()
        return false
    }

    /// `first_paid_mission_started` has been sent on this install.
    var firstPaidMissionStarted: Bool {
        get { defaults.bool(forKey: Self.firstPaidKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.firstPaidKey) }
    }
}

// MARK: - Buy and Restore

/// How a Buy or a Restore ended, for the screen that asked.
enum UnlockFlowResult: Equatable {
    case purchased
    case pending
    case cancelled
    case purchaseFailed(UnlockFailureCategory)
    case restored
    case restoreFoundNothing
    case restoreFailed(UnlockFailureCategory)
    /// The store turned the call away because another one is running.
    /// Nothing to show.
    case busy
}

@MainActor
final class UnlockCoordinator: ObservableObject {
    /// What is running, for screens that show it. The store is what lets
    /// only one call run at a time.
    enum Activity: Equatable { case idle, purchasing, restoring }

    @Published private(set) var activity: Activity = .idle

    let store: any UnlockStoring
    private let record: UnlockFunnelRecord
    private let analyticsOverride: AnalyticsServiceProtocol?
    private var analytics: AnalyticsServiceProtocol { analyticsOverride ?? AppAnalytics.shared }
    private let now: () -> Date
    private var entitlementWatch: AnyCancellable?

    /// Pass a service in tests; nil reports through `AppAnalytics.shared`.
    init(store: any UnlockStoring, record: UnlockFunnelRecord = UnlockFunnelRecord(),
         analytics: AnalyticsServiceProtocol? = nil, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.record = record
        self.analyticsOverride = analytics
        self.now = now
        // An unlock that arrives with no call of ours running, while an Ask
        // to Buy request waits, is that purchase approved (Transaction.updates,
        // or the entitlement read at launch).
        entitlementWatch = store.isUnlockedPublisher.sink { [weak self] unlocked in
            guard let self, unlocked, self.activity == .idle else { return }
            self.countDeferredPurchaseIfPending()
        }
    }

    /// The app's coordinator, over the shared store. `UnlockStore.launch`
    /// creates it before the store first reads StoreKit.
    static let shared = UnlockCoordinator(store: UnlockStore.shared)

    /// The unlock arrived while an Ask to Buy request was waiting: it is
    /// that purchase, whichever way the app found out. True if counted.
    @discardableResult
    private func countDeferredPurchaseIfPending() -> Bool {
        guard record.isPurchasePending(at: now()) else { return false }
        record.clearPurchasePending()
        record.acquisition = .purchase
        analytics.track(.unlockPurchaseSucceeded(.deferred))
        return true
    }

    /// Run one store call, showing it as the activity unless another call
    /// already is.
    private func run(_ kind: Activity, tapped: AnalyticsEvent,
                     _ call: () async -> UnlockOutcome) async -> UnlockOutcome {
        guard activity == .idle else { return await call() }   // the store turns it away
        activity = kind
        defer { activity = .idle }
        analytics.track(tapped)
        return await call()
    }

    /// Buy the unlock.
    func buy(source: UnlockOfferSource) async -> UnlockFlowResult {
        switch await run(.purchasing, tapped: .unlockBuyTapped(source), { await store.purchase() }) {
        case .failed(.busy):
            return .busy
        case .purchased:
            record.clearPurchasePending()
            record.acquisition = .purchase
            analytics.track(.unlockPurchaseSucceeded(source))
            return .purchased
        case .failed(.cancelled):
            analytics.track(.unlockPurchaseCancelled(source))
            return .cancelled
        case .failed(.pending):
            record.markPurchasePending(at: now())
            analytics.track(.unlockPurchasePending(source))
            return .pending
        case .failed(let reason):
            let category = UnlockFailureCategory(reason) ?? .other
            analytics.track(.unlockPurchaseFailed(source, reason: category))
            return .purchaseFailed(category)
        case .restored, .restoreFoundNothing:
            // Not an answer to a purchase; the store never gives it.
            analytics.track(.unlockPurchaseFailed(source, reason: .other))
            return .purchaseFailed(.other)
        }
    }

    /// Restore Purchases, from the offer card or Settings.
    func restore(source: UnlockRestoreSource) async -> UnlockFlowResult {
        switch await run(.restoring, tapped: .unlockRestoreTapped(source), { await store.restore() }) {
        case .failed(.busy):
            return .busy
        case .restored:
            // An approval that Restore finds first is still the purchase
            // made here. Otherwise a buyer who restores later still bought
            // here, and anyone else restored.
            if !countDeferredPurchaseIfPending(), record.acquisition == .other {
                record.acquisition = .restore
            }
            analytics.track(.unlockRestoreResult(.restored, source: source))
            return .restored
        case .restoreFoundNothing:
            analytics.track(.unlockRestoreResult(.nothingToRestore, source: source))
            return .restoreFoundNothing
        case .failed(let reason):
            let category = UnlockFailureCategory(reason) ?? .other
            analytics.track(.unlockRestoreResult(.failed, source: source, reason: category))
            return .restoreFailed(category)
        case .purchased:
            // Not an answer to a restore; the store never gives it.
            analytics.track(.unlockRestoreResult(.failed, source: source, reason: .other))
            return .restoreFailed(.other)
        }
    }
}

// MARK: - The offer card

@MainActor
final class UnlockOfferModel: ObservableObject {
    enum Phase: Equatable {
        /// The price is on its way from StoreKit.
        case loading
        case ready
        /// The price would not load. Restore still works.
        case unavailable
        case purchasing
        case restoring
        /// Ask to Buy: waiting for approval.
        case pending
        /// Unlocked: the card closes and the first paid mission's briefing opens.
        case done
    }

    @Published private(set) var phase: Phase
    /// A line under the buttons: why it failed, or what it is waiting for.
    @Published private(set) var message: String?
    @Published private(set) var price: String?

    let source: UnlockOfferSource
    private let coordinator: UnlockCoordinator
    private let analyticsOverride: AnalyticsServiceProtocol?
    private var hasAppeared = false
    private var entitlementWatch: AnyCancellable?

    init(source: UnlockOfferSource, coordinator: UnlockCoordinator? = nil,
         analytics: AnalyticsServiceProtocol? = nil) {
        let coordinator = coordinator ?? .shared
        self.source = source
        self.coordinator = coordinator
        self.analyticsOverride = analytics
        self.price = coordinator.store.productInfo?.displayPrice
        self.phase = coordinator.store.productInfo == nil ? .loading : .ready
        // An approval, or a buy on another device, while the card is open.
        entitlementWatch = coordinator.store.isUnlockedPublisher.dropFirst().sink { [weak self] unlocked in
            guard let self, unlocked, !self.isBusy else { return }
            self.message = nil
            self.phase = .done
        }
    }

    private var isBusy: Bool { phase == .purchasing || phase == .restoring }

    /// The main button: the price when it is known.
    var buyTitle: String {
        if phase == .unavailable { return UnlockCopy.tryAgain }
        guard let price, !price.isEmpty else { return UnlockCopy.buy }
        return UnlockCopy.buy(price: price)
    }

    /// What the card is doing, shown with a spinner.
    var progressText: String? {
        switch phase {
        case .loading: return UnlockCopy.loadingPrice
        case .purchasing: return UnlockCopy.purchasing
        case .restoring: return UnlockCopy.restoring
        case .ready, .unavailable, .pending, .done: return nil
        }
    }

    var canBuy: Bool { phase == .ready }
    /// The main button answers: Buy when ready, Try Again when the price would not load.
    var primaryEnabled: Bool { phase == .ready || phase == .unavailable }
    var canRestore: Bool { phase == .ready || phase == .unavailable || phase == .pending }
    /// Not while the payment sheet or a restore is running.
    var canDismiss: Bool { !isBusy }

    /// The card came on screen: count it once, and load the price if needed.
    func appear() async {
        if !hasAppeared {
            hasAppeared = true
            (analyticsOverride ?? AppAnalytics.shared).track(.unlockOfferShown(source))
        }
        if coordinator.store.isUnlocked {
            phase = .done
            return
        }
        if phase == .loading { await loadPrice() }
    }

    private func loadPrice() async {
        phase = .loading
        message = nil
        if coordinator.store.productInfo == nil { await coordinator.store.refresh() }
        guard phase == .loading else { return }
        if coordinator.store.isUnlocked {
            phase = .done
        } else if let info = coordinator.store.productInfo {
            price = info.displayPrice
            phase = .ready
        } else {
            phase = .unavailable
            message = UnlockCopy.storeUnreachable
        }
    }

    /// The main button: Buy, or Try Again when the price would not load.
    func primaryAction() async {
        switch phase {
        case .unavailable: await loadPrice()
        case .ready: await buy()
        case .loading, .purchasing, .restoring, .pending, .done: break
        }
    }

    private func buy() async {
        phase = .purchasing
        message = nil
        switch await coordinator.buy(source: source) {
        case .purchased, .restored:
            phase = .done
        case .pending:
            phase = .pending
            message = UnlockCopy.waitingForApproval
        case .purchaseFailed(let category), .restoreFailed(let category):
            phase = .ready
            message = UnlockCopy.message(for: category)
        case .cancelled, .restoreFoundNothing, .busy:
            phase = .ready
        }
    }

    func restore() async {
        guard canRestore else { return }
        let before = phase
        let messageBefore = message
        phase = .restoring
        message = nil
        switch await coordinator.restore(source: .offer) {
        case .restored, .purchased:
            phase = .done
        case .restoreFoundNothing:
            phase = before
            // While a request waits Buy is hidden, so the card keeps saying why.
            message = before == .pending ? UnlockCopy.stillWaitingForApproval : UnlockCopy.nothingToRestore
        case .restoreFailed(let category), .purchaseFailed(let category):
            phase = before
            let failure = UnlockCopy.message(for: category)
            message = before == .pending ? "\(UnlockCopy.waitingForApproval) \(failure)" : failure
        case .pending, .cancelled, .busy:
            phase = before
            message = messageBefore
        }
    }
}

// MARK: - Settings

@MainActor
final class UnlockSettingModel: ObservableObject {
    @Published private(set) var isUnlocked: Bool
    @Published private(set) var isRestoring = false
    @Published private(set) var message: String?

    private let coordinator: UnlockCoordinator
    private var entitlementWatch: AnyCancellable?

    init(coordinator: UnlockCoordinator? = nil) {
        let coordinator = coordinator ?? .shared
        self.coordinator = coordinator
        isUnlocked = coordinator.store.isUnlocked
        entitlementWatch = coordinator.store.isUnlockedPublisher.sink { [weak self] in self?.isUnlocked = $0 }
    }

    var statusText: String { isUnlocked ? UnlockCopy.settingsUnlocked : UnlockCopy.settingsLocked }

    func restore() async {
        guard !isRestoring else { return }
        isRestoring = true
        message = nil
        defer { isRestoring = false }
        switch await coordinator.restore(source: .settings) {
        case .restored, .purchased: message = UnlockCopy.restored
        case .restoreFoundNothing: message = UnlockCopy.nothingToRestore
        case .restoreFailed(let category), .purchaseFailed(let category): message = UnlockCopy.message(for: category)
        case .pending, .cancelled, .busy: break
        }
    }
}
