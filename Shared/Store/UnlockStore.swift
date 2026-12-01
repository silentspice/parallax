//
//  UnlockStore.swift
//  Parallax
//
//  The one-time "Advanced & Expert Missions" unlock (SSS-328), StoreKit 2
//  only. The store decides and a small backend talks to StoreKit, so tests drive the
//  decisions with a fake and a few tests run the real backend against
//  ../ParallaxMissions/Config/Parallax.storekit.
//
//  Safe to open-source: the public build has no paid missions, so patching
//  the entitlement unlocks nothing.
//

import Foundation
import Combine
import os
import StoreKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The product, in one place. Price always comes from `Product.displayPrice`.
nonisolated enum UnlockProduct {
    static let id = StudioConfig.current.unlockProductID
}

struct UnlockProductInfo: Equatable {
    let displayName: String
    let displayPrice: String
}

/// Why a purchase or restore did not end in an unlock. A bounded set of our
/// own values (never StoreKit's error text), ready for analytics (SSS-330).
enum UnlockFailureReason: String, Equatable {
    case cancelled, pending, network, notAvailable, unverified, other
    /// The call was turned away because another purchase or restore is
    /// still running. Not a real failure: nothing to show or count.
    case busy
}

/// What a purchase or restore ended in. SSS-329 hooks this to show messages
/// and SSS-330 to send funnel events. Every call to `purchase()` and
/// `restore()` returns exactly one outcome (and sends it on
/// `outcomePublisher`), including a call that is turned away because
/// another one is still running: that is `.failed(.busy)`.
enum UnlockOutcome: Equatable {
    case purchased
    case restored
    case restoreFoundNothing
    case failed(UnlockFailureReason)
}

enum UnlockPurchaseResult: Equatable {
    case purchased, cancelled, pending, unverified
    /// A result this app does not know (a newer StoreKit case).
    case unknown
}

enum UnlockTransactionUpdate: Equatable {
    /// A verified transaction for the product arrived: true if it grants,
    /// false if it was revoked or refunded. A revocation is never taken at
    /// face value: with Family Sharing the player can hold a second, own
    /// purchase, so the store re-reads all current entitlements.
    case entitled(Bool)
}

/// What the app and the mission catalog need from a store.
@MainActor
protocol UnlockStoring: AnyObject {
    var isUnlocked: Bool { get }
    var productInfo: UnlockProductInfo? { get }
    /// The entitlement now, then every change. Any number of listeners.
    var isUnlockedPublisher: AnyPublisher<Bool, Never> { get }
    /// Every purchase or restore ending. Any number of listeners.
    var outcomePublisher: AnyPublisher<UnlockOutcome, Never> { get }
    func refresh() async
    func reverify() async
    /// One call runs at a time; a call made meanwhile returns `.failed(.busy)`.
    @discardableResult func purchase() async -> UnlockOutcome
    @discardableResult func restore() async -> UnlockOutcome
}

/// The StoreKit calls, behind a protocol so the store's decisions are testable.
@MainActor
protocol UnlockBackend: AnyObject {
    func loadProduct() async throws -> UnlockProductInfo?
    func purchase() async throws -> UnlockPurchaseResult
    func sync() async throws
    /// The device's answer: true if a verified, unrevoked transaction for
    /// the product is in the current entitlements, false if the list was read
    /// in full without one, nil if StoreKit could not give a trustworthy
    /// answer (the store then keeps what it knew).
    func currentEntitlement() async -> Bool?
    func updates() -> AsyncStream<UnlockTransactionUpdate>
}

@MainActor
final class UnlockStore: ObservableObject, UnlockStoring {
    /// Persisted so a cold start with no network still knows the answer.
    /// Pinned by a test: renaming it would drop returning buyers' entitlement offline.
    private static let cacheKey = "entitlement.advancedMissionsUnlocked"

    @Published private(set) var isUnlocked: Bool
    @Published private(set) var productInfo: UnlockProductInfo?
    @Published private(set) var isProcessing = false

