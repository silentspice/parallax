//
//  AnalyticsEventTests.swift
//  ParallaxCoreTests
//
//  The events keep the privacy policy's promises (SSS-222), checked in the open
//  repo because the events are open code (SSS-402): every property is one the
//  app defines, built from its own fixed values, never text a player typed or a
//  server sent. What the studio's sink does with them (the off switch, debug
//  builds) is tested in ParallaxMissions/AppTests.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

private final class SpyAnalytics: AnalyticsServiceProtocol {
    var events: [AnalyticsEvent] = []
    func track(_ event: AnalyticsEvent) { events.append(event) }
}

@MainActor
final class AnalyticsPayloadTests: XCTestCase {

    /// One of every event, with the most revealing values the app can give.
    private let everyEvent: [AnalyticsEvent] = [
        .appLaunched(platform: AnalyticsEvent.platform, shipArt: .classic),
        .missionStarted(missionID: "first-steps"),
        .missionCompleted(missionID: "combat-start", deaths: 2, seconds: 95),
        .missionFailed(missionID: "skirmish", deaths: 3, seconds: 40),
        .skirmishStarted(team: .roman, ship: .scout, enemies: 4, difficulty: .advanced),
        .tutorialStepDone(missionID: "second-steps", step: 1),
        .playOnlineChosen,
        .unlockLockedMissionSeen(missionID: "paid-first", source: .lockedRow),
        .unlockLockedMissionSeen(missionID: "paid-first", source: .briefing),
        .unlockOfferShown(.lockedRow),
        .unlockOfferShown(.endOfIntermediate),
        .unlockOfferShown(.briefing),
        .unlockBuyTapped(.briefing),
        .unlockPurchaseSucceeded(.lockedRow),
        .unlockPurchaseSucceeded(.deferred),
        .unlockPurchasePending(.endOfIntermediate),
        .unlockPurchaseCancelled(.endOfIntermediate),
        .unlockPurchaseFailed(.briefing, reason: .network),
        .unlockRestoreTapped(.settings),
        .unlockRestoreTapped(.offer),
        .unlockRestoreResult(.restored, source: .settings),
        .unlockRestoreResult(.failed, source: .offer, reason: .network),
        .firstPaidMissionStarted(missionID: "paid-first", via: .purchase),
    ]

    private let allowedKeys: Set = ["platform", "mission_id", "deaths", "seconds",
                                    "team", "ship", "enemies", "difficulty", "step", "ship_art",
                                    "source", "reason", "outcome", "via"]

    func testEveryProperty_IsOneTheAppDefines() {
        for event in everyEvent {
            XCTAssertTrue(Set(event.properties.keys).isSubset(of: allowedKeys), "\(event.name): \(event.properties)")
        }
    }

    /// Every value is a short token with no spaces: a number, an id, an enum's value or a platform's
    /// name. Text a player typed, chat or a server's name would have spaces or punctuation.
    func testEveryValue_IsAShortTokenWithNoSpaces() {
        for event in everyEvent {
            for (key, value) in event.properties {
                XCTAssertNotNil(value.range(of: "^[A-Za-z0-9_.-]{1,40}$", options: .regularExpression),
                                "\(event.name).\(key) = \(value)")
            }
        }
    }

    func testEveryEventName_IsSnakeCase() {
        for event in everyEvent {
            XCTAssertNotNil(event.name.range(of: "^[a-z_]+$", options: .regularExpression), event.name)
        }
    }

    // That the unlock events carry the real paid missions' ids is held in ParallaxMissions/AppTests
    // (StudioWordingTests.testTheUnlockEventsCarryThePaidMissionsIDs, SSS-401): the open tree names none.

