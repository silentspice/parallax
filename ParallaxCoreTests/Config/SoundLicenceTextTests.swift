//
//  SoundLicenceTextTests.swift
//  ParallaxCoreTests
//
//  LICENSE and README.md count the sound files by origin. When a sound was replaced (SSS-337) the counts
//  went stale, so these tests count the files in Shared/Sounds and hold both texts to them.
//

import XCTest

final class SoundLicenceTextTests: XCTestCase {
    private var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private let numbers = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    private func text(_ path: String) throws -> String {
        // Line breaks fall anywhere in the prose, so compare with single spaces.
        let raw = try String(contentsOf: repo.appendingPathComponent(path), encoding: .utf8)
        return raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func sounds() throws -> (freesound: Int, own: Int) {
        let names = try FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent("Shared/Sounds").path)
            .filter { $0.hasSuffix(".wav") || $0.hasSuffix(".mp3") }
        let own = names.filter { $0.hasPrefix("parallax-") }.count
        return (names.count - own, own)
    }

    func testTheLicenceCountsEachKindOfSound() throws {
        let (freesound, own) = try sounds()
        let licence = try text("LICENSE")
        XCTAssertTrue(licence.contains("\(numbers[freesound]) are from freesound.org"),
                      "LICENSE should say \(numbers[freesound]) sounds are from freesound.org")
        XCTAssertTrue(licence.contains("Parallax's own \(numbers[own]) are under CC BY 4.0"),
                      "LICENSE should say Parallax's own \(numbers[own])")
    }

    func testTheReadmeCountsParallaxsOwnSounds() throws {
        let (_, own) = try sounds()
        let readme = try text("README.md")
        XCTAssertTrue(readme.contains("The \(numbers[own]) sounds made for Parallax are under CC BY 4.0"),
                      "README.md should say \(numbers[own]) sounds were made for Parallax")
        XCTAssertFalse(readme.contains("CC0"), "no CC0 sound is left (SSS-337)")
    }
}
