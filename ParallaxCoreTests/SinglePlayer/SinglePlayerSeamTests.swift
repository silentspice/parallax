//
//  SinglePlayerSeamTests.swift
//  ParallaxCoreTests
//
//  The single-player seam (SSS-334):
//  what the app shows with no missions behind it, and the rule that the
//  seam's own files never reach into the game engine.
//

import XCTest
import NetrekProtocol
@testable import Parallax
import ParallaxMissions
import SinglePlayerAPI

@MainActor
final class SinglePlayerSeamTests: XCTestCase {

    // MARK: - The open build's provider

    func testNoProvider_HasNoMissionsAndNoSkirmish() {
        let provider = NoSinglePlayerProvider()
        XCTAssertTrue(provider.missions.isEmpty)
        XCTAssertFalse(provider.offersSkirmish)
        XCTAssertNil(provider.skirmishMission(SkirmishConfig()))
    }

    func testNoProvider_StartsNoGame() {
        let provider = NoSinglePlayerProvider()
        let delegate = QuietDelegate()
        XCTAssertNil(provider.startGame(.mission(id: "first-steps"), connection: delegate, events: MissionEvents()))
        XCTAssertNil(provider.startGame(.skirmish(SkirmishConfig()), connection: delegate, events: MissionEvents()))
    }

    // MARK: - What the Play menu shows

    private func missions(_ ids: [String], paid: Set<String> = [], tutorial: Set<String> = []) -> [ClientMission] {
        ids.map { id in
            var mission = MissionFixtures.basicMission(id: id)
            mission.isPaid = paid.contains(id)
            if tutorial.contains(id) { mission.tutorialSteps = [MissionFixtures.tutorialStep] }
            return mission
        }
    }

    func testAvailability_WithNoProvider_HidesSinglePlayerAndKeepsOnlinePlay() {
        let availability = SinglePlayerAvailability(provider: NoSinglePlayerProvider())
        XCTAssertFalse(availability.showsTutorial)
        XCTAssertFalse(availability.showsMissions)
        XCTAssertFalse(availability.showsSkirmish)
        XCTAssertFalse(availability.showsUnlock, "There is nothing to buy without the paid missions")
        XCTAssertTrue(availability.showsPlayOnline)
    }

    func testAvailability_WithNoProvider_SaysWhy() {
        let availability = SinglePlayerAvailability(provider: NoSinglePlayerProvider())
        XCTAssertEqual(availability.notice, "Missions and Skirmish are not part of the open-source build.")
    }

    func testAvailability_WithEverything_ShowsEverythingAndNoNotice() {
        let availability = SinglePlayerAvailability(missions: missions(["first-steps", "second-steps", "paid-first"], paid: ["paid-first"],
                                                                      tutorial: ["first-steps", "second-steps"]),
                                                    offersSkirmish: true)
        XCTAssertTrue(availability.showsTutorial)
        XCTAssertTrue(availability.showsMissions)
        XCTAssertTrue(availability.showsSkirmish)
        XCTAssertTrue(availability.showsUnlock)
        XCTAssertTrue(availability.showsPlayOnline)
        XCTAssertNil(availability.notice)
    }

    /// Game Center needs the studio's ID prefix as well as single-player content;
    /// with none (placeholder config) the app never signs in (SSS-392).
    func testAvailability_GameCenterNeedsAnIDPrefix() {
        let content = missions(["first-steps"])
        XCTAssertTrue(SinglePlayerAvailability(missions: content, offersSkirmish: true, gameCenterPrefix: "com.example").usesGameCenter)
        XCTAssertFalse(SinglePlayerAvailability(missions: content, offersSkirmish: true, gameCenterPrefix: "").usesGameCenter)
        XCTAssertFalse(SinglePlayerAvailability(missions: [], offersSkirmish: false, gameCenterPrefix: "com.example").usesGameCenter)
    }

