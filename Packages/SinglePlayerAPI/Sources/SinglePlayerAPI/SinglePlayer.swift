//
//  SinglePlayer.swift
//  SinglePlayerAPI
//
//  The two protocols between the open app and the closed mission content
//  (SSS-334), the requests and events
//  that cross them, and the open build's empty provider.
//

import Foundation
import NetrekProtocol
import SwiftUI

/// What the Credits screen says the app is, when the studio supplies it (SSS-398).
/// `body` is Markdown with the app's own links. The open build has none, and the
/// Credits show a neutral description of the open-source client instead.
public struct AppAbout: Equatable, Sendable {
    public let summary: String
    public let body: String
    /// The line under the app's name at the top of Credits (SSS-401). Nil keeps the open build's.
    public let tagline: String?
    /// How the Play menu's Missions line ends, after the count ("from ... to ..."), as written (SSS-401).
    /// Nil: the line is just the count.
    public let missionsSpan: String?
    /// How the Play menu's Tutorial line ends, after "then" (SSS-401). Nil: no ending.
    public let tutorialGoal: String?

    public init(summary: String, body: String, tagline: String? = nil, missionsSpan: String? = nil,
                tutorialGoal: String? = nil) {
        self.summary = summary
        self.body = body
        self.tagline = tagline
        self.missionsSpan = missionsSpan
        self.tutorialGoal = tutorialGoal
    }
}

/// Supplies everything single-player: the mission list, the tutorial
/// script, Skirmish and the built-in server. The App Store build gets the
/// real one (from the private ParallaxMissions package); the open-source build gets
/// `NoSinglePlayerProvider`, which has none of it.
@MainActor
public protocol SinglePlayerProvider: AnyObject {
    /// The missions in ladder order, each with its tutorial steps and
    /// briefing controls filled in. Empty when there are none.
    var missions: [ClientMission] { get }

    /// Whether Skirmish can be played.
    var offersSkirmish: Bool { get }

    /// The studio's description of the app for the Credits screen. Nil by default,
    /// and nil in the open build.
    var appAbout: AppAbout? { get }

    /// The studio's colour values for the app's tokens. Nil by default, and nil in the
    /// open build, which then uses `BrandPalette.neutral` (SSS-399).
    var brandPalette: BrandPalette? { get }

    /// The studio's wordmark for the Play menu, drawn with the open app's logo ship.
    /// Nil by default, and nil in the open build, which shows a plain title.
    func brandWordmark(ship: BrandShip, still: Bool, showsTagline: Bool) -> AnyView?

    /// Where the app's events go (SSS-402). Nil by default, and nil in the open build, which then
    /// sends nothing and shows no switch for it. Return the same sink every time.
    var analyticsSink: (any AnalyticsSink)? { get }

    /// Licence notices for packages the studio's build adds, shown in Credits after the Swift
    /// Netrek ones. Empty by default, and in the open build.
    var packageNotices: [PackageNotice] { get }

    /// The Skirmish for a setup, or nil without Skirmish.
    func skirmishMission(_ config: SkirmishConfig) -> ClientMission?

    /// Whether `startGame` can build this game. The app asks before it
    /// leaves the game it has, so a request the provider can't serve ends
    /// nothing. By default: a mission in `missions`, or Skirmish when offered.
    func hasGame(_ request: GameRequest) -> Bool

    /// Builds the built-in server for a game and sets it up, but sends
    /// nothing yet: call `start()` once the client is ready to read. The
    /// server's packets go to `connection`, as an online server's do; the
    /// mission's own news goes to `events`. Nil when the provider has no
    /// such game, and then nothing is started.
    func startGame(_ request: GameRequest,
                   connection: any NetworkDelegateExtended,
                   events: MissionEvents) -> (any LocalGameSession)?
}

public extension SinglePlayerProvider {
    var appAbout: AppAbout? { nil }
    var brandPalette: BrandPalette? { nil }
    func brandWordmark(ship: BrandShip, still: Bool, showsTagline: Bool) -> AnyView? { nil }
    var analyticsSink: (any AnalyticsSink)? { nil }
    var packageNotices: [PackageNotice] { [] }

    func hasGame(_ request: GameRequest) -> Bool {
        switch request {
        case .mission(let id): return missions.contains { $0.id == id }
        case .skirmish: return offersSkirmish
        }
    }
}

/// A game on the built-in server, as the connection manager sees it. The
/// same four things an online connection does: start reading, send,
/// pause (single-player only) and leave.
@MainActor
public protocol LocalGameSession: AnyObject {
    /// Send the server's first packets (SP_MOTD, SP_YOU) to the client.
    func start()
    /// A packet from the client to the server.
    func send(content: Data)
    /// Stop or restart the server's world clock (the pause screen).
    func setPaused(_ paused: Bool)
    /// End the game. Nothing more reaches the client, and the connection
    /// hears `connectionStateChanged(connected: false)`.
    func disconnect()
}

/// Which game to start on the built-in server.
public enum GameRequest: Equatable {
    /// A mission from `SinglePlayerProvider.missions`, by id.
    case mission(id: String)
    /// A Skirmish with this setup.
    case skirmish(SkirmishConfig)
}

/// What a mission tells the app while it runs. Each arrives on the main
/// actor. Missing ones are not reported.
public struct MissionEvents {
    /// Every objective done; the deaths it took.
    public var completed: ((_ deaths: Int) -> Void)?
    /// A failure condition was met; the deaths so far.
    public var failed: ((_ deaths: Int) -> Void)?
    /// The current objective, once a second (SSS-22); nil when none is left.
    public var progress: ((ObjectiveStatus?) -> Void)?
    /// Objective `index` is done (SSS-194).
    public var objectiveCompleted: ((_ index: Int) -> Void)?

    public init(completed: ((_ deaths: Int) -> Void)? = nil,
         failed: ((_ deaths: Int) -> Void)? = nil,
         progress: ((ObjectiveStatus?) -> Void)? = nil,
         objectiveCompleted: ((_ index: Int) -> Void)? = nil) {
        self.completed = completed
        self.failed = failed
        self.progress = progress
        self.objectiveCompleted = objectiveCompleted
    }
}

/// The provider of the open-source build: no missions, no Skirmish, no
/// tutorial and no built-in server. The app then shows Play Online and How
/// to Play, with one line saying why the rest is missing.
@MainActor
public final class NoSinglePlayerProvider: SinglePlayerProvider {
    public init() {}

    public var missions: [ClientMission] { [] }
    public var offersSkirmish: Bool { false }

    public func skirmishMission(_ config: SkirmishConfig) -> ClientMission? { nil }

    public func startGame(_ request: GameRequest,
                          connection: any NetworkDelegateExtended,
                          events: MissionEvents) -> (any LocalGameSession)? {
        nil
    }
}