    var isUnlockedPublisher: AnyPublisher<Bool, Never> { $isUnlocked.removeDuplicates().eraseToAnyPublisher() }
    var outcomePublisher: AnyPublisher<UnlockOutcome, Never> { outcomes.eraseToAnyPublisher() }
    /// A single-listener convenience over `outcomePublisher`, for simple callers.
    var onOutcome: ((UnlockOutcome) -> Void)?

    private let outcomes = PassthroughSubject<UnlockOutcome, Never>()
    private let backend: UnlockBackend
    private let defaults: UserDefaults
    private var updatesTask: Task<Void, Never>?
    private var foregroundObserver: NSObjectProtocol?
    private var hasStarted = false
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "parallax",
                                category: "unlock")

    /// The notification that says the app came to the front, on this platform.
    nonisolated static var platformForegroundNotification: Notification.Name? {
        #if canImport(UIKit)
        UIApplication.didBecomeActiveNotification
        #elseif canImport(AppKit)
        NSApplication.didBecomeActiveNotification
        #else
        nil
        #endif
    }

    private let foregroundNotification: Notification.Name?

    /// StoreKit's entitlement list can read empty for a few tenths of a
    /// second while it takes in a transaction or rebuilds after
    /// AppStore.sync(), even with the purchase on the device (SSS-246,
    /// SSS-331). So before Restore says "nothing" or a re-check locks an
    /// unlocked player, the list is read again after each of these waits:
    /// about 1.5 s in all, three times the longest empty moment seen.
    static let rereadDelays: [TimeInterval] = [0.3, 0.5, 0.7]
    private let rereadDelays: [TimeInterval]

    init(
        backend: UnlockBackend? = nil,
        defaults: UserDefaults = .standard,
        foregroundNotification: Notification.Name? = UnlockStore.platformForegroundNotification,
        rereadDelays: [TimeInterval] = UnlockStore.rereadDelays
    ) {
        self.backend = backend ?? StoreKitUnlockBackend()
        self.defaults = defaults
        self.foregroundNotification = foregroundNotification
        self.rereadDelays = rereadDelays
        self.isUnlocked = defaults.bool(forKey: Self.cacheKey)
    }

    deinit {
        updatesTask?.cancel()
        if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }
    }

    /// The store the app uses. Tests build their own with a fake backend.
    static let shared: UnlockStore = {
        #if DEBUG
        if let stub = StubUnlockBackend.fromLaunchArguments() { return UnlockStore(backend: stub) }
        #endif
        return UnlockStore()
    }()

    /// App launch, safe to call from any window or scene any number of
    /// times: the catalog follows the shared store (once per catalog) and
    /// the store starts once per process. Test hosts skip StoreKit; they
    /// drive their own stores.
    ///
    /// The funnel's coordinator is started before the store reads StoreKit,
    /// so an Ask to Buy approval found at launch is counted (and known as a
    /// purchase before the first paid mission starts).
    static func launch(
        catalog: MissionCatalog,
        store: UnlockStore = .shared,
        startsStoreKit: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
        startCoordinator: @MainActor () -> Void = { _ = UnlockCoordinator.shared }
    ) async {
        catalog.bind(to: store)
        // Nothing to buy without a paid mission: the open build (SSS-334).
        guard startsStoreKit, catalog.availability.showsUnlock else { return }
        startCoordinator()
        await store.start()
    }

    /// Start once: listen for transactions (refunds, Ask to Buy approvals,
    /// purchases on another device), re-check whenever the app comes to the
    /// front, and read the product and entitlement. Later calls do nothing.
    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        startListening()
        if let name = foregroundNotification {
            foregroundObserver = NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in await self?.reverify() }
            }
        }
        await refresh()
    }

    func startListening() {
        guard updatesTask == nil else { return }
        let stream = backend.updates()
        updatesTask = Task { [weak self] in
            for await update in stream {
                guard let self else { return }
                switch update {
                case .entitled(true): self.setUnlocked(true)
                case .entitled(false): await self.reverify()
                }
            }
        }
    }

    /// Reload the product, then reconcile the entitlement with StoreKit.
    func refresh() async {
        do {
            productInfo = try await backend.loadProduct()
        } catch {
            logger.error("product load failed: \(error.localizedDescription, privacy: .public)")
        }
        await reverify()
    }

    /// Reconcile the entitlement with what StoreKit holds now, in both
    /// directions: a refund while the app was closed locks the missions at
    /// the next launch. If StoreKit can't give a trustworthy answer the
    /// cached one stands, so a paying player offline is never locked out,
    /// and an empty read only locks once the rereads agree.
    ///
    /// Skipped while a purchase or restore runs: that call gives the answer.
    /// On a device AppStore.sync() and the payment sheet ask for the Apple
    /// Account, so the app comes back to the front mid-call and would read
    /// the list while the sync is rebuilding it (SSS-331).
    func reverify() async {
        guard !isProcessing else { return }
        guard var answer = await backend.currentEntitlement() else { return }
        if !answer && isUnlocked {
            for delay in rereadDelays {
                await Self.wait(delay)
                guard let again = await backend.currentEntitlement() else { return }
                if again { answer = true; break }
            }
        }
        guard !isProcessing else { return }
        setUnlocked(answer)
    }

    @discardableResult
    func purchase() async -> UnlockOutcome {
        guard !isProcessing else { return report(.failed(.busy)) }
        isProcessing = true
        defer { isProcessing = false }
        if productInfo == nil {
            // The launch load may have failed offline; try once more.
            do {
                productInfo = try await backend.loadProduct()
            } catch {
                logger.error("product load failed: \(error.localizedDescription, privacy: .public)")
                return report(.failed(Self.reason(for: error)))
            }
        }
        guard productInfo != nil else { return report(.failed(.notAvailable)) }
        do {
            switch try await backend.purchase() {
            case .purchased:
                setUnlocked(true)
                return report(.purchased)
            case .cancelled: return report(.failed(.cancelled))
            case .pending: return report(.failed(.pending))
            case .unverified: return report(.failed(.unverified))
            case .unknown: return report(.failed(.other))
            }
        } catch {
            logger.error("purchase threw: \(error.localizedDescription, privacy: .public)")
            return report(.failed(Self.reason(for: error)))
        }
    }

    @discardableResult
    func restore() async -> UnlockOutcome {
        guard !isProcessing else { return report(.failed(.busy)) }
        isProcessing = true
        defer { isProcessing = false }
        // Right after AppStore.sync() StoreKit's entitlement list can read
        // empty for a few tenths of a second while it is rebuilt (SSS-246,
        // SSS-331). So a purchase seen on either side of the sync is a
        // purchase, and a list without it is read again a few times before
        // Restore says it found nothing.
        var answer = await backend.currentEntitlement()
        do {
            try await backend.sync()
        } catch {
            logger.error("restore threw: \(error.localizedDescription, privacy: .public)")
            return report(.failed(Self.reason(for: error)))
        }
        if answer != true { answer = await backend.currentEntitlement() }
        var sawNothing = answer == false
        for delay in rereadDelays where answer != true {
            await Self.wait(delay)
            answer = await backend.currentEntitlement()
            if answer == false { sawNothing = true }
        }
        if answer == true {
            setUnlocked(true)
            return report(.restored)
        }
        // Never lock here: a player who was unlocked stays unlocked. A
        // refund is found by the launch and foreground re-checks.
        return report(sawNothing ? .restoreFoundNothing : .failed(.network))
    }

    private static func wait(_ seconds: TimeInterval) async {
        guard seconds > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    @discardableResult
    private func report(_ outcome: UnlockOutcome) -> UnlockOutcome {
        outcomes.send(outcome)
        onOutcome?(outcome)
        return outcome
    }

    private func setUnlocked(_ value: Bool) {
        guard value != isUnlocked else { return }
        isUnlocked = value
        defaults.set(value, forKey: Self.cacheKey)
    }

    /// Maps a thrown error to our bounded reasons; never forwards its text.
    static func reason(for error: Error) -> UnlockFailureReason {
        switch error {
        case let storeKit as StoreKitError:
            switch storeKit {
            case .userCancelled: return .cancelled
            case .networkError: return .network
            case .notAvailableInStorefront: return .notAvailable
            default: return .other
            }
        case let purchase as Product.PurchaseError:
            switch purchase {
            case .productUnavailable: return .notAvailable
            default: return .other
            }
        case is URLError:
            return .network
        default:
            return .other
        }
    }
}

