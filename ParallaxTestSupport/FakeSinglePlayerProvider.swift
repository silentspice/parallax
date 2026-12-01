//
//  FakeSinglePlayerProvider.swift
//  ParallaxTestSupport
//
//  A provider and a session that need no engine (SSS-334): tests hand the
//  catalog and the connection manager exactly the missions they want, and
//  read back what was asked of them.
//

import Foundation
import NetrekProtocol
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class FakeSinglePlayerProvider: SinglePlayerProvider {
    var missions: [ClientMission]
    var offersSkirmish: Bool { skirmish != nil }
    /// What `skirmishMission` returns; nil means no Skirmish.
    var skirmish: ClientMission?
    /// Returned by `startGame`; nil makes every start fail.
    var session: FakeLocalGameSession? = FakeLocalGameSession()

    /// The sink the app's events go to; nil, as in the open build, unless a test sets one (SSS-402).
    var analyticsSink: (any AnalyticsSink)?
    var packageNotices: [PackageNotice] = []

    /// True when any mission id can start, as tests launch MissionFixtures
    /// missions the provider doesn't list.
    var startsAnyMission = false

    private(set) var skirmishConfigs: [SkirmishConfig] = []
    private(set) var requests: [GameRequest] = []
    private(set) var lastEvents: MissionEvents?

    init(missions: [ClientMission] = [], skirmish: ClientMission? = nil) {
        self.missions = missions
        self.skirmish = skirmish
    }

    func skirmishMission(_ config: SkirmishConfig) -> ClientMission? {
        skirmishConfigs.append(config)
        return skirmish
    }

    func hasGame(_ request: GameRequest) -> Bool {
        if startsAnyMission, case .mission = request { return true }
        switch request {
        case .mission(let id): return missions.contains { $0.id == id }
        case .skirmish: return offersSkirmish
        }
    }

    func startGame(_ request: GameRequest,
                   connection: any NetworkDelegateExtended,
                   events: MissionEvents) -> (any LocalGameSession)? {
        requests.append(request)
        lastEvents = events
        session?.connection = connection
        return session
    }
}

/// Records what the app asks of a built-in server game.
@MainActor
final class FakeLocalGameSession: LocalGameSession {
    var connection: (any NetworkDelegateExtended)?
    private(set) var startCount = 0
    private(set) var sent: [Data] = []
    private(set) var pauses: [Bool] = []
    private(set) var disconnectCount = 0

    func start() { startCount += 1 }
    func send(content: Data) { sent.append(content) }
    func setPaused(_ paused: Bool) { pauses.append(paused) }

    /// As the real server does, reports the connection closed.
    func disconnect() {
        disconnectCount += 1
        connection?.connectionStateChanged(connected: false)
    }
}