    /// The provider marks the tutorial by giving a mission its steps; the
    /// open code names no mission (SSS-334).
    func testAvailability_TutorialNeedsAMissionWithTutorialSteps() {
        let none = SinglePlayerAvailability(missions: missions(["free-raid", "first-steps"]), offersSkirmish: false)
        XCTAssertTrue(none.showsMissions)
        XCTAssertFalse(none.showsTutorial)
        let renamed = SinglePlayerAvailability(missions: missions(["free-raid", "first-hop"], tutorial: ["first-hop"]),
                                               offersSkirmish: false)
        XCTAssertTrue(renamed.showsTutorial)
    }

    func testAvailability_UnlockOnlyWithAPaidMission() {
        let free = SinglePlayerAvailability(missions: missions(["first-steps", "free-raid"]), offersSkirmish: true)
        XCTAssertFalse(free.showsUnlock)
        let paid = SinglePlayerAvailability(missions: missions(["first-steps", "paid-base"], paid: ["paid-base"]),
                                            offersSkirmish: true)
        XCTAssertTrue(paid.showsUnlock)
    }

    func testAvailability_SkirmishAloneNeedsNoNotice() {
        let availability = SinglePlayerAvailability(missions: [], offersSkirmish: true)
        XCTAssertFalse(availability.showsMissions)
        XCTAssertTrue(availability.showsSkirmish)
        XCTAssertNil(availability.notice)
    }

    // MARK: - The seam stays clear of the engine

    /// The seam is what the public repo keeps, so none of its files may
    /// import the engine: the SinglePlayerAPI package (whose manifest names
    /// only NetrekProtocol) and the app's Shared/SinglePlayer folder.
    func testSeamFiles_DoNotImportTheEngine() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // SinglePlayer
            .deletingLastPathComponent()   // ParallaxCoreTests
            .deletingLastPathComponent()   // repo root
        let folders = ["Shared/SinglePlayer", "Packages/SinglePlayerAPI/Sources/SinglePlayerAPI"]
        var checked = 0
        for folder in folders {
            let url = repo.appendingPathComponent(folder)
            let files = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "swift" }
            XCTAssertFalse(files.isEmpty, "Expected the seam's files in \(url.path)")
            for file in files {
                let text = try String(contentsOf: file, encoding: .utf8)
                XCTAssertFalse(text.contains("import NetrekServerLib"), "\(file.lastPathComponent) imports the engine")
                XCTAssertFalse(text.contains("import NetrekMissions"), "\(file.lastPathComponent) imports the missions")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 5)
        let manifest = try String(contentsOf: repo.appendingPathComponent("Packages/SinglePlayerAPI/Package.swift"),
                                  encoding: .utf8)
        XCTAssertFalse(manifest.contains("NetrekServerLib"), "the seam package must not depend on the engine")
        XCTAssertFalse(manifest.contains("NetrekMissions"), "the seam package must not depend on the missions")
    }
}

/// The line between the open app and the closed content (SSS-334 B2).
/// The closed content lives in the ParallaxMissions package beside the
/// repo (SSS-389); every Swift file in this repo's app folders is open.
@MainActor
final class OpenCodeBoundaryTests: XCTestCase {

    private static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()   // SinglePlayer
        .deletingLastPathComponent()   // ParallaxCoreTests
        .deletingLastPathComponent()   // repo root

    /// Every Swift file of the open app: Shared and the three app targets.
    private func openFiles() throws -> [(name: String, text: String)] {
        var files: [(String, String)] = []
        for folder in ["Shared", "ParallaxMacOS", "ParallaxiPad", "ParallaxTVOS"] {
            let root = Self.repo.appendingPathComponent(folder)
            let walker = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
            for case let url as URL in walker where url.pathExtension == "swift" {
                let path = url.path.replacingOccurrences(of: Self.repo.path + "/", with: "")
                files.append((path, try String(contentsOf: url, encoding: .utf8)))
            }
        }
        return files
    }

