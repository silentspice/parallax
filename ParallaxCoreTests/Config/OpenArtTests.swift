//
//  OpenArtTests.swift
//  ParallaxCoreTests
//
//  The studio's own art (app icon, achievement badges, launch mark) is private
//  (SSS-393). The open tree builds against placeholders from the stub package,
//  and nothing of the closed art may creep back in.
//

import XCTest
import SinglePlayerAPI
@testable import Parallax

final class OpenArtTests: XCTestCase {
    private var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func text(_ path: String) throws -> String {
        try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8)
    }

    /// Every folder in the tree, skipping build output and git.
    private func folders() throws -> [String] {
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: repo, includingPropertiesForKeys: [.isDirectoryKey]))
        var found: [String] = []
        for case let url as URL in walker {
            let name = url.lastPathComponent
            if [".git", "build", ".build", "DerivedData"].contains(name) { walker.skipDescendants(); continue }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                found.append(url.path.replacingOccurrences(of: repo.path + "/", with: ""))
            }
        }
        return found
    }

    func testTheClosedArtIsNotInTheOpenTree() throws {
        for folder in try folders() {
            // The stub's placeholders have the same names; testTheStub* below holds them.
            if folder.hasPrefix("scripts/stub-ParallaxMissions") { continue }
            let name = (folder as NSString).lastPathComponent
            XCTAssertFalse(name.hasSuffix(".brandassets"), "\(folder): the tvOS icon is studio art")
            XCTAssertNotEqual(name, "AppIcon.icon", folder)
            XCTAssertFalse(name.hasPrefix("Badge-") && name.hasSuffix(".imageset"), "\(folder): achievement badges are studio art")
            XCTAssertNotEqual(name, "LaunchMark.imageset", folder)
            XCTAssertFalse(["design/app-icon", "design/achievements", "design/launch-screen"].contains(folder),
                           "\(folder): the sources of the closed art are private")
        }
    }

    /// Every file in the tree (outside build output and the stub's placeholders).
    private func files() throws -> [String] {
        let walker = try XCTUnwrap(FileManager.default.enumerator(at: repo, includingPropertiesForKeys: [.isDirectoryKey]))
        var found: [String] = []
        for case let url as URL in walker {
            let name = url.lastPathComponent
            if [".git", "build", ".build", "DerivedData"].contains(name) { walker.skipDescendants(); continue }
            let relative = url.path.replacingOccurrences(of: repo.path + "/", with: "")
            if relative.hasPrefix("scripts/stub-ParallaxMissions") { walker.skipDescendants(); continue }
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory != true { found.append(relative) }
        }
        return found
    }

    /// File names too: the badge pictures, the icon's layers and its ship source, and any icon set.
    func testTheClosedArtFilesAreNotInTheOpenTree() throws {
        let closed: Set<String> = Set(MissionBadge.allCases.map { $0.rawValue + ".png" })
            .union(["square-1-background.svg", "square-2-rings.svg", "square-3-ship.svg", "ship-src.png", "mkmasks.py", "build_all.py"])
        let all = try files()
        XCTAssertGreaterThan(all.count, 300)
        for file in all {
            let name = (file as NSString).lastPathComponent
            XCTAssertFalse(closed.contains(name), "\(file) is closed studio art")
        }
        for folder in try folders() {
            XCTAssertFalse(folder.hasSuffix(".appiconset"), "\(folder): an icon set is studio art")
        }
    }

    /// The ship outlines stay open and rebuildable here: the generator's trace inputs are in the tree.
    func testTheShipGeneratorsInputsAreInTheOpenTree() throws {
        for layer in ["hull", "lines", "stripe"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: repo.appendingPathComponent("design/ships/trace/t-\(layer).svg").path),
                          "t-\(layer).svg")
        }
        let generator = try text("design/ships/fed_family.py")
        XCTAssertTrue(generator.contains("TRACE = os.path.join(HERE, \"trace\")"))
        XCTAssertFalse(generator.contains("\"app-icon\""), "fed_family.py must not read the closed icon folder")
    }

    /// Docs may name the private art's folders only as ParallaxMissions' own. Every file is read, tests too.
    func testDocsPointAtThePrivateArtAsPrivate() throws {
        let closedFolders = ["design/app-icon", "design/achievements", "design/launch-screen"]
        let me = "ParallaxCoreTests/Config/OpenArtTests.swift"
        for file in try files() where (file.hasSuffix(".md") || file.hasSuffix(".py") || file.hasSuffix(".swift")) && file != me {
            guard let body = try? String(contentsOf: repo.appendingPathComponent(file), encoding: .utf8) else { continue }
            for line in body.split(separator: "\n") {
                for folder in closedFolders where line.contains(folder) {
                    XCTAssertTrue(line.contains("ParallaxMissions/" + folder) || line.contains("ParallaxMissions' " + folder)
                                  || line.contains("ParallaxMissions repo"), "\(file) names \(folder) as if it were here: \(line.prefix(90))")
                }
            }
        }
    }

    /// The wordmark is the studio's (SSS-399): it must not come back into the source here. The studio's colour
    /// values, in any text spelling, are refused by the export check (scripts/export/check_export.py, SSS-401),
    /// which reads every exported file, tests included, against the private list; this tree names none of them.
    func testTheWordmarkIsNotInTheOpenSource() throws {
        let me = "ParallaxCoreTests/Config/OpenArtTests.swift"
        var read = 0
        for file in try files() where file.hasSuffix(".swift") && file != me {
            guard let body = try? String(contentsOf: repo.appendingPathComponent(file), encoding: .utf8) else { continue }
            read += 1
            XCTAssertFalse(body.contains("ParallaxWordmark"), "\(file) names the wordmark, which is the studio's")
        }
        XCTAssertGreaterThan(read, 100)
        XCTAssertFalse(FileManager.default.fileExists(atPath: repo.appendingPathComponent("Shared/Views/Brand/ParallaxWordmark.swift").path))
    }

    /// Asset catalogs and icon files are read for their colour numbers, not their text (StudioColourScan): a
    /// colorset or an icon.json holding a studio colour in any spelling fails here. Every folder is read.
    func testNoStudioColourIsInAnAssetFileHere() throws {
        try skipWithTheStub()   // the stub has no studio colours to look for
        var read = 0
        for file in try files() where file.hasSuffix(".json") {
            guard let data = try? Data(contentsOf: repo.appendingPathComponent(file)) else { continue }
            read += 1
            let found = StudioColourScan.find(in: data)
            XCTAssertEqual(found, [], "\(file) holds the studio colour(s) \(found.sorted())")
        }
        XCTAssertGreaterThan(read, 20, "the asset files were read")
    }

    /// The studio's launch colour comes from the private catalogs (or the stub's): they must be beside the repo,
    /// for iPad and Apple TV, or the project builds and the app flashes at launch.
    func testTheLaunchColourIsBesideTheRepo() {
        let siblings = repo.deletingLastPathComponent().appendingPathComponent("ParallaxMissions/Assets")
        for platform in ["iPad", "TV"] {
            let path = siblings.appendingPathComponent("\(platform)/StudioArt.xcassets/LaunchBackground.colorset/Contents.json").path
            XCTAssertTrue(FileManager.default.fileExists(atPath: path),
                          "../ParallaxMissions has no LaunchBackground colour for \(platform): update it, or run scripts/bootstrap.sh again for a stub")
        }
    }

    /// The launch screen's colour is read before any Swift runs, so it is an asset: the studio's is in the
    /// private catalogs and the stub has a neutral one. The open catalogs have none of their own.
    func testTheLaunchColourIsNotInTheOpenCatalogs() throws {
        let launchSets = try folders().filter { ($0 as NSString).lastPathComponent == "LaunchBackground.colorset" }
        XCTAssertEqual(launchSets.filter { !$0.hasPrefix("scripts/stub-ParallaxMissions") }, [], "the launch colour is private art")
        for platform in ["iPad", "TV"] {
            let path = "scripts/stub-ParallaxMissions/Assets/\(platform)/StudioArt.xcassets/LaunchBackground.colorset/Contents.json"
            let body = try text(path)
            XCTAssertTrue(body.contains("\"red\""), path)
            XCTAssertEqual(StudioColourScan.find(in: Data(body.utf8)), [], "the stub's launch colour is neutral")
        }
    }

    /// One wording about the ship art in every licence file: CC BY 4.0 from the 1.0 release, the files carved out of
    /// the grant of the main licence, and the brand note.
    func testTheShipArtsLicenceSaysTheSameEverywhere() throws {
        let sentences = [
            "The ship outlines are CC BY 4.0 from the public release of Parallax 1.0.",
            "The ship art files (ShipArtPaths.swift, ShipSilhouettes.swift, ParallaxShipShapes.swift and the files in design/ships) "
                + "are not covered by the main licence in this repository; the CC BY 4.0 licence covers them instead.",
            "This licence does not cover the Parallax name, icon or wordmark, and does not grant any right to use them to suggest endorsement.",
        ]
        for file in ["design/ships/README.md", "design/ships/LICENSE.md", "LICENSE"] {
            var body = try text(file).replacingOccurrences(of: "\n", with: " ")
            while body.contains("  ") { body = body.replacingOccurrences(of: "  ", with: " ") }
            for sentence in sentences { XCTAssertTrue(body.contains(sentence), "\(file) lacks: \(sentence.prefix(60))") }
            XCTAssertFalse(body.contains("—"), file)
        }
    }

    func testTheProjectTakesTheStudioArtFromBesideTheRepo() throws {
        let project = try text("Parallax.xcodeproj/project.pbxproj")
        for path in ["../ParallaxMissions/Assets/AppIcon.icon", "../ParallaxMissions/Assets/iPad/StudioArt.xcassets",
                     "../ParallaxMissions/Assets/Mac/StudioArt.xcassets", "../ParallaxMissions/Assets/TV/StudioArt.xcassets"] {
            XCTAssertTrue(project.contains("path = \(path);"), path)
        }
        XCTAssertFalse(project.contains("path = AppIcon.icon;"))
        XCTAssertTrue(project.contains("ASSETCATALOG_COMPILER_APPICON_NAME = \"$(PARALLAX_TVOS_APPICON_NAME)\";"))
        XCTAssertFalse(project.contains("App Icon & Top Shelf Image"), "the studio's icon set name is in Studio.xcconfig")
        XCTAssertTrue(try text("Config/Shared.xcconfig").contains("PARALLAX_TVOS_APPICON_NAME = Placeholder Icon"))
    }

    // MARK: - The stub's placeholders

    private func stubFile(_ path: String) -> URL {
        repo.appendingPathComponent("scripts/stub-ParallaxMissions/Assets/" + path)
    }

    private func names(under root: URL) -> [String] {
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        return (walker?.allObjects as? [URL] ?? []).map { $0.lastPathComponent }
    }

    /// The stub has the same catalogs, paths and names the project needs, with placeholder art.
    func testTheStubHasPlaceholdersForEveryPlace() {
        for path in ["AppIcon.icon/icon.json", "iPad/StudioArt.xcassets/Contents.json", "Mac/StudioArt.xcassets/Contents.json",
                     "TV/StudioArt.xcassets/Contents.json", "iPad/StudioArt.xcassets/LaunchMark.imageset/LaunchMark.png",
                     "TV/StudioArt.xcassets/LaunchMark.imageset/LaunchMark@2x.png",
                     "TV/StudioArt.xcassets/Placeholder Icon.brandassets/Contents.json"] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: stubFile(path).path), path)
        }
    }

    func testTheStubIconIsNamedPlaceholderEverywhere() throws {
        let icon = try String(contentsOf: stubFile("AppIcon.icon/icon.json"), encoding: .utf8)
        XCTAssertTrue(icon.contains("placeholder-ring"))
        XCTAssertFalse(icon.contains("square-3-ship"), "the studio's layer names must not appear in the stub")
        let brand = stubFile("TV/StudioArt.xcassets/Placeholder Icon.brandassets")
        let stacks = try FileManager.default.contentsOfDirectory(atPath: brand.path).filter { $0.hasSuffix(".imagestack") }
        XCTAssertEqual(stacks.count, 2)
        for stack in stacks { XCTAssertTrue(stack.hasPrefix("Placeholder Icon"), stack) }
    }

    func testTheStubHasNoStudioArt() {
        for root in ["iPad", "Mac", "TV"] {
            for name in names(under: stubFile(root)) {
                XCTAssertFalse(name.hasPrefix("Badge-"), name)
                XCTAssertNotEqual(name, "App Icon & Top Shelf Image.brandassets")
            }
        }
        XCTAssertFalse(names(under: stubFile("")).contains { $0.hasPrefix("square-") })
    }
}