    func testTheUnlockFunnel_HasFixedNamesAndFields() {
        XCTAssertEqual(AnalyticsEvent.unlockLockedMissionSeen(missionID: "paid-first", source: .briefing).name,
                       "unlock_locked_mission_seen")
        XCTAssertEqual(AnalyticsEvent.unlockLockedMissionSeen(missionID: "paid-first", source: .briefing).properties,
                       ["mission_id": "paid-first", "source": "briefing"])
        XCTAssertEqual(AnalyticsEvent.unlockOfferShown(.lockedRow).name, "unlock_offer_shown")
        XCTAssertEqual(AnalyticsEvent.unlockOfferShown(.lockedRow).properties, ["source": "locked_row"])
        XCTAssertEqual(AnalyticsEvent.unlockOfferShown(.endOfIntermediate).properties, ["source": "end_of_intermediate"])
        XCTAssertEqual(AnalyticsEvent.unlockOfferShown(.briefing).properties, ["source": "briefing"])
        XCTAssertEqual(AnalyticsEvent.unlockBuyTapped(.briefing).name, "unlock_buy_tapped")
        XCTAssertEqual(AnalyticsEvent.unlockBuyTapped(.briefing).properties, ["source": "briefing"])
        XCTAssertEqual(AnalyticsEvent.unlockPurchaseSucceeded(.lockedRow).name, "unlock_purchase_succeeded")
        XCTAssertEqual(AnalyticsEvent.unlockPurchaseSucceeded(.deferred).properties, ["source": "deferred"])
        XCTAssertEqual(AnalyticsEvent.unlockPurchasePending(.briefing).name, "unlock_purchase_pending")
        XCTAssertEqual(AnalyticsEvent.unlockPurchasePending(.briefing).properties, ["source": "briefing"])
        XCTAssertEqual(AnalyticsEvent.unlockPurchaseCancelled(.briefing).name, "unlock_purchase_cancelled")
        XCTAssertEqual(AnalyticsEvent.unlockPurchaseCancelled(.briefing).properties, ["source": "briefing"])
        XCTAssertEqual(AnalyticsEvent.unlockPurchaseFailed(.briefing, reason: .notAvailable).name, "unlock_purchase_failed")
        XCTAssertEqual(AnalyticsEvent.unlockPurchaseFailed(.briefing, reason: .notAvailable).properties,
                       ["source": "briefing", "reason": "not_available"])
        // Restore has two entry points (SSS-329), so both events say which.
        XCTAssertEqual(AnalyticsEvent.unlockRestoreTapped(.settings).name, "unlock_restore_tapped")
        XCTAssertEqual(AnalyticsEvent.unlockRestoreTapped(.settings).properties, ["source": "settings"])
        XCTAssertEqual(AnalyticsEvent.unlockRestoreTapped(.offer).properties, ["source": "offer"])
        XCTAssertEqual(AnalyticsEvent.unlockRestoreResult(.nothingToRestore, source: .offer).name, "unlock_restore_result")
        XCTAssertEqual(AnalyticsEvent.unlockRestoreResult(.nothingToRestore, source: .offer).properties,
                       ["outcome": "nothing_to_restore", "source": "offer"])
        XCTAssertEqual(AnalyticsEvent.unlockRestoreResult(.failed, source: .settings, reason: .network).properties,
                       ["outcome": "failed", "source": "settings", "reason": "network"])
        XCTAssertEqual(AnalyticsEvent.firstPaidMissionStarted(missionID: "paid-first", via: .restore).name,
                       "first_paid_mission_started")
        XCTAssertEqual(AnalyticsEvent.firstPaidMissionStarted(missionID: "paid-first", via: .restore).properties,
                       ["mission_id": "paid-first", "via": "restore"])
    }

    func testARestoreResult_OnlyCarriesAReasonWhenItFailed() {
        XCTAssertEqual(AnalyticsEvent.unlockRestoreResult(.restored, source: .settings, reason: .network).properties,
                       ["outcome": "restored", "source": "settings"])
    }