    /// The closed files left the repo for the ParallaxMissions package
    /// (SSS-389); none may come back.
    func testTheClosedFiles_AreNotInTheRepo() throws {
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: Self.repo.appendingPathComponent("Shared/SinglePlayerContent").path))
        let closed: Set<String> = ["InAppSinglePlayerProvider.swift", "InProcessTransport.swift",
                                   "LocalServerBridge.swift", "MissionDefinitions.swift", "PlanetID.swift",
                                   "ServerMissionWrapper.swift", "TutorialScript.swift"]
        let found = try openFiles().map { URL(fileURLWithPath: $0.name).lastPathComponent }
        XCTAssertEqual(Set(found).intersection(closed), [])
    }

    /// One open file reaches the package: the catalog, for
    /// `makeSinglePlayerProvider()`. Everything else goes through it.
    func testOnlyTheCatalog_ImportsTheMissionsPackage() throws {
        let importers = try openFiles().filter { !BoundaryScan.imports(of: "ParallaxMissions", in: $0.text).isEmpty }
        XCTAssertEqual(importers.map(\.name), ["Shared/Training/MissionCatalog.swift"])
    }

    func testTheOpenApp_DoesNotImportTheEngine() throws {
        let files = try openFiles()
        XCTAssertGreaterThan(files.count, 100, "expected the whole open app")
        for file in files {
            XCTAssertEqual(BoundaryScan.imports(of: "NetrekServerLib", in: file.text), [], file.name)
            XCTAssertEqual(BoundaryScan.imports(of: "NetrekMissions", in: file.text), [], file.name)
        }
    }

    /// The catalog imports the package, so the open app could call more of
    /// it than the entry point. Only `makeSinglePlayerProvider()` may cross;
    /// the open stub (SSS-391) defines it too.
    func testTheOpenApp_CallsNoClosedCode() throws {
        let closed = try closedSymbols()
        XCTAssertTrue(closed.isSuperset(of: ["buildMissionCatalog", "engineMission", "TutorialScript",
                                             "LocalServerBridge", "InAppSinglePlayerProvider"]))
        XCTAssertFalse(closed.contains("makeSinglePlayerProvider"))
        XCTAssertFalse(closed.contains("makeBrandPalette"))
        for file in try openFiles() {
            XCTAssertEqual(BoundaryScan.uses(of: closed, in: file.text), [], file.name)
        }
    }

    /// Which missions are paid is the content's to say (decision 1): no
    /// paid mission id appears in the open app, quoted, inside a longer
    /// string, or as an enum case. This test reads the ids from today's
    /// content, so it runs in the full build and skips with the open-source stub, which
    /// has no paid missions to name.
    func testTheOpenApp_NamesNoPaidMission() throws {
        try skipWithTheStub()
        let paid = makeSinglePlayerProvider().missions.filter(\.isPaid).map(\.id)
        XCTAssertEqual(paid.count, 8)
        for file in try openFiles() {
            XCTAssertEqual(BoundaryScan.missionIDs(paid, in: file.text), [], file.name)
        }
    }

    /// The seam's types must be seen by every build, so the seam is never imported under `#if`.
    func testTheSeam_IsNeverImportedConditionally() throws {
        for file in try openFiles() {
            XCTAssertFalse(BoundaryScan.importsConditionally("SinglePlayerAPI", in: file.text), file.name)
        }
    }

    /// The closed package's top-level names, read from its app-side files
    /// (`../ParallaxMissions/Sources/ParallaxMissions`, beside the repo),
    /// plus the ones the brief names in case a declaration's form changes.
    private func closedSymbols() throws -> Set<String> {
        let folder = Self.repo.deletingLastPathComponent()
            .appendingPathComponent("ParallaxMissions/Sources/ParallaxMissions")
        var names: Set<String> = ["buildMissionCatalog", "buildSkirmishMission", "engineMission",
                                  "skirmishEngineMission", "TutorialScript", "LocalServerBridge",
                                  "InProcessTransport", "InAppSinglePlayerProvider", "ServerMissionWrapper",
                                  "PlanetID", "MissionEntry"]
        // Swift files only: the package also has resources (SSS-402).
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where file.pathExtension == "swift" {
            names.formUnion(BoundaryScan.topLevelNames(in: try String(contentsOf: file, encoding: .utf8)))
        }
        // The two entry points the app may call: the provider, and the colour palette (a constant, SSS-399).
        names.remove("makeSinglePlayerProvider")
        names.remove("makeBrandPalette")
        return names
    }
}

