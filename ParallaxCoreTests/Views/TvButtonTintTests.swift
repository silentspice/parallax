//
//  TvButtonTintTests.swift
//  ParallaxCoreTests
//
//  On Apple TV `.tint(...)` fills a focused button or switch with the colour
//  and hides its label: Skirmish's Back and Start Skirmish and the
//  briefing's "About this ship" showed as blank cyan pills (SSS-365). Every
//  `.tint(` in shared code must be compiled out of the tvOS build.
//

import XCTest

final class TvButtonTintTests: XCTestCase {

    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    func testNoTintReachesAppleTV() throws {
        var offenders: [String] = []
        for folder in ["Shared", "ParallaxTVOS"] {
            let base = repoRoot.appendingPathComponent(folder)
            let files = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil)?
                .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
            for file in files {
                let source = try String(contentsOf: file, encoding: .utf8)
                for line in TintScan.tvOSLines(containing: ".tint(", in: source) {
                    offenders.append("\(folder)/\(file.lastPathComponent):\(line)")
                }
            }
        }
        XCTAssertEqual(offenders, [], "wrap these in #if !os(tvOS)")
    }

    // The scanner itself.

    func testScan_GuardedLinesAreSkipped() {
        let source = """
        a
            #if !os(tvOS)
            .tint(x)
            #endif
        #if os(tvOS)
        tv
        #else
        .tint(y)
        #endif
        #if os(iOS)
        .tint(z)
        #endif
        .tint(w)
        """
        XCTAssertEqual(TintScan.tvOSLines(containing: ".tint(", in: source), [13])
    }

    func testScan_TvOnlyBranchIsChecked() {
        let source = """
        #if os(tvOS)
        .tint(x)
        #else
        ok
        #endif
        #if DEBUG
        .tint(y)
        #endif
        """
        XCTAssertEqual(TintScan.tvOSLines(containing: ".tint(", in: source), [2, 7])
    }
}

/// Finds lines that the tvOS build compiles, from the `#if` blocks around
/// them. Enough for this code base's conditions, not a full parser.
enum TintScan {
    private struct Block {
        var condition: String
        var inElse: Bool

        var excludesTvOS: Bool {
            let mentionsTV = condition.contains("os(tvOS)")
            let notTV = condition.contains("!os(tvOS)")
            let otherOS = condition.contains("os(iOS)") || condition.contains("os(macOS)")
            let ifBranchSkipsTV = notTV || (otherOS && !mentionsTV)
            let ifBranchIsTVOnly = mentionsTV && !notTV && !condition.contains("||")
            return inElse ? ifBranchIsTVOnly : ifBranchSkipsTV
        }
    }

    static func tvOSLines(containing needle: String, in source: String) -> [Int] {
        var stack: [Block] = []
        var found: [Int] = []
        for (index, raw) in source.components(separatedBy: "\n").enumerated() {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#if ") {
                stack.append(Block(condition: String(line.dropFirst(4)), inElse: false))
            } else if line.hasPrefix("#elseif ") {
                if !stack.isEmpty { stack[stack.count - 1] = Block(condition: String(line.dropFirst(8)), inElse: false) }
            } else if line.hasPrefix("#else") {
                if !stack.isEmpty { stack[stack.count - 1].inElse = true }
            } else if line.hasPrefix("#endif") {
                _ = stack.popLast()
            } else if line.contains(needle), !line.hasPrefix("//"), !stack.contains(where: \.excludesTvOS) {
                found.append(index + 1)
            }
        }
        return found
    }
}