    func testTheUnlockEnums_AreExactlyTheDocumentedValues() {
        XCTAssertEqual(Set(UnlockOfferSource.allCases.map(\.rawValue)),
                       ["locked_row", "end_of_intermediate", "briefing", "deferred"])
        XCTAssertEqual(Set(UnlockFailureCategory.allCases.map(\.rawValue)),
                       ["network", "not_available", "unverified", "other"])
        XCTAssertEqual(Set(UnlockRestoreOutcome.allCases.map(\.rawValue)),
                       ["restored", "nothing_to_restore", "failed"])
        XCTAssertEqual(Set(UnlockAcquisition.allCases.map(\.rawValue)), ["purchase", "restore", "other"])
        XCTAssertEqual(Set(UnlockRestoreSource.allCases.map(\.rawValue)), ["offer", "settings"])
    }

    func testLockedMissionSeen_IsReportedOncePerMissionPerSession() {
        let spy = SpyAnalytics()
        let tracker = LockedMissionSeenTracker(service: spy)

        tracker.seen(missionID: "paid-first", source: .lockedRow)
        tracker.seen(missionID: "paid-first", source: .briefing)
        tracker.seen(missionID: "paid-second", source: .lockedRow)

        XCTAssertEqual(spy.events, [.unlockLockedMissionSeen(missionID: "paid-first", source: .lockedRow),
                                    .unlockLockedMissionSeen(missionID: "paid-second", source: .lockedRow)])
    }
}

@MainActor
final class MissionAnalyticsTests: XCTestCase {

    private var spy: SpyAnalytics!
    private var saved: AnalyticsServiceProtocol!

    override func setUp() {
        super.setUp()
        saved = AppAnalytics.shared
        spy = SpyAnalytics()
        AppAnalytics.shared = spy
    }

    override func tearDown() {
        AppAnalytics.shared = saved
        super.tearDown()
    }

    func testLaunchingAndFinishingAMission_AreReported() {
        let catalog = makeCatalog()
        let mission = MissionFixtures.basicMission(id: "analytics-test")

        catalog.launchMission(mission)
        catalog.completeMission(deaths: 1)

        XCTAssertEqual(spy.events.first, .missionStarted(missionID: "analytics-test"))
        guard case .missionCompleted(let id, let deaths, _)? = spy.events.last else {
            return XCTFail("no mission_completed: \(spy.events)")
        }
        XCTAssertEqual(id, "analytics-test")
        XCTAssertEqual(deaths, 1)
        catalog.endMission()
    }

    func testAFailedMission_IsReported() {
        let catalog = makeCatalog()
        catalog.launchMission(MissionFixtures.basicMission(id: "analytics-fail"))

        catalog.failMission(deaths: 2)

        guard case .missionFailed(let id, let deaths, _)? = spy.events.last else {
            return XCTFail("no mission_failed: \(spy.events)")
        }
        XCTAssertEqual(id, "analytics-fail")
        XCTAssertEqual(deaths, 2)
        catalog.endMission()
    }

    func testASkirmish_IsReportedWithItsSetup() {
        let catalog = makeCatalog(provider: FakeSinglePlayerProvider(
            skirmish: MissionFixtures.basicMission(id: SkirmishConfig.missionID)))
        var config = SkirmishConfig()
        config.team = .kazari
        config.ship = .destroyer

        catalog.launchSkirmish(config)

        guard case .skirmishStarted(let team, let ship, _, _)? = spy.events.first else {
            return XCTFail("no skirmish_started: \(spy.events)")
        }
        XCTAssertEqual(team, .kazari)
        XCTAssertEqual(ship, .destroyer)
        catalog.endMission()
    }

    func testOpeningTheServerList_IsReportedOnce() {
        let stateManager = GameStateManager()

        stateManager.gameScreen = .playOnline
        stateManager.gameScreen = .playOnline
        stateManager.gameScreen = .noServerSelected

        XCTAssertEqual(spy.events, [.playOnlineChosen])
    }
}
