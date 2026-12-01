//
//  ExportCheckTests.swift
//  ParallaxCoreTests
//
//  Runs the export check (scripts/export/check_export.py, SSS-401) from a test run, so a studio value
//  written into the tree is caught by a local test run and not only by the merge check. It reads untracked
//  files too (--include-untracked), so a new file is caught before it is committed; files .gitignore keeps
//  out (build output) are not read. Skipped with the open-source stub, which has no closed terms to look for.
//

import XCTest

final class ExportCheckTests: XCTestCase {

    /// The test host runs in the App Sandbox, where /usr/bin/python3 and /usr/bin/git (xcrun shims) refuse
    /// to start. So the check runs with a python3 that is not a shim, and Xcode's own git, from its
    /// Developer folder (DEVELOPER_DIR, the test process's library paths, or /Applications/Xcode*.app).
    private var python: String? {
        ["/opt/homebrew/bin/python3", "/usr/local/bin/python3",
         "/Library/Frameworks/Python.framework/Versions/Current/bin/python3"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private var xcodeGit: String? {
        var developerFolders: [String] = []
        let environment = ProcessInfo.processInfo.environment
        if let dir = environment["DEVELOPER_DIR"] { developerFolders.append(dir) }
        // Xcode names its Developer folder in the test process's library paths.
        for value in environment.values {
            for part in value.split(separator: ":") {
                if let end = part.range(of: ".app/Contents/Developer") {
                    developerFolders.append(String(part[..<end.upperBound]))
                }
            }
        }
        let xctest = Bundle(for: XCTestCase.self).bundlePath
        if let platforms = xctest.range(of: "/Platforms/") { developerFolders.append(String(xctest[..<platforms.lowerBound])) }
        let apps = (try? FileManager.default.contentsOfDirectory(atPath: "/Applications")) ?? []
        developerFolders += apps.filter { $0.hasPrefix("Xcode") && $0.hasSuffix(".app") }.sorted()
            .map { "/Applications/\($0)/Contents/Developer" }
        return developerFolders.map { $0 + "/usr/bin/git" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func testTheExportCheckPasses_TrackedAndUntrackedFiles() throws {
        try skipWithTheStub()
        let python = try XCTUnwrap(python, "no python3 outside the xcrun shim (install one, for example with Homebrew)")
        let git = try XCTUnwrap(xcodeGit, "Xcode's git was not found beside XCTest")
        let repo = ClosedPackage.repo
        let process = Process()
        process.executableURL = URL(fileURLWithPath: python)
        process.arguments = ["-B", repo.appendingPathComponent("scripts/export/check_export.py").path,
                             "--repo", repo.path, "--include-untracked"]
        var environment = ProcessInfo.processInfo.environment
        environment["PARALLAXMISSIONS_DIR"] = ClosedPackage.folder.path
        environment["PARALLAX_GIT"] = git
        process.environment = environment
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0, output)
        XCTAssertTrue(output.hasPrefix("OK:"), output)
    }
}
