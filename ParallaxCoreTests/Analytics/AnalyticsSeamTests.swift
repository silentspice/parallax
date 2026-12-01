//
//  AnalyticsSeamTests.swift
//  ParallaxCoreTests
//
//  The seam the app's events go through (SSS-402). The open build has no sink:
//  its events go nowhere and Settings has no switch for them. A provider's sink
//  gets every event, by name and parameters, exactly as the app reports it, and
//  the sink decides the rest (the player's switch, debug builds, the service).
//  The studio's sink and its tests are in ParallaxMissions.
//

import XCTest
@testable import Parallax
import SinglePlayerAPI

@MainActor
final class AnalyticsSeamTests: XCTestCase {

    private var saved: AnalyticsServiceProtocol!

    override func setUp() {
        super.setUp()
        saved = AppAnalytics.shared
    }

    override func tearDown() {
        AppAnalytics.shared = saved
        super.tearDown()
    }

    // The provider's sink is the one source of truth (SSS-402): the apps start analytics with
    // `AppAnalytics.start(provider:)` and Settings show `provider.analyticsSettingView`.

    func testTheOpenBuild_StartsNothingAndShowsNoSwitch() {
        let provider = NoSinglePlayerProvider()
        AppAnalytics.shared = NoAnalytics()
        XCTAssertFalse(AppAnalytics.start(provider: provider))
        XCTAssertTrue(AppAnalytics.shared is NoAnalytics, "nothing installed")
        XCTAssertNil(provider.analyticsSettingView)
    }

    func testContentAlone_StartsNothing() {
        let provider = FakeSinglePlayerProvider(missions: [MissionFixtures.basicMission()])
        XCTAssertFalse(AppAnalytics.start(provider: provider))
        XCTAssertNil(provider.analyticsSettingView)
    }

    func testAProvidersSink_IsStartedAndShowsItsSwitch() {
        let provider = FakeSinglePlayerProvider(missions: [MissionFixtures.basicMission()])
        let sink = RecordingAnalyticsSink()
        provider.analyticsSink = sink
        XCTAssertTrue(AppAnalytics.start(provider: provider))
        XCTAssertEqual(sink.lines.first?.hasPrefix("app_launched "), true)
        XCTAssertNotNil(provider.analyticsSettingView)
    }

    func testStarting_ReportsTheLaunchThenEveryEvent() {
        let sink = RecordingAnalyticsSink()
        AppAnalytics.start(sink: sink)
        AppAnalytics.shared.track(.missionStarted(missionID: "fixture-free"))
        AppAnalytics.shared.track(.unlockPurchaseFailed(.briefing, reason: .network))

        XCTAssertEqual(sink.lines, ["app_launched platform=macOS ship_art=\(ShipArtSet.current.rawValue)",
                                    "mission_started mission_id=fixture-free",
                                    "unlock_purchase_failed reason=network source=briefing"])
    }

    /// The fixed play-through, through the seam: the same lines the studio build sent
    /// before SSS-402 (ParallaxMissions/AppTests checks that the studio sink still sends them).
    func testTheFixedPlayThrough_ReachesTheSinkUnchanged() async {
        let sink = RecordingAnalyticsSink()
        await SignalPlayThrough.run(in: self) { AppAnalytics.start(sink: sink) }
        XCTAssertEqual(sink.lines.joined(separator: "\n"), SignalPlayThrough.expected)
    }

    // MARK: - Credits

    func testTheOpenCredits_ListOnlyTheOpenPackages() {
        XCTAssertEqual(CreditsText.licenseSections(adding: []).map(\.title).dropLast(),
                       ["Parallax (MIT License)", "Swift Netrek (MIT License)", "Swift Netrek Server (MIT License)",
                        "NetrekProtocol (MIT License)", "NetrekServerLib (MIT License)",
                        "COW Netrek client (copyright.h and copyright2.h)",
                        "Netrek Vanilla server (copyright.h and copyright2.h)",
                        "SwiftCrypto (Apache License 2.0)", "SwiftLog (Apache License 2.0)",
                        ArtLicenceNotices.macTrek.name + " (" + ArtLicenceNotices.macTrek.license + ")"])
    }

    func testAProvidersPackages_FollowTheSwiftNetrekOnes() {
        let added = PackageNotice(name: "Example Kit", url: "https://example.org/kit", license: "MIT License",
                                  text: "Copyright (c) 2020 Example")
        let titles = CreditsText.licenseSections(adding: [added]).map(\.title)
        XCTAssertEqual(Array(titles.prefix(4)), ["Parallax (MIT License)", "Swift Netrek (MIT License)",
                                                 "Swift Netrek Server (MIT License)", "Example Kit (MIT License)"])
        let section = CreditsText.licenseSections(adding: [added]).first { $0.title.hasPrefix("Example Kit") }
        XCTAssertEqual(section?.body, "Copyright (c) 2020 Example")
        XCTAssertEqual(section?.url, "https://example.org/kit")
    }
}
