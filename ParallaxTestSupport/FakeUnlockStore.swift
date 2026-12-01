//
//  FakeUnlockStore.swift
//  ParallaxTestSupport
//
//  A hand-driven UnlockStoring for tests that need an entitlement but no StoreKit.
//

import Combine
import Foundation
@testable import Parallax

@MainActor
final class FakeUnlockStore: UnlockStoring {
    private let subject: CurrentValueSubject<Bool, Never>
    private let outcomes = PassthroughSubject<UnlockOutcome, Never>()
    var isUnlocked: Bool { subject.value }
    var productInfo: UnlockProductInfo?
    var isUnlockedPublisher: AnyPublisher<Bool, Never> { subject.removeDuplicates().eraseToAnyPublisher() }
    var outcomePublisher: AnyPublisher<UnlockOutcome, Never> { outcomes.eraseToAnyPublisher() }
    private(set) var purchaseCalls = 0
    private(set) var restoreCalls = 0
    private(set) var refreshCalls = 0

    /// What the next purchase() and restore() end in, as the real store
    /// reports them. A success also unlocks.
    var purchaseOutcome: UnlockOutcome = .failed(.cancelled)
    var restoreOutcome: UnlockOutcome = .restoreFoundNothing
    /// The product refresh() finds; nil leaves productInfo as it is.
    var productAfterRefresh: UnlockProductInfo?
    /// When true, purchase() waits for finishHeldPurchase(), like a payment
    /// sheet left open.
    var holdsPurchase = false
    private var heldPurchase: CheckedContinuation<Void, Never>?

    init(isUnlocked: Bool = false) { subject = CurrentValueSubject(isUnlocked) }

    func setUnlocked(_ value: Bool) { subject.send(value) }

    /// An outcome nobody here asked for, as another screen's call would send.
    func send(_ outcome: UnlockOutcome) { outcomes.send(outcome) }

    func finishHeldPurchase() {
        heldPurchase?.resume()
        heldPurchase = nil
    }

    func refresh() async {
        refreshCalls += 1
        if let productAfterRefresh { productInfo = productAfterRefresh }
    }

    func reverify() async {}

    private var isProcessing = false

    @discardableResult
    func purchase() async -> UnlockOutcome {
        purchaseCalls += 1
        guard !isProcessing else { return report(.failed(.busy)) }
        isProcessing = true
        defer { isProcessing = false }
        if holdsPurchase {
            await withCheckedContinuation { heldPurchase = $0 }
        }
        if purchaseOutcome == .purchased { setUnlocked(true) }
        return report(purchaseOutcome)
    }

    @discardableResult
    func restore() async -> UnlockOutcome {
        restoreCalls += 1
        guard !isProcessing else { return report(.failed(.busy)) }
        isProcessing = true
        defer { isProcessing = false }
        if restoreOutcome == .restored { setUnlocked(true) }
        return report(restoreOutcome)
    }

    private func report(_ outcome: UnlockOutcome) -> UnlockOutcome {
        outcomes.send(outcome)
        return outcome
    }
}

/// Records what would be sent, for the unlock funnel tests.
final class FunnelSpy: AnalyticsServiceProtocol {
    var events: [AnalyticsEvent] = []
    func track(_ event: AnalyticsEvent) { events.append(event) }
}
