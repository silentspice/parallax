//
//  ClosedContentPresentTests.swift
//  ParallaxCoreTests
//
//  Which ParallaxMissions is beside this repo, checked from the app's side
//  (SSS-391). With the real package, the App Store build's content must be
//  all there: 15 missions, 8 of them paid, Skirmish and the analytics sink
//  (SSS-402). With the open-source
//  stub, there must be none of it. The archive guard refuses a stub, and the
//  first test here fails on one that has lost its missions, so a build
//  without them can't be shipped by mistake.
//
//  Which package it is comes from the marker file `.parallax-missions-stub`
//  (ClosedPackage), not from what the provider returns: a real package that
//  returned no missions must fail the first test, not be taken for the stub.
//

import XCTest
import ParallaxMissions
import NetrekProtocol
import SinglePlayerAPI

@MainActor
final class ClosedContentPresentTests: XCTestCase {

    func testTheRealPackage_HasFifteenMissions_EightPaid_AndSkirmish() throws {
        try skipWithTheStub()
        let provider = makeSinglePlayerProvider()
        XCTAssertEqual(provider.missions.count, 15)
        XCTAssertEqual(provider.missions.filter(\.isPaid).count, 8)
        XCTAssertEqual(provider.missions.filter(\.isTutorial).count, 3)
        XCTAssertTrue(provider.offersSkirmish)
        XCTAssertNotNil(provider.skirmishMission(SkirmishConfig()))
        // The studio's sink, so the App Store build reports what it did before (SSS-402).
        XCTAssertNotNil(provider.analyticsSink, "the real package supplies the studio's analytics sink")
    }

    func testTheStub_HasNoMissions_NoTutorial_AndNoSkirmish() throws {
        try skipWithTheRealPackage()
        let provider = makeSinglePlayerProvider()
        XCTAssertTrue(provider.missions.isEmpty)
        XCTAssertFalse(provider.offersSkirmish)
        XCTAssertNil(provider.skirmishMission(SkirmishConfig()))
        XCTAssertNil(provider.analyticsSink)
        XCTAssertNil(provider.startGame(.mission(id: "first-steps"), connection: ClosedContentQuietDelegate(),
                                        events: MissionEvents()))
    }
}

private final class ClosedContentQuietDelegate: NetworkDelegateExtended {
    func gotData(data: Data, from: String, port: Int) {}
    func connectionStateChanged(connected: Bool) {}
}
