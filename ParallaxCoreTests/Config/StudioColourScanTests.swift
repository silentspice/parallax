//
//  StudioColourScanTests.swift
//  ParallaxCoreTests
//
//  The open tree must not hold the studio's colour values, in any spelling an asset can use (SSS-399):
//  hex strings, 0 to 255 numbers, fractions, and "extended-srgb:0.04,0.10,0.20" strings, in a .colorset or
//  an icon.json. The scan reads the numbers and compares them to the studio's colours, within a small
//  tolerance, rather than looking for text. The studio's cyan is the open ship art's hull colour and is
//  not in the list. The colours come from the private package (SSS-401); the text spellings of them are
//  the export check's (scripts/export/check_export.py).
//

import XCTest
import ParallaxMissions
import SinglePlayerAPI

enum StudioColourScan {
    /// The studio's colours as 0xRRGGBB, from the private package's palette (SSS-401: the open tree names none
    /// of them). Not the cyan, which the open ship art uses, and not white. Empty with the open-source stub,
    /// which has no studio colours to leak.
    static let studio: [String: UInt32] = {
        guard let p = makeBrandPalette() else { return [:] }
        return ["navy": p.navy, "navyDeep": p.navyDeep, "gold": p.gold, "orange": p.orange, "red": p.red,
                "bronze": p.bronze, "silver": p.silver, "violet": p.violet, "hull": p.hull, "stripe": p.stripe,
                "goldHighlight": p.goldHighlight, "goldDeep": p.goldDeep]
    }()
    static let tolerance = 0.01

    /// The names of the studio colours found in a JSON document.
    static func find(in data: Data, colours: [String: UInt32] = studio) -> Set<String> {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var found = Set<String>()
        walk(json) { rgb in
            for (name, hex) in colours where close(rgb, hex) { found.insert(name) }
        }
        return found
    }

    private static func close(_ rgb: (Double, Double, Double), _ hex: UInt32) -> Bool {
        let want = (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
        return abs(rgb.0 - want.0) < tolerance && abs(rgb.1 - want.1) < tolerance && abs(rgb.2 - want.2) < tolerance
    }

    /// A number as a 0 to 1 channel: "0x0B", "11" (0 to 255) or "0.043" (already a fraction).
    static func channel(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, !(value is Bool) { return normalise(number.doubleValue, isFraction: "\(number)".contains(".")) }
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if text.lowercased().hasPrefix("0x"), let n = UInt32(text.dropFirst(2), radix: 16) { return Double(n) / 255 }
        guard let n = Double(text) else { return nil }
        return normalise(n, isFraction: text.contains("."))
    }

    private static func normalise(_ n: Double, isFraction: Bool) -> Double {
        isFraction || n <= 1 ? n : n / 255
    }

    private static func walk(_ node: Any, _ found: ((Double, Double, Double)) -> Void) {
        if let dict = node as? [String: Any] {
            if let r = channel(dict["red"]), let g = channel(dict["green"]), let b = channel(dict["blue"]) { found((r, g, b)) }
            for value in dict.values { walk(value, found) }
        } else if let array = node as? [Any] {
            for value in array { walk(value, found) }
        } else if let text = node as? String, let colon = text.firstIndex(of: ":"), (text[..<colon].contains("srgb") || text[..<colon].contains("p3")) {
            // "extended-srgb:0.04314,0.10196,0.20000,1.00000"
            let parts = text[text.index(after: colon)...].split(separator: ",").map { channel(String($0)) }
            if parts.count >= 3, let r = parts[0], let g = parts[1], let b = parts[2] { found((r, g, b)) }
        }
    }
}

final class StudioColourScanTests: XCTestCase {
    /// Made-up colours, so the scan is tested without naming the studio's: "deep" is 0x0C1B34
    /// (12, 27, 52), "sand" 0xD4B26A and "teal" 0x2BB5C0.
    private let colours: [String: UInt32] = ["deep": 0x0C1B34, "sand": 0xD4B26A, "teal": 0x2BB5C0]

    private func find(_ data: Data) -> Set<String> { StudioColourScan.find(in: data, colours: colours) }

    private func json(_ text: String) -> Data { Data(text.utf8) }

    private func colorset(_ red: String, _ green: String, _ blue: String) -> Data {
        json("""
        {"colors":[{"color":{"color-space":"srgb","components":{"alpha":"1.000","blue":"\(blue)","green":"\(green)","red":"\(red)"}},"idiom":"universal"}],"info":{"author":"xcode","version":1}}
        """)
    }

    func testAColourIsFoundInEverySpellingAnAssetCanUse() {
        XCTAssertEqual(find(colorset("0x0C", "0x1B", "0x34")), ["deep"], "hex strings")
        XCTAssertEqual(find(colorset("12", "27", "52")), ["deep"], "0 to 255 numbers")
        XCTAssertEqual(find(colorset("0.047", "0.106", "0.204")), ["deep"], "fractions")
        XCTAssertEqual(find(colorset("0.04706", "0.10588", "0.20392")), ["deep"], "longer fractions")
        let numbers = json("""
        {"colors":[{"color":{"components":{"red":12,"green":27,"blue":52,"alpha":1}}}]}
        """)
        XCTAssertEqual(find(numbers), ["deep"], "JSON numbers, not strings")
        let icon = json("""
        {"fill":{"solid":"extended-srgb:0.04706,0.10588,0.20392,1.00000"},"groups":[]}
        """)
        XCTAssertEqual(find(icon), ["deep"], "an icon.json fill")
        let gradient = json("""
        {"fill":{"automatic-gradient":"display-p3:0.16863,0.70980,0.75294,1.00000"}}
        """)
        XCTAssertEqual(find(gradient), ["teal"])
    }

    func testOtherColoursAreFoundToo() {
        XCTAssertEqual(find(colorset("0xD4", "0xB2", "0x6A")), ["sand"])
    }

    func testNeutralAndOpenColoursAreNotFlagged() {
        XCTAssertEqual(find(colorset("0x2B", "0x2B", "0x2E")), [], "the stub's grey")
        XCTAssertEqual(find(colorset("0x3F", "0xD3", "0xFF")), [], "the open ship art's cyan")
        XCTAssertEqual(find(colorset("1.000", "1.000", "1.000")), [], "white")
        XCTAssertEqual(find(colorset("0.10", "0.10", "0.20")), [], "close to deep but not within the tolerance")
        XCTAssertEqual(find(Data("not json".utf8)), [])
    }

    /// With the real package the scan looks for the studio's twelve colours; the stub has none.
    func testTheStudioColoursComeFromThePrivatePackage() throws {
        try skipWithTheStub()
        XCTAssertEqual(StudioColourScan.studio.count, 12)
        let palette = try XCTUnwrap(makeBrandPalette())
        XCTAssertFalse(StudioColourScan.studio.values.contains(palette.cyan), "the cyan is open")
    }
}
