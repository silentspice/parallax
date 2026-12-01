//
//  RecordingAnalyticsSink.swift
//  ParallaxTestSupport
//
//  A sink that keeps what the app hands it (SSS-402), and the fixed
//  play-through whose events the open seam and the studio's sink must both
//  pass on exactly as they were before the move.
//

import Foundation
import NetrekProtocol
import SwiftUI
import XCTest
@testable import Parallax
import SinglePlayerAPI

/// Keeps every event the app sends through the seam, as "name key=value ..." lines.
final class RecordingAnalyticsSink: AnalyticsSink, @unchecked Sendable {
    private let lock = NSLock()
    private var _lines: [String] = []
    var lines: [String] { lock.withLock { _lines } }

    func send(_ name: String, parameters: [String: String]) {
        let line = SignalPlayThrough.line(name, parameters)
        lock.withLock { _lines.append(line) }
    }

    @MainActor
    func settingView(accent: Color, privacyPage: WebLink?) -> AnyView { AnyView(Text("Recording")) }
}

/// Launch, the server list, missions won, lost and taught, a Skirmish, and the unlock funnel
/// from a locked row to the first paid mission (SSS-402). Events go to `AppAnalytics.shared`.
@MainActor
enum SignalPlayThrough {

    /// What the play-through sends, one "name key=value ..." line per event, keys sorted.
    /// Recorded from the studio build before SSS-402 (ParallaxCoreTests/Analytics/SignalRecordingTests then).
    static let expected = """
        app_launched platform=macOS ship_art=classic
        play_online_chosen
        mission_started mission_id=fixture-free
        mission_completed deaths=2 mission_id=fixture-free seconds=95
        mission_started mission_id=fixture-free
        mission_failed deaths=3 mission_id=fixture-free seconds=40
        mission_started mission_id=fixture-tutorial
        tutorial_step_done mission_id=fixture-tutorial step=1
        tutorial_step_done mission_id=fixture-tutorial step=2
        skirmish_started difficulty=Advanced enemies=4 ship=DD team=Kazari
        unlock_locked_mission_seen mission_id=fixture-paid source=locked_row
        unlock_offer_shown source=locked_row
        unlock_offer_shown source=end_of_intermediate
        unlock_buy_tapped source=locked_row
        unlock_purchase_cancelled source=locked_row
        unlock_buy_tapped source=briefing
        unlock_purchase_failed reason=network source=briefing
        unlock_buy_tapped source=briefing
        unlock_purchase_failed reason=not_available source=briefing
        unlock_restore_tapped source=offer
        unlock_restore_result outcome=nothing_to_restore source=offer
        unlock_restore_tapped source=settings
        unlock_restore_result outcome=failed reason=network source=settings
        unlock_buy_tapped source=end_of_intermediate
        unlock_purchase_pending source=end_of_intermediate
        unlock_purchase_succeeded source=deferred
        unlock_restore_tapped source=settings
        unlock_restore_result outcome=restored source=settings
        first_paid_mission_started mission_id=fixture-paid via=purchase
        mission_started mission_id=fixture-paid
        """

    nonisolated static func line(_ name: String, _ parameters: [String: String]) -> String {
        ([name] + parameters.keys.sorted().map { "\($0)=\(parameters[$0]!)" }).joined(separator: " ")
    }

    /// Runs `launch` (which must report the launch with the Classic ship art chosen), then the rest.
    /// Leaves the ship art setting as it found it.
    static func run(in test: XCTestCase, launch: () -> Void) async {
        let savedShipArt = UserDefaults.standard.object(forKey: ShipArtSet.storageKey)
        UserDefaults.standard.set(ShipArtSet.classic.rawValue, forKey: ShipArtSet.storageKey)
        defer { UserDefaults.standard.set(savedShipArt, forKey: ShipArtSet.storageKey) }
        launch()

        let gameState = GameStateManager()
        gameState.gameScreen = .playOnline
        gameState.gameScreen = .playOnline
        gameState.gameScreen = .noServerSelected

        let free = MissionFixtures.basicMission(id: "fixture-free")
        var tutorial = MissionFixtures.basicMission(id: "fixture-tutorial")
        tutorial.tutorialSteps = [TutorialStep(prompt: "Speed up", controls: [.faster], trigger: .speedAtLeast(1)),
                                  TutorialStep(prompt: "Shields", controls: [.shields], trigger: .shieldsUp)]
        var paid = MissionFixtures.basicMission(id: "fixture-paid", difficulty: .advanced)
        paid.isPaid = true
        let provider = FakeSinglePlayerProvider(missions: [tutorial, free, paid],
                                                skirmish: MissionFixtures.basicMission(id: SkirmishConfig.missionID))
        let defaults = test.makeScratchDefaults()
        let catalog = MissionCatalog(defaults: defaults, provider: provider)
        catalog.resultsBannerDuration = .zero

        catalog.launchMission(free)
        catalog.missionStartTime = Date().addingTimeInterval(-95.5)
        catalog.completeMission(deaths: 2)
        catalog.endMission()
        catalog.launchMission(free)
        catalog.missionStartTime = Date().addingTimeInterval(-40.5)
        catalog.failMission(deaths: 3)
        catalog.endMission()

        catalog.launchMission(tutorial)
        catalog.updateTutorial(ShipSnapshot())
        catalog.updateTutorial(ShipSnapshot(speed: 1))
        catalog.updateTutorial(ShipSnapshot(speed: 1, shieldsUp: true))
        catalog.endMission()

        var skirmish = SkirmishConfig()
        skirmish.team = .kazari
        skirmish.ship = .destroyer
        skirmish.enemies = 4
        skirmish.difficulty = .advanced
        catalog.launchSkirmish(skirmish)
        catalog.endMission()

        // The unlock funnel, through the app's own coordinator and offer card.
        let seen = LockedMissionSeenTracker()
        seen.seen(missionID: paid.id, source: .lockedRow)
        seen.seen(missionID: paid.id, source: .briefing)

        let store = FakeUnlockStore()
        let coordinator = UnlockCoordinator(store: store, record: UnlockFunnelRecord(defaults: defaults))
        await UnlockOfferModel(source: .lockedRow, coordinator: coordinator).appear()
        await UnlockOfferModel(source: .endOfIntermediate, coordinator: coordinator).appear()
        store.purchaseOutcome = .failed(.cancelled)
        _ = await coordinator.buy(source: .lockedRow)
        store.purchaseOutcome = .failed(.network)
        _ = await coordinator.buy(source: .briefing)
        store.purchaseOutcome = .failed(.notAvailable)
        _ = await coordinator.buy(source: .briefing)
        store.restoreOutcome = .restoreFoundNothing
        _ = await coordinator.restore(source: .offer)
        store.restoreOutcome = .failed(.network)
        _ = await coordinator.restore(source: .settings)
        // Ask to Buy, then the approval arrives on its own.
        store.purchaseOutcome = .failed(.pending)
        _ = await coordinator.buy(source: .endOfIntermediate)
        store.setUnlocked(true)
        store.restoreOutcome = .restored
        _ = await coordinator.restore(source: .settings)

        catalog.bind(to: store)
        catalog.launchMission(paid)
        catalog.endMission()
    }
}
