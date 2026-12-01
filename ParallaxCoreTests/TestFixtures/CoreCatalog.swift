//
//  CoreCatalog.swift
//  ParallaxCoreTests
//
//  The catalog most open tests use: any MissionFixtures mission can start,
//  on a fake built-in server that records what the app asks of it. The real
//  engine and the real missions are in ParallaxMissionsAppTests (SSS-391).
//

import Foundation
import XCTest
@testable import Parallax

extension XCTestCase {

    /// A catalog with a scratch progress suite and a fake provider that
    /// starts any mission.
    @MainActor
    func makeCatalog() -> MissionCatalog {
        let provider = FakeSinglePlayerProvider()
        provider.startsAnyMission = true
        return makeCatalog(provider: provider)
    }
}