/// The text checks behind OpenCodeBoundaryTests, kept pure so each is
/// tested on a planted violation (BoundaryScanTests).
enum BoundaryScan {
    /// The code without its comments.
    static func code(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            if let comment = line.range(of: "//") { return String(line[..<comment.lowerBound]) }
            return String(line)
        }
    }

    /// Lines that import `module`, with any attributes or kind
    /// (`@preconcurrency`, `@testable`, `import struct`), anywhere on the line.
    static func imports(of module: String, in text: String) -> [String] {
        let pattern = "(^|[\\s;])(@\\w+(\\([^)]*\\))?\\s+)*import\\s+" +
            "((typealias|struct|class|enum|protocol|let|var|func)\\s+)?" + module + "\\b"
        return code(text).filter { $0.range(of: pattern, options: .regularExpression) != nil }
    }

    /// Whether `module` is imported between `#if` and `#endif`.
    static func importsConditionally(_ module: String, in text: String) -> Bool {
        var depth = 0
        for line in code(text) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if") { depth += 1 }
            if trimmed.hasPrefix("#endif") { depth -= 1 }
            if depth > 0, !imports(of: module, in: line).isEmpty { return true }
        }
        return false
    }

    /// The names from `names` the code uses, as whole words.
    static func uses(of names: Set<String>, in text: String) -> [String] {
        let joined = code(text).joined(separator: "\n")
        return names.sorted().filter {
            joined.range(of: "\\b" + $0 + "\\b", options: .regularExpression) != nil
        }
    }

    /// Top-level functions and types a file declares, other than private ones.
    static func topLevelNames(in text: String) -> Set<String> {
        let pattern = "^(@\\w+\\s+)*(public\\s+|internal\\s+|final\\s+|nonisolated\\s+)*" +
            "(func|struct|class|enum|protocol|typealias)\\s+(\\w+)"
        var names: Set<String> = []
        for line in code(text) {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range(at: 4), in: line) else { continue }
            names.insert(String(line[range]))
        }
        return names
    }

    /// The mission ids the code names: in any string literal, as a whole
    /// word (so in an interpolation like "mission \\(x) defend" too), or as
    /// an enum case spelled in camel case (`case paidConvoy`).
    static func missionIDs(_ ids: [String], in text: String) -> [String] {
        let lines = code(text)
        let joined = lines.joined(separator: "\n")
        let literal = try? NSRegularExpression(pattern: "\"(?:[^\"\\\\\\n]|\\\\.)*\"")
        let literals = (literal?.matches(in: joined, range: NSRange(joined.startIndex..., in: joined)) ?? [])
            .compactMap { Range($0.range, in: joined).map { String(joined[$0]) } }
        return ids.filter { id in
            let word = "(?<![\\w-])" + NSRegularExpression.escapedPattern(for: id) + "(?![\\w-])"
            if literals.contains(where: { $0.range(of: word, options: .regularExpression) != nil }) { return true }
            let camel = id.split(separator: "-").enumerated()
                .map { $0.offset == 0 ? String($0.element) : $0.element.capitalized }.joined()
            return lines.contains { $0.range(of: "\\bcase\\s+" + camel + "\\b", options: .regularExpression) != nil }
        }
    }
}

/// A connection that ignores everything, for starting games in tests.
final class QuietDelegate: NetworkDelegateExtended {
    func gotData(data: Data, from: String, port: Int) {}
    func connectionStateChanged(connected: Bool) {}
}
