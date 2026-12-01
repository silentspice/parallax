//
//  Analytics.swift
//  Parallax
//
//  The events the app reports (SSS-222, SSS-330) and the seam they go through
//  (SSS-402). Every event's properties are built from the app's own fixed
//  values (mission ids, enum cases, numbers), never from text a player typed
//  or a server sent. The app sends nothing itself: `AppAnalytics.start(sink:)`
//  hands the events to the provider's `AnalyticsSink`, and the open build has
//  none, so its events go nowhere.
//

import Foundation
import NetrekProtocol
import SinglePlayerAPI
import SwiftUI

/// Where the player saw the unlock offer (SSS-330).
enum UnlockOfferSource: String, Equatable, CaseIterable {
    /// A locked Advanced or Expert row in the mission list.
    case lockedRow = "locked_row"
    /// The offer shown when the last Intermediate mission is finished.
    case endOfIntermediate = "end_of_intermediate"
    /// The read-only briefing of a locked mission.
    case briefing
    /// No screen: the purchase finished later, through Transaction.updates
    /// (an Ask to Buy approval, or a buy made on another device).
    case deferred
}

/// Why a purchase or restore failed, as one of our own categories. Never
/// StoreKit's error text. A cancel and an Ask to Buy wait are their own
/// events, not reasons, so the store's `UnlockFailureReason` maps to this
/// with those two left out.
enum UnlockFailureCategory: String, Equatable, CaseIterable {
    case network
    /// The product could not be loaded or is not for sale.
    case notAvailable = "not_available"
    /// The purchase came back but did not verify.
    case unverified
    case other
}

/// What Restore Purchases found.
enum UnlockRestoreOutcome: String, Equatable, CaseIterable {
    case restored
    case nothingToRestore = "nothing_to_restore"
    case failed
}

/// Where Restore Purchases was tapped (SSS-329).
enum UnlockRestoreSource: String, Equatable, CaseIterable {
    /// The unlock offer card.
    case offer
    /// Settings (Preferences on the Mac).
    case settings
}

/// How the player came to own the unlock when a paid mission first starts.
enum UnlockAcquisition: String, Equatable, CaseIterable {
    /// Bought on this install, in this app's own flow.
    case purchase
    /// Restore Purchases.
    case restore
    /// Family Sharing, a reinstall, a purchase made on another device.
    case other
}

/// What the app reports. Never add a case that carries free text.
///
/// The unlock funnel (SSS-330) is the `unlock...` cases
/// and `firstPaidMissionStarted`. The store and the locked-mission UI call,
/// for example: `AppAnalytics.shared.track(.unlockOfferShown(.lockedRow))`.
/// Each case's comment says when to call it.
enum AnalyticsEvent: Equatable {
    /// shipArt is the ship art set on at launch (ShipArt.swift).
    case appLaunched(platform: String, shipArt: ShipArtSet)
    case missionStarted(missionID: String)
    case missionCompleted(missionID: String, deaths: Int, seconds: Int)
    case missionFailed(missionID: String, deaths: Int, seconds: Int)
    case skirmishStarted(team: Team, ship: ShipType, enemies: Int, difficulty: MissionDifficulty)
    case tutorialStepDone(missionID: String, step: Int)
    case playOnlineChosen
    /// A locked paid mission was seen, on its row (.lockedRow) or its
    /// briefing (.briefing). Send it through `LockedMissionSeenTracker`,
    /// which reports each mission once per app session.
    case unlockLockedMissionSeen(missionID: String, source: UnlockOfferSource)
    /// The unlock offer appeared on screen, from where. Once per appearance.
    case unlockOfferShown(UnlockOfferSource)
    /// The player tapped Unlock or Buy, before the payment sheet.
    case unlockBuyTapped(UnlockOfferSource)
    /// The purchase went through and verified. When it arrives later through
    /// Transaction.updates (after Ask to Buy), pass `.deferred`.
    case unlockPurchaseSucceeded(UnlockOfferSource)
    /// The purchase is waiting for approval (Ask to Buy). Not a failure: a
    /// `unlock_purchase_succeeded` with source `deferred` may follow.
    case unlockPurchasePending(UnlockOfferSource)
    /// The player closed the payment sheet without buying.
    case unlockPurchaseCancelled(UnlockOfferSource)
    /// The purchase failed for a reason other than a cancel.
    case unlockPurchaseFailed(UnlockOfferSource, reason: UnlockFailureCategory)
    /// The player tapped Restore Purchases, on the offer card or in Settings.
    case unlockRestoreTapped(UnlockRestoreSource)
    /// Restore finished, with what it found and where it was tapped.
    /// The reason is only sent when the outcome is .failed.
    case unlockRestoreResult(UnlockRestoreOutcome, source: UnlockRestoreSource, reason: UnlockFailureCategory? = nil)
    /// The first time a paid mission is launched on this install, and how the
    /// player got the unlock. The caller keeps the "first" flag.
    case firstPaidMissionStarted(missionID: String, via: UnlockAcquisition)

