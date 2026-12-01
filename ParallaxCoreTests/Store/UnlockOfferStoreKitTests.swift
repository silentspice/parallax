//
//  UnlockOfferStoreKitTests.swift
//  ParallaxCoreTests
//
//  The whole unlock path against a StoreKit file written for the test (UnlockStoreKitTests.writeConfig) (SSS-329): the
//  offer shows StoreKit's price, Buy goes through, the first paid mission's briefing
//  opens with its hint, and the first paid launch reports "purchase".
//
//  Run with TEST_RUNNER_UNLOCK_SHOTS=1 to also save pictures of the real
//  views at each step (the Mac's look, with the StoreKit price). The test
//  host is sandboxed, so they go to its temporary folder; the log prints
//  the path after "UNLOCK_SHOTS".
//

import StoreKit
import StoreKitTest
import SwiftUI
import XCTest
@testable import Parallax
import SinglePlayerAPI

/// An extension of UnlockStoreKitTests, not a class of its own: XCTest runs
/// each class in whichever parallel test-host process is free, and every
/// SKTestSession in those processes drives the one StoreKit test store. One
/// class's setUp (resetToDefaultState, clearTransactions) then wiped the
/// purchase another process had just made (SSS-246). One class runs its
/// tests one after another in one process.
extension UnlockStoreKitTests {
    func testBuyingFromTheOffer_OpensTheFirstPaidMission_WithTheHint() async throws {
        let saved = AppAnalytics.shared
        let spy = FunnelSpy()
        AppAnalytics.shared = spy
        defer { AppAnalytics.shared = saved }
        let store = UnlockStore(backend: StoreKitUnlockBackend(), defaults: defaults)
        let coordinator = UnlockCoordinator(store: store, record: UnlockFunnelRecord(defaults: defaults))
        let stateManager = GameStateManager()
        // Fixture missions stand in for the closed content (SSS-391): a free
        // rung and two paid ones.
        var paidOne = MissionFixtures.basicMission(id: "adv-one", title: "Paid One",
                                                   difficulty: .advanced, unlockRequirement: "intro")
        paidOne.isPaid = true
        var paidTwo = MissionFixtures.basicMission(id: "adv-two", title: "Paid Two",
                                                   difficulty: .expert, unlockRequirement: "adv-one")
        paidTwo.isPaid = true
        let provider = FakeSinglePlayerProvider(missions: [
            MissionFixtures.basicMission(id: "intro"), paidOne, paidTwo,
        ])
        let catalog = MissionCatalog(defaults: defaults, provider: provider)
        catalog.missions = provider.missions
        catalog.gameStateManager = stateManager
        catalog.bind(to: store)
        stateManager.gameScreen = .missionSelect

        save("mac-1-locked-list", MissionSelectView(), catalog, stateManager, size: CGSize(width: 760, height: 1500))

        let briefed = try XCTUnwrap(catalog.missions.first { $0.id == "adv-two" })
        catalog.openBriefing(briefed)
        XCTAssertTrue(catalog.briefingIsPreview)
        save("mac-2-preview-briefing", MissionBriefingView(), catalog, stateManager, size: CGSize(width: 550, height: 500))

        let offer = UnlockOfferModel(source: .briefing, coordinator: coordinator)
        await offer.appear()
        XCTAssertEqual(offer.phase, .ready)
        XCTAssertEqual(offer.buyTitle, "Unlock for \(UnlockStoreKitTests.fixturePrice)", "the price in the test StoreKit file")
        save("mac-3-offer-card", UnlockOfferCard(model: offer, onClose: {}, onUnlocked: {}), catalog, stateManager,
             size: CGSize(width: 550, height: 500))

        await offer.primaryAction()
        XCTAssertEqual(offer.phase, .done)
        XCTAssertTrue(catalog.isUnlockPurchased)

        catalog.openBriefingAfterUnlock()
        XCTAssertEqual(catalog.activeMission?.id, "adv-one")
        XCTAssertEqual(stateManager.gameScreen, .missionBriefing)
        let firstPaid = try XCTUnwrap(catalog.activeMission)
        XCTAssertTrue(catalog.showsIntermediateHint(for: firstPaid))
        save("mac-4-bought-first-paid-briefing", MissionBriefingView(), catalog, stateManager,
             size: CGSize(width: 550, height: 500))

        XCTAssertTrue(catalog.launchMission(firstPaid))
        catalog.endMission()
        XCTAssertEqual(spy.events.filter { $0.name != "unlock_locked_mission_seen" && $0.name != "mission_started" }, [
            .unlockOfferShown(.briefing),
            .unlockBuyTapped(.briefing),
            .unlockPurchaseSucceeded(.briefing),
            .firstPaidMissionStarted(missionID: "adv-one", via: .purchase),
        ])
        save("mac-5-bought-list", MissionSelectView(), catalog, stateManager, size: CGSize(width: 760, height: 1500))
    }

    // MARK: - Pictures

    private var shotsFolder: URL? {
        guard ProcessInfo.processInfo.environment["UNLOCK_SHOTS"] != nil else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("unlock-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        print("UNLOCK_SHOTS \(folder.path)")
        return folder
    }

    /// Draw a real view in the Mac test host and save it, when asked to.
    private func save<V: View>(_ name: String, _ view: V, _ catalog: MissionCatalog,
                               _ stateManager: GameStateManager, size: CGSize) {
        guard let folder = shotsFolder else { return }
        let content = view
            .environmentObject(catalog)
            .environmentObject(stateManager)
            .frame(width: size.width, height: size.height)
            .background(BrandColors.navyDeep)
            .environment(\.colorScheme, .dark)
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return XCTFail("no bitmap") }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        window.orderOut(nil)
        let data = bitmap.representation(using: .png, properties: [:])
        XCTAssertNoThrow(try data?.write(to: folder.appendingPathComponent("\(name).png")))
    }
}
