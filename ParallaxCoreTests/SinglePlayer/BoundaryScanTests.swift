//
//  BoundaryScanTests.swift
//  ParallaxCoreTests
//
//  Each boundary check catches a planted violation (SSS-334), so a check
//  that finds nothing in the real files has been shown able to find
//  something.
//

import XCTest
@testable import Parallax

final class BoundaryScanTests: XCTestCase {

    // MARK: - Engine imports

    func testImports_CatchEveryFormOfImport() {
        let planted = """
            import NetrekServerLib
            @preconcurrency import NetrekServerLib
            @_implementationOnly import NetrekServerLib
            @testable import NetrekServerLib
            import struct NetrekServerLib.TrainingMission
            #if DEBUG
                import NetrekServerLib
            #endif
            """
        XCTAssertEqual(BoundaryScan.imports(of: "NetrekServerLib", in: planted).count, 6)
    }

    func testImports_IgnoreCommentsAndOtherModules() {
        let clean = """
            // import NetrekServerLib
            import NetrekProtocol
            import NetrekServerLibrary
            let note = "the engine"
            """
        XCTAssertEqual(BoundaryScan.imports(of: "NetrekServerLib", in: clean), [])
    }

    func testImportsConditionally_CatchesAnImportUnderIf() {
        let planted = """
            import Foundation
            #if canImport(ExampleKit)
            import ExampleKit
            import SinglePlayerAPI
            #endif
            """
        XCTAssertTrue(BoundaryScan.importsConditionally("SinglePlayerAPI", in: planted))
        XCTAssertFalse(BoundaryScan.importsConditionally("SinglePlayerAPI", in: """
            import SinglePlayerAPI
            #if canImport(ExampleKit)
            import ExampleKit
            #endif
            """))
    }

    // MARK: - Closed code

    func testUses_CatchesACallToClosedCode() {
        let planted = """
            let missions = buildMissionCatalog()
            let bridge: LocalServerBridge? = nil
            let provider = makeSinglePlayerProvider()
            """
        let closed: Set<String> = ["buildMissionCatalog", "LocalServerBridge", "TutorialScript"]
        XCTAssertEqual(BoundaryScan.uses(of: closed, in: planted), ["LocalServerBridge", "buildMissionCatalog"])
    }

    func testUses_IgnoresCommentsAndLongerNames() {
        let clean = """
            // buildMissionCatalog() used to be called here
            let x = TutorialScriptView()
            """
        XCTAssertEqual(BoundaryScan.uses(of: ["buildMissionCatalog", "TutorialScript"], in: clean), [])
    }

    func testTopLevelNames_ReadsAClosedFilesDeclarations() {
        let file = """
            @MainActor
            func buildMissionCatalog() -> [ClientMission] { [] }
            private func missionList() -> [Int] { [] }
            final class LocalServerBridge {}
            enum PlanetID {}
                func nested() {}
            """
        XCTAssertEqual(BoundaryScan.topLevelNames(in: file), ["buildMissionCatalog", "LocalServerBridge", "PlanetID"])
    }

    // MARK: - Paid mission ids

    private let paid = ["paid-first", "paid-convoy", "paid-base"]

    func testMissionIDs_CatchAQuotedID() {
        XCTAssertEqual(BoundaryScan.missionIDs(paid, in: #"let first = "paid-first""#), ["paid-first"])
    }

    func testMissionIDs_CatchAnIDInsideAStringOrInterpolation() {
        XCTAssertEqual(BoundaryScan.missionIDs(paid, in: #"let s = "go \(name) to paid-base now""#), ["paid-base"])
    }

    func testMissionIDs_CatchAnEnumCase() {
        XCTAssertEqual(BoundaryScan.missionIDs(paid, in: """
            enum Paid: String {
                case paidConvoy
                case paidFirst = "x"
            }
            """), ["paid-first", "paid-convoy"])
    }

    func testMissionIDs_IgnoreOtherWords() {
        let clean = """
            let a = "Defend the planet"
            let b = "defender"
            let c = "paid-base-old"
            // "paid-first"
            """
        XCTAssertEqual(BoundaryScan.missionIDs(paid, in: clean), [])
    }
}
