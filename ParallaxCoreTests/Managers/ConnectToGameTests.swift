//
//  ConnectToGameTests.swift
//  ParallaxCoreTests
//
//  The connection manager runs missions and Skirmish through a
//  LocalGameSession from the single-player provider (SSS-334), with no
//  engine in the test.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class ConnectToGameTests: XCTestCase {

    private var manager: ServerConnectionManager!
    private var state: GameStateManager!
    private var provider: FakeSinglePlayerProvider!

    override func setUp() {
        super.setUp()
        manager = ServerConnectionManager()
        state = GameStateManager()
        manager.gameStateManager = state
        state.connectionManager = manager
        provider = FakeSinglePlayerProvider(missions: [MissionFixtures.basicMission(id: "one")],
                                            skirmish: MissionFixtures.basicMission(id: "skirmish"))
    }

    override func tearDown() {
        manager.resetConnection()
        manager = nil
        state = nil
        provider = nil
        super.tearDown()
    }

    func testConnectToGame_StartsTheProvidersSession() throws {
        XCTAssertTrue(manager.connectToGame(.mission(id: "one"), provider: provider))
        XCTAssertEqual(provider.requests, [.mission(id: "one")])
        let session = try XCTUnwrap(provider.session)
        XCTAssertEqual(session.startCount, 1)
        XCTAssertTrue(manager.isLocalConnection)
        XCTAssertEqual(manager.connectedServerHostname, "local")
        XCTAssertEqual(state.gameState, .serverConnected)
        XCTAssertEqual(manager.analyzer?.unreadablePolicy, .dropBatch)
    }

    func testConnectToGame_HandsTheEventsToTheProvider() {
        var deaths: Int?
        let events = MissionEvents(completed: { deaths = $0 })
        XCTAssertTrue(manager.connectToGame(.skirmish(SkirmishConfig()), provider: provider, events: events))
        provider.lastEvents?.completed?(2)
        XCTAssertEqual(deaths, 2)
    }

    func testConnectToGame_WithoutTheGame_StartsNothing() {
        provider.session = nil
        XCTAssertFalse(manager.connectToGame(.mission(id: "none"), provider: provider))
        XCTAssertFalse(manager.isLocalConnection)
        XCTAssertNil(manager.analyzer)
        XCTAssertEqual(state.gameState, .noServerSelected)
    }

    /// The provider is asked first, so a game it lacks never ends the one
    /// the app has.
    func testConnectToGame_ForAGameTheProviderLacks_KeepsTheGameItHas() throws {
        XCTAssertTrue(manager.connectToGame(.mission(id: "one"), provider: provider))
        let session = try XCTUnwrap(provider.session)
        state.newGameState(.serverSelected)
        XCTAssertEqual(state.gameState, .serverSelected)

        XCTAssertFalse(manager.connectToGame(.mission(id: "missing"), provider: provider))
        XCTAssertEqual(session.disconnectCount, 0)
        XCTAssertTrue(manager.isLocalConnection)
        XCTAssertEqual(provider.requests, [.mission(id: "one")], "the provider is never asked to build it")
    }

    func testConnectToGame_SkirmishWithoutSkirmish_StartsNothing() {
        provider.skirmish = nil
        XCTAssertFalse(manager.connectToGame(.skirmish(SkirmishConfig()), provider: provider))
        XCTAssertEqual(provider.requests, [])
    }

    func testConnectToGame_WithTheOpenBuildsProvider_StartsNothing() {
        XCTAssertFalse(manager.connectToGame(.mission(id: "first-steps"), provider: NoSinglePlayerProvider()))
        XCTAssertFalse(manager.isLocalConnection)
    }

    func testPacketsAndPause_GoToTheSession() throws {
        XCTAssertTrue(manager.connectToGame(.mission(id: "one"), provider: provider))
        let session = try XCTUnwrap(provider.session)
        manager.send(content: Data([1, 2, 3]))
        manager.setLocalServerPaused(true)
        manager.setLocalServerPaused(false)
        XCTAssertEqual(session.sent.last, Data([1, 2, 3]))
        XCTAssertEqual(session.pauses, [true, false])
    }

    func testLogin_GoesToTheSession() throws {
        XCTAssertTrue(manager.connectToGame(.mission(id: "one"), provider: provider))
        let session = try XCTUnwrap(provider.session)
        let before = session.sent.count
        manager.sendSocketAndFeatures()
        manager.sendLogin()
        XCTAssertEqual(session.sent.count - before, 1 + manager.clientFeatures.count + 1, "socket, features, login")
    }

    // MARK: - Through the catalog

    private func wiredCatalog() -> MissionCatalog {
        let catalog = makeCatalog(provider: provider)
        catalog.gameStateManager = state
        catalog.connectionManager = manager
        return catalog
    }

    func testLaunchMission_WhenTheProviderStartsNothing_LeavesNoGameBehind() {
        provider.session = nil
        let mission = MissionFixtures.basicMission(id: "none")
        provider.missions = [mission]
        let catalog = wiredCatalog()
        let spy = FunnelSpy()
        let saved = AppAnalytics.shared
        AppAnalytics.shared = spy
        defer { AppAnalytics.shared = saved }

        XCTAssertFalse(catalog.launchMission(mission))
        XCTAssertNil(catalog.activeMission)
        XCTAssertNil(catalog.missionStartTime)
        XCTAssertFalse(state.inTrainingMission)
        XCTAssertEqual(spy.events, [], "no mission_started for a game that never began")
    }

    func testLaunchMission_FromItsBriefing_WhenNothingStarts_KeepsTheBriefing() {
        provider.session = nil
        let mission = MissionFixtures.basicMission(id: "none")
        provider.missions = [mission]
        let catalog = wiredCatalog()
        catalog.startMission(mission)
        let briefingClock = catalog.missionStartTime

        XCTAssertFalse(catalog.launchMission(mission))
        XCTAssertEqual(catalog.activeMission?.id, "none", "the briefing stays on screen")
        XCTAssertEqual(catalog.missionStartTime, briefingClock)
        XCTAssertFalse(state.inTrainingMission)
    }

    /// Retry from the results, refused: the results keep their objectives
    /// and the next online join keeps the player's own ship and team.
    func testLaunchMission_WhenNothingStarts_KeepsTheObjectivesShipAndTeam() {
        let shown = MissionFixtures.basicMission(id: "one")
        let refused = MissionFixtures.basicMission(id: "two", shipType: .starbase, team: .roman)
        provider.missions = [shown, refused]
        provider.session = nil
        let catalog = wiredCatalog()
        catalog.startMission(shown)
        catalog.objectiveCompleted(0)
        state.preferredShip = .scout
        state.preferredTeam = .orion

        XCTAssertFalse(catalog.launchMission(refused))
        XCTAssertEqual(catalog.activeMission?.id, "one")
        XCTAssertEqual(catalog.completedObjectiveCount, 1)
        XCTAssertEqual(state.preferredShip, .scout)
        XCTAssertEqual(state.preferredTeam, .orion)
    }

    func testLaunchMission_WhenTheGameStarts_ReturnsTrue() {
        let mission = MissionFixtures.basicMission(id: "one")
        provider.missions = [mission]
        let catalog = wiredCatalog()

        XCTAssertTrue(catalog.launchMission(mission))
        XCTAssertEqual(catalog.activeMission?.id, "one")
        XCTAssertTrue(state.inTrainingMission)
        XCTAssertEqual(provider.requests, [.mission(id: "one")])
    }

    func testReset_DisconnectsTheSession() throws {
        XCTAssertTrue(manager.connectToGame(.mission(id: "one"), provider: provider))
        let session = try XCTUnwrap(provider.session)
        manager.resetConnection()
        XCTAssertEqual(session.disconnectCount, 1)
        XCTAssertFalse(manager.isLocalConnection)
    }
}
