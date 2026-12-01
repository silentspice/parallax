//
//  ClosedPackage.swift
//  ParallaxTestSupport
//
//  Tells a test whether the ParallaxMissions beside this repo is the real,
//  private package or the open-source stub (SSS-391). The stub carries the
//  marker file `.parallax-missions-stub`, the same marker the archive guard
//  refuses. A test about the real missions skips itself with the stub; a test
//  about the stub skips itself with the real package.
//

import Foundation
import XCTest

enum ClosedPackage {
    /// The parallax checkout. This file is `<repo>/ParallaxTestSupport/ClosedPackage.swift`, so tests
    /// that live in ParallaxMissions/AppTests (SSS-401) find the open tree through it.
    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    /// `../ParallaxMissions`, beside the repo.
    static let folder = repo
        .deletingLastPathComponent()
        .appendingPathComponent("ParallaxMissions")

    static var isStub: Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(".parallax-missions-stub").path)
    }
}

extension XCTestCase {

    /// For a test that needs the real missions.
    func skipWithTheStub() throws {
        try XCTSkipIf(ClosedPackage.isStub, "../ParallaxMissions is the open-source stub: it has no missions to check")
    }

    /// For a test that only makes sense on the open-source build.
    func skipWithTheRealPackage() throws {
        try XCTSkipUnless(ClosedPackage.isStub, "../ParallaxMissions is the real package, not the open-source stub")
    }
}