    var name: String {
        switch self {
        case .appLaunched: return "app_launched"
        case .missionStarted: return "mission_started"
        case .missionCompleted: return "mission_completed"
        case .missionFailed: return "mission_failed"
        case .skirmishStarted: return "skirmish_started"
        case .tutorialStepDone: return "tutorial_step_done"
        case .playOnlineChosen: return "play_online_chosen"
        case .unlockLockedMissionSeen: return "unlock_locked_mission_seen"
        case .unlockOfferShown: return "unlock_offer_shown"
        case .unlockBuyTapped: return "unlock_buy_tapped"
        case .unlockPurchaseSucceeded: return "unlock_purchase_succeeded"
        case .unlockPurchasePending: return "unlock_purchase_pending"
        case .unlockPurchaseCancelled: return "unlock_purchase_cancelled"
        case .unlockPurchaseFailed: return "unlock_purchase_failed"
        case .unlockRestoreTapped: return "unlock_restore_tapped"
        case .unlockRestoreResult: return "unlock_restore_result"
        case .firstPaidMissionStarted: return "first_paid_mission_started"
        }
    }

    var properties: [String: String] {
        switch self {
        case .appLaunched(let platform, let shipArt):
            return ["platform": platform, "ship_art": shipArt.rawValue]
        case .missionStarted(let missionID):
            return ["mission_id": missionID]
        case .missionCompleted(let missionID, let deaths, let seconds),
             .missionFailed(let missionID, let deaths, let seconds):
            return ["mission_id": missionID, "deaths": String(deaths), "seconds": String(seconds)]
        case .skirmishStarted(let team, let ship, let enemies, let difficulty):
            return ["team": team.description, "ship": ship.description,
                    "enemies": String(enemies), "difficulty": difficulty.rawValue]
        case .tutorialStepDone(let missionID, let step):
            return ["mission_id": missionID, "step": String(step)]
        case .playOnlineChosen:
            return [:]
        case .unlockRestoreTapped(let source):
            return ["source": source.rawValue]
        case .unlockLockedMissionSeen(let missionID, let source):
            return ["mission_id": missionID, "source": source.rawValue]
        case .firstPaidMissionStarted(let missionID, let via):
            return ["mission_id": missionID, "via": via.rawValue]
        case .unlockOfferShown(let source), .unlockBuyTapped(let source),
             .unlockPurchaseSucceeded(let source), .unlockPurchasePending(let source),
             .unlockPurchaseCancelled(let source):
            return ["source": source.rawValue]
        case .unlockPurchaseFailed(let source, let reason):
            return ["source": source.rawValue, "reason": reason.rawValue]
        case .unlockRestoreResult(let outcome, let source, let reason):
            var properties = ["outcome": outcome.rawValue, "source": source.rawValue]
            if outcome == .failed, let reason { properties["reason"] = reason.rawValue }
            return properties
        }
    }

    /// The platform name for appLaunched.
    static var platform: String {
        #if os(tvOS)
        return "tvOS"
        #elseif os(macOS)
        return "macOS"
        #else
        return "iPadOS"
        #endif
    }
}

/// Reports `unlock_locked_mission_seen` once per mission per app session, so a
/// row scrolling on and off screen doesn't count again. Views call `seen`
/// from onAppear through `LockedMissionSeenTracker.shared`.
final class LockedMissionSeenTracker {
    private let service: AnalyticsServiceProtocol?
    private let lock = NSLock()
    private var reported: Set<String> = []

    /// Pass a service in tests; nil reports through `AppAnalytics.shared`.
    init(service: AnalyticsServiceProtocol? = nil) {
        self.service = service
    }

    static let shared = LockedMissionSeenTracker()

    func seen(missionID: String, source: UnlockOfferSource) {
        let isFirst = lock.withLock { reported.insert(missionID).inserted }
        guard isFirst else { return }
        (service ?? AppAnalytics.shared).track(.unlockLockedMissionSeen(missionID: missionID, source: source))
    }
}

protocol AnalyticsServiceProtocol {
    func track(_ event: AnalyticsEvent)
}

/// The default: previews and unit tests send nothing.
struct NoAnalytics: AnalyticsServiceProtocol {
    func track(_ event: AnalyticsEvent) {}
}

/// Hands each event to the provider's sink by name and parameters (SSS-402). The sink
/// decides whether and where it goes.
struct ForwardingAnalytics: AnalyticsServiceProtocol {
    let sink: any AnalyticsSink

    func track(_ event: AnalyticsEvent) {
        sink.send(event.name, parameters: event.properties)
    }
}

/// The process-wide service. Each app starts it at launch when its provider has a sink.
enum AppAnalytics {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _shared: AnalyticsServiceProtocol = NoAnalytics()

    static var shared: AnalyticsServiceProtocol {
        get { lock.withLock { _shared } }
        set { lock.withLock { _shared = newValue } }
    }

    /// At launch: send every event to the provider's sink from now on, if it has one (the
    /// open build has none, and then nothing changes). True when started.
    @MainActor @discardableResult
    static func start(provider: any SinglePlayerProvider) -> Bool {
        guard let sink = provider.analyticsSink else { return false }
        start(sink: sink)
        return true
    }

    /// Send every event to `sink` from now on, starting with the launch.
    static func start(sink: any AnalyticsSink) {
        shared = ForwardingAnalytics(sink: sink)
        shared.track(.appLaunched(platform: AnalyticsEvent.platform, shipArt: ShipArtSet.current))
    }
}

extension SinglePlayerProvider {
    /// The sink's Settings content, with the app's accent and the build's privacy page; nil, and
    /// no switch, when the provider has no sink (the open build). Every Settings screen shows this.
    var analyticsSettingView: AnyView? {
        analyticsSink?.settingView(accent: BrandColors.cyan, privacyPage: StudioConfig.current.privacyPage)
    }
}
