//
//  OpenBuildTests.swift
//  ParallaxCoreTests
//
//  The open-source build (SSS-334): the app with NoSinglePlayerProvider.
//  Online play still works; nothing single-player or unlock-related shows,
//  and Game Center and analytics stay off. No engine in these tests.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import ParallaxMissions
import SinglePlayerAPI

@MainActor
final class OpenBuildTests: XCTestCase {

    private var catalog: MissionCatalog!
    private var state: GameStateManager!
    private var connection: ServerConnectionManager!

    override func setUp() {
        super.setUp()
        catalog = makeCatalog(provider: NoSinglePlayerProvider())
        state = GameStateManager()
        connection = ServerConnectionManager()
        connection.gameStateManager = state
        state.connectionManager = connection
        catalog.gameStateManager = state
        catalog.connectionManager = connection
    }

    override func tearDown() {
        connection.resetConnection()
        Universe.universe.reset()
        catalog = nil
        state = nil
        connection = nil
        super.tearDown()
    }

    // MARK: - Nothing single-player shows

    func testThePlayMenu_OffersOnlyPlayOnline_WithTheNotice() {
        let availability = catalog.availability
        XCTAssertEqual(PlayMenuItem.singlePlayerItems(in: availability), [])
        XCTAssertEqual(availability.notice, "Missions and Skirmish are not part of the open-source build.")
        XCTAssertTrue(availability.showsPlayOnline)
    }

    func testTheControlsScreen_OffersNoTutorialMission() {
        XCTAssertFalse(catalog.availability.showsTutorial)
        PlayMenuItem.startFirstTutorialMission(gameStateManager: state, catalog: catalog)
        XCTAssertNil(catalog.activeMission)
        XCTAssertNotEqual(state.gameScreen, .missionBriefing)
    }

    func testNoMissionOrSkirmishCanStart() {
        catalog.loadMissions()
        XCTAssertTrue(catalog.missions.isEmpty)
        catalog.launchSkirmish(SkirmishConfig())
        XCTAssertNil(catalog.activeMission)
        XCTAssertFalse(connection.isLocalConnection)
        XCTAssertFalse(connection.connectToGame(.mission(id: "first-steps"), provider: catalog.provider))
    }

    func testNoUnlock_NoGameCenter_NoAnalytics() {
        let availability = catalog.availability
        XCTAssertFalse(availability.showsUnlock, "no offer, no list header, no Restore Purchases")
        XCTAssertFalse(availability.usesGameCenter)
        XCTAssertNil(catalog.provider.analyticsSettingView, "no analytics switch")
        XCTAssertNil(catalog.firstPaidMission)
        XCTAssertNil(catalog.missionToOpenAfterUnlock())
    }

    func testTheUnlockStore_IsNotStarted() async {
        var started = false
        let store = UnlockStore(backend: FakeUnlockBackend(), defaults: makeScratchDefaults(), foregroundNotification: nil)
        await UnlockStore.launch(catalog: catalog, store: store, startsStoreKit: true,
                                 startCoordinator: { started = true })
        XCTAssertFalse(started)
        XCTAssertFalse(catalog.isUnlockPurchased)
    }

    // MARK: - Online play works

    func testOnlinePlay_ConnectsToAServer() {
        var made: FakeServerReader?
        connection.makeReader = { host, _, delegate in
            let reader = FakeServerReader(hostname: host, delegate: delegate)
            made = reader
            return reader
        }
        XCTAssertTrue(connection.connectToServer(hostname: "pickled.netrek.org", port: 2592))
        XCTAssertEqual(made?.hostname, "pickled.netrek.org")
        XCTAssertEqual(state.gameState, .serverSelected)
        XCTAssertFalse(connection.isLocalConnection)
        XCTAssertFalse(state.isLocalGame)
    }

    func testOnlinePlay_SendsItsPacketsToTheServer() throws {
        var made: FakeServerReader?
        connection.makeReader = { host, _, delegate in
            let reader = FakeServerReader(hostname: host, delegate: delegate)
            made = reader
            return reader
        }
        XCTAssertTrue(connection.connectToServer(hostname: "pickled.netrek.org", port: 2592))
        let reader = try XCTUnwrap(made)
        let before = reader.sent.count
        connection.send(content: Data([1, 2, 3]))
        XCTAssertEqual(reader.sent.count, before + 1)
        XCTAssertEqual(reader.sent.last, Data([1, 2, 3]))
    }

    // MARK: - The package beside the repo decides which build this is

    /// With the real package: everything shows, as in the App Store build.
    func testWithTheRealPackage_EverythingShows() throws {
        try skipWithTheStub()
        let catalog = makeCatalog(provider: makeSinglePlayerProvider())
        let availability = catalog.availability
        XCTAssertEqual(PlayMenuItem.singlePlayerItems(in: availability), [.tutorial, .missions, .skirmish])
        XCTAssertTrue(availability.showsUnlock)
        XCTAssertTrue(availability.usesGameCenter)
        XCTAssertNotNil(catalog.provider.analyticsSettingView, "the studio's analytics switch")
        XCTAssertNil(availability.notice)
    }

    /// With the open-source stub: the open build's menu, with its notice.
    func testWithTheStub_ThePlayMenuIsTheOpenBuilds() throws {
        try skipWithTheRealPackage()
        let availability = makeCatalog(provider: makeSinglePlayerProvider()).availability
        XCTAssertEqual(PlayMenuItem.singlePlayerItems(in: availability), [])
        XCTAssertTrue(availability.showsPlayOnline)
        XCTAssertEqual(availability.notice, "Missions and Skirmish are not part of the open-source build.")
    }

    /// The app's catalog, made with no provider, has the build's own; every
    /// screen and the launch code read availability from it.
    func testTheAppsCatalog_TakesTheBuildsOwnProvider() {
        XCTAssertEqual(MissionCatalog(defaults: makeScratchDefaults()).availability,
                       SinglePlayerAvailability(provider: makeSinglePlayerProvider()))
    }

    /// The provider never changes, so availability is worked out once.
    func testAvailability_IsWorkedOutOnce() {
        let provider = FakeSinglePlayerProvider()
        let catalog = makeCatalog(provider: provider)
        provider.missions = [MissionFixtures.basicMission(id: "late")]
        XCTAssertFalse(catalog.availability.showsMissions)
    }
}
