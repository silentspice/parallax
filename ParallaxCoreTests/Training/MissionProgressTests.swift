//
//  MissionProgressTests.swift
//  ParallaxCoreTests
//
//  Tests for ClientMissionProgress — pure value type persistence and star ratings.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class MissionProgressTests: XCTestCase {

    // MARK: - Initial State

    func testInitialState_EmptyCompletedMissions() {
        let progress = ClientMissionProgress()
        XCTAssertTrue(progress.completedMissions.isEmpty)
    }

    func testInitialState_EmptyBestTimes() {
        let progress = ClientMissionProgress()
        XCTAssertTrue(progress.bestTimes.isEmpty)
    }

    func testInitialState_EmptyBestDeathCounts() {
        let progress = ClientMissionProgress()
        XCTAssertTrue(progress.bestDeathCounts.isEmpty)
    }

    // MARK: - recordCompletion

    func testRecordCompletion_AddsMissionToCompleted() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 60, deaths: 0)

        XCTAssertTrue(progress.completedMissions.contains("m1"))
    }

    func testRecordCompletion_RecordsBestTime() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 45.5, deaths: 0)

        XCTAssertEqual(progress.bestTimes["m1"], 45.5)
    }

    func testRecordCompletion_KeepsBetterTime() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 100, deaths: 0)
        progress.recordCompletion(missionID: "m1", time: 80, deaths: 0)

        XCTAssertEqual(progress.bestTimes["m1"], 80,
                       "Should keep the faster (lower) time")
    }

    func testRecordCompletion_DoesNotReplaceWithWorseTime() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 80, deaths: 0)
        progress.recordCompletion(missionID: "m1", time: 120, deaths: 0)

        XCTAssertEqual(progress.bestTimes["m1"], 80,
                       "Should not replace with a slower time")
    }

    func testRecordCompletion_RecordsBestDeathCount() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 60, deaths: 2)

        XCTAssertEqual(progress.bestDeathCounts["m1"], 2)
    }

    func testRecordCompletion_KeepsBetterDeathCount() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 60, deaths: 3)
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 1)

        XCTAssertEqual(progress.bestDeathCounts["m1"], 1,
                       "Should keep the lower death count")
    }

    func testRecordCompletion_DoesNotReplaceWithWorseDeathCount() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 60, deaths: 1)
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 4)

        XCTAssertEqual(progress.bestDeathCounts["m1"], 1,
                       "Should not replace with a higher death count")
    }

    func testRecordCompletion_MultipleMissions() {
        var progress = ClientMissionProgress()

        progress.recordCompletion(missionID: "m1", time: 60, deaths: 0)
        progress.recordCompletion(missionID: "m2", time: 90, deaths: 2)

        XCTAssertTrue(progress.completedMissions.contains("m1"))
        XCTAssertTrue(progress.completedMissions.contains("m2"))
        XCTAssertEqual(progress.bestTimes["m1"], 60)
        XCTAssertEqual(progress.bestTimes["m2"], 90)
    }

    // MARK: - starRating

    func testStarRating_IncompleteMission_ReturnsZero() {
        let progress = ClientMissionProgress()

        XCTAssertEqual(progress.starRating(for: "m1"), 0)
    }

    func testStarRating_ZeroDeaths_ReturnsThree() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 0)

        XCTAssertEqual(progress.starRating(for: "m1"), 3)
    }

    func testStarRating_OneDeath_ReturnsTwo() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 1)

        XCTAssertEqual(progress.starRating(for: "m1"), 2)
    }

    func testStarRating_TwoDeaths_ReturnsOne() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 2)

        // Reaching the failure boundary earns the minimum 1 star (stars(forDeaths:)).
        XCTAssertEqual(progress.starRating(for: "m1"), 1)
    }

    func testStarRating_ThreeDeaths_ReturnsOne() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 3)

        XCTAssertEqual(progress.starRating(for: "m1"), 1)
    }

    func testStarRating_ManyDeaths_ReturnsOne() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "m1", time: 60, deaths: 10)

        XCTAssertEqual(progress.starRating(for: "m1"), 1)
    }

    // MARK: - Persistence

    func testSaveAndLoad_RoundTrip() {
        var progress = ClientMissionProgress()
        progress.recordCompletion(missionID: "m1", time: 45.5, deaths: 1)
        progress.recordCompletion(missionID: "m2", time: 90.0, deaths: 0)
        let defaults = makeScratchDefaults()
        progress.save(to: defaults)

        let loaded = ClientMissionProgress.load(from: defaults)

        XCTAssertTrue(loaded.completedMissions.contains("m1"))
        XCTAssertTrue(loaded.completedMissions.contains("m2"))
        XCTAssertEqual(loaded.bestTimes["m1"], 45.5)
        XCTAssertEqual(loaded.bestTimes["m2"], 90.0)
        XCTAssertEqual(loaded.bestDeathCounts["m1"], 1)
        XCTAssertEqual(loaded.bestDeathCounts["m2"], 0)
    }

    func testLoad_NoStoredData_ReturnsFreshInstance() {
        let loaded = ClientMissionProgress.load(from: makeScratchDefaults())

        XCTAssertTrue(loaded.completedMissions.isEmpty)
        XCTAssertTrue(loaded.bestTimes.isEmpty)
        XCTAssertTrue(loaded.bestDeathCounts.isEmpty)
    }

    func testLoad_CorruptedData_ReturnsFreshInstance() {
        let defaults = makeScratchDefaults()
        defaults.set(Data([0xFF, 0xFE]), forKey: ClientMissionProgress.storageKey)

        let loaded = ClientMissionProgress.load(from: defaults)

        XCTAssertTrue(loaded.completedMissions.isEmpty,
                      "Corrupted data should fall back to fresh instance")
    }
}
