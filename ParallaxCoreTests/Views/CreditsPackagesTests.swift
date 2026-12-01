//
//  CreditsPackagesTests.swift
//  ParallaxCoreTests
//
//  A package the studio's build adds (the provider's packageNotices, SSS-402)
//  is a full Credits section: it is placed in the licences group wherever that
//  group sits, "Expand all" opens it, a parallax-credits link reaches it, and
//  the Apache section names it when it is Apache-licensed.
//

import XCTest
@testable import Parallax
import SinglePlayerAPI

final class CreditsPackagesTests: XCTestCase {

    private let mit = PackageNotice(name: "Example Kit", url: "https://example.org/kit", license: "MIT License",
                                    text: "Copyright (c) 2020 Example")
    private let apache = PackageNotice(name: "Example Server", url: "https://example.org/server",
                                       license: "Apache License 2.0", text: "Example NOTICE")

    private func groups(_ packages: [PackageNotice]) -> [CreditsGroup] {
        CreditsText.groups(about: nil, name: "Parallax", packages: packages)
    }

    // MARK: - Placing the notices

    func testTheNotices_GoInTheLicencesGroupWhereverItIs() throws {
        var reordered = groups([])
        reordered.append(CreditsGroup(id: "later", title: "Later", sections: []))
        let placed = try XCTUnwrap(CreditsText.addingPackages([mit], to: reordered))
        let licences = try XCTUnwrap(placed.first { $0.id == "licences" })
        XCTAssertTrue(licences.sections.contains { $0.id == "licence-example-kit" })
        XCTAssertEqual(placed.last?.id, "later")
    }

    func testWithNoLicencesGroup_TheNoticesAreRefused() {
        let none = groups([]).filter { $0.id != "licences" }
        XCTAssertNil(CreditsText.addingPackages([mit], to: none))
    }

    func testTheOpenGroups_HaveALicencesGroup() {
        XCTAssertNotNil(CreditsText.addingPackages([mit], to: groups([])))
    }

    // MARK: - Finding and opening them

    func testExpandAll_OpensTheAddedSection() {
        let ids = CreditsText.allSectionIDs(in: groups([mit]))
        XCTAssertTrue(ids.contains("licence-example-kit"))
        XCTAssertFalse(CreditsText.allSectionIDs(in: groups([])).contains("licence-example-kit"))
    }

    func testALink_ReachesTheAddedSection() throws {
        let built = groups([mit])
        let id = try XCTUnwrap(CreditsText.sectionID(for: URL(string: "parallax-credits://licence-example-kit")!))
        XCTAssertEqual(CreditsText.section(id, in: built)?.title, "Example Kit (MIT License)")
        XCTAssertEqual(CreditsText.group(of: id, in: built)?.id, "licences")
        XCTAssertNil(CreditsText.section(id, in: groups([])))
    }

    // MARK: - The Apache section

    func testTheApacheSection_NamesTheOpenApachePackages() {
        XCTAssertEqual(CreditsText.licenseSections(adding: []).last?.summary, "The full licence, for SwiftCrypto and SwiftLog.")
    }

    func testTheApacheSection_NamesAnAddedApachePackage() {
        XCTAssertEqual(CreditsText.licenseSections(adding: [mit, apache]).last?.summary,
                       "The full licence, for Example Server, SwiftCrypto and SwiftLog.")
    }

    func testTheNameList_ReadsAsASentence() {
        XCTAssertEqual(CreditsText.namesList(["A"]), "A")
        XCTAssertEqual(CreditsText.namesList(["A", "B"]), "A and B")
        XCTAssertEqual(CreditsText.namesList(["A", "B", "C"]), "A, B and C")
    }
}