// MARK: - StoreKit 2 backend

@MainActor
final class StoreKitUnlockBackend: UnlockBackend {
    private var product: Product?

    init() {}

    func loadProduct() async throws -> UnlockProductInfo? {
        product = try await Product.products(for: [UnlockProduct.id]).first
        return product.map { UnlockProductInfo(displayName: $0.displayName, displayPrice: $0.displayPrice) }
    }

    func purchase() async throws -> UnlockPurchaseResult {
        guard let product else { throw StoreKitError.notAvailableInStorefront }
        switch try await product.purchase() {
        case .success(.verified(let transaction)):
            await transaction.finish()
            return .purchased
        case .success(.unverified(let transaction, _)):
            await transaction.finish()
            return .unverified
        case .userCancelled: return .cancelled
        case .pending: return .pending
        @unknown default: return .unknown
        }
    }

    func sync() async throws {
        try await AppStore.sync()
    }

    /// Reads the whole current-entitlements list. An unverified entry for
    /// the product makes the answer untrustworthy (nil), not "no".
    func currentEntitlement() async -> Bool? {
        var sawUnverified = false
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction):
                if transaction.productID == UnlockProduct.id, transaction.revocationDate == nil { return true }
            case .unverified(let transaction, _):
                if transaction.productID == UnlockProduct.id { sawUnverified = true }
            }
        }
        return sawUnverified ? nil : false
    }

    nonisolated func updates() -> AsyncStream<UnlockTransactionUpdate> {
        AsyncStream { continuation in
            let task = Task {
                for await result in Transaction.updates {
                    // Finish every transaction the system hands over, so it
                    // is not redelivered; grant only from verified ones.
                    switch result {
                    case .verified(let transaction):
                        await transaction.finish()
                        if transaction.productID == UnlockProduct.id {
                            continuation.yield(.entitled(transaction.revocationDate == nil))
                        }
                    case .unverified(let transaction, _):
                        await transaction.finish()
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

#if DEBUG
// MARK: - Debug stand-in

/// A stand-in for StoreKit in a DEBUG build started outside Xcode (a
/// simulator screenshot run), where Parallax.storekit is not loaded
/// and no product comes back. Launch with `-stubUnlockStore buy` (Buy goes
/// through), `pending` (Ask to Buy), `fail` (no network) or `noprice` (Buy
/// goes through and the button shows no price, for screenshots that must
/// not carry one). Its price label is plainly not a price, and what it
/// "sells" lasts until the app quits.
@MainActor
final class StubUnlockBackend: UnlockBackend {
    enum Mode: String { case buy, pending, fail, noprice }
    private let mode: Mode
    private var owned = false

    init(mode: Mode) { self.mode = mode }

    static func fromLaunchArguments() -> StubUnlockBackend? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-stubUnlockStore"), arguments.indices.contains(flag + 1),
              let mode = Mode(rawValue: arguments[flag + 1]) else { return nil }
        return StubUnlockBackend(mode: mode)
    }

    func loadProduct() async throws -> UnlockProductInfo? {
        UnlockProductInfo(displayName: "Advanced & Expert Missions",
                          displayPrice: mode == .noprice ? "" : "0.00 (stub)")
    }

    func purchase() async throws -> UnlockPurchaseResult {
        try? await Task.sleep(nanoseconds: 800_000_000)
        switch mode {
        case .buy, .noprice:
            owned = true
            return .purchased
        case .pending: return .pending
        case .fail: throw URLError(.notConnectedToInternet)
        }
    }

    func sync() async throws {
        if mode == .fail { throw URLError(.notConnectedToInternet) }
    }

    func currentEntitlement() async -> Bool? { owned }

    nonisolated func updates() -> AsyncStream<UnlockTransactionUpdate> {
        AsyncStream { _ in }
    }
}
#endif
