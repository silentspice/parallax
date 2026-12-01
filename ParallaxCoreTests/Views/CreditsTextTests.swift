//
//  CreditsTextTests.swift
//  ParallaxCoreTests
//
//  The MIT, Apache and Artistic licences ask for their notices in every
//  copy of the app, and the Credits screen is where every platform shows
//  them.
//

import XCTest
import NetrekProtocol
@testable import Parallax

final class CreditsTextTests: XCTestCase {

    private var licenseText: String {
        CreditsText.licenseSections.map { "\($0.title)\n\($0.body)" }.joined(separator: "\n")
    }

    func testAboutBox_IsNotTheOldClientsLine() {
        // The Mac About box reads NSHumanReadableCopyright. It once carried the 2020 swift-netrek line;
        // Darrell's notice belongs in Credits. The studio's line is held in StudioWordingTests (SSS-401).
        let line = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String ?? ""
        XCTAssertFalse(line.isEmpty)
        XCTAssertFalse(line.contains("Darrell Root"))
    }

    func testSwiftNetrek_CarriesDarrellRootsMITNotice() {
        XCTAssertTrue(licenseText.contains("Copyright (c) 2020 Darrell Root"))
        XCTAssertTrue(licenseText.contains("The above copyright notice and this permission notice shall be included"))
    }

    func testDarrellRoot_IsCreditedPersonally() {
        // Darrell Root is credited by name, as his licence notice always was.
        let prose = CreditsText.sections.map(\.body).joined(separator: "\n")
        XCTAssertFalse(prose.contains("Network Mom"))
        XCTAssertTrue(prose.contains("written by Darrell Root"))
    }

    func testSwiftNetrekCredit_SaysWhereParallaxCameFrom_NotHowItIsSold() {
        // The MIT License only asks for the notice. Pricing belongs in the
        // App Store listing, and the client is to be open-sourced at 1.0.
        let body = CreditsText.section("swift-netrek")?.body ?? ""
        XCTAssertTrue(body.contains("grew out of the open-source"))
        XCTAssertTrue(body.contains("Silent Spice builds Parallax on his work"))
        XCTAssertFalse(body.lowercased().contains("commercial"))
    }

    func testEveryLinkedPackage_HasANotice() {
        let names = OpenSourceNotices.all.map(\.name)
        XCTAssertEqual(names, ["Parallax", "Swift Netrek", "Swift Netrek Server", "NetrekProtocol", "NetrekServerLib",
                               "COW Netrek client", "Netrek Vanilla server", "SwiftCrypto", "SwiftLog"])
        XCTAssertTrue(OpenSourceNotices.all.allSatisfy { !$0.text.isEmpty })
    }

    // MARK: - The client's own licence and its packages' (SSS-404)

    private var repo: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func notice(_ name: String) -> OpenSourceNotice? {
        OpenSourceNotices.all.first { $0.name == name }
    }

    func testParallaxNotice_IsTheMITTextOfThisReposLicence() throws {
        // A build of this code is a copy of it, so its MIT notice ships in the app, exactly as LICENSE has it.
        let licence = try String(contentsOf: repo.appendingPathComponent("LICENSE"), encoding: .utf8)
        let parallax = try XCTUnwrap(notice("Parallax"))
        XCTAssertEqual(parallax.license, "MIT License")
        XCTAssertTrue(parallax.text.hasPrefix("MIT License"))
        XCTAssertTrue(parallax.text.hasSuffix("SOFTWARE."))
        XCTAssertTrue(licence.hasPrefix(parallax.text + "\n"),
                      "OpenSourceNotices.swift is out of date; run scripts/gen_open_source_notices.py")
        XCTAssertTrue(parallax.text.contains("Copyright (c) 2020 Darrell Root"))
    }

    func testNetrekProtocolNotice_CarriesItsMITLicence() throws {
        let netrekProtocol = try XCTUnwrap(notice("NetrekProtocol"))
        XCTAssertEqual(netrekProtocol.license, "MIT License")
        XCTAssertEqual(netrekProtocol.url, "https://github.com/silentspice/NetrekProtocol")
        XCTAssertTrue(netrekProtocol.text.contains("Copyright (c) 2020 Darrell Root"))
        XCTAssertTrue(netrekProtocol.text.contains("The above copyright notice and this permission notice shall be included"))
    }

    func testNetrekServerLibNotice_CarriesItsOwnMITLicence() throws {
        // The engine core's own MIT notice, with its 2026 line, besides Darrell Root's original server notice.
        let engine = try XCTUnwrap(notice("NetrekServerLib"))
        XCTAssertEqual(engine.license, "MIT License")
        XCTAssertEqual(engine.url, "https://github.com/silentspice/NetrekServerLib")
        XCTAssertTrue(engine.text.hasPrefix("MIT License"))
        XCTAssertTrue(engine.text.contains("Copyright (c) 2020 Darrell Root\nCopyright (c) 2026 "))
        XCTAssertTrue(engine.text.hasSuffix("SOFTWARE."))
    }

    func testVanillaServerNotices_AreCarriedAsAPrecaution() throws {
        // The engine follows the classic server's rules; its copyright.h and copyright2.h travel with it.
        let vanilla = try XCTUnwrap(notice("Netrek Vanilla server"))
        XCTAssertEqual(vanilla.url, "https://github.com/quozl/netrek-server")
        for line in ["Copyright (c) 1986", "Chris Guthrie", "Tedd Hadley", "Heiko Wengler", "Kevin P. Smith",
                     "notice appear in all copies."] {
            XCTAssertTrue(vanilla.text.contains(line), line)
        }
    }

    func testCOWNotices_AreRepeatedInCredits() throws {
        // NetrekProtocol's RCD code holds COW's code and texts, and COW's notices ask to be in every copy (SSS-289).
        let cow = try XCTUnwrap(notice("COW Netrek client"))
        XCTAssertEqual(cow.url, "https://github.com/quozl/netrek-client-cow")
        for line in ["Copyright (c) 1986   Chris Guthrie", "Kevin P. Smith Scott Silvey", "COW (BRM) authors",
                     "Hockey Lines added to COW by Nathan Doss Michael Kantner",
                     "Copyright 1989               Kevin P. Smith", "notice appear in all copies."] {
            XCTAssertTrue(cow.text.contains(line), line)
        }
    }

    func testTheOpenBuildsAbout_SaysTheCodeIsMIT() {
        let body = CreditsText.parallaxSection(about: nil, name: "Parallax").body
        XCTAssertTrue(body.contains("MIT License"))
        XCTAssertTrue(body.contains("(parallax-credits://licence-parallax)"))
        XCTAssertNotNil(CreditsText.section("licence-parallax"))
    }

    func testNoCreditsText_SaysProprietary() {
        // The client is open source from 1.0 (SSS-280); the studio build's own words come from its package.
        for section in CreditsText.groups.flatMap(\.sections) {
            let words = "\(section.title) \(section.summary) \(section.body)".lowercased()
            XCTAssertFalse(words.contains("proprietary"), section.id)
        }
    }

    func testApachePackages_ComeWithTheFullLicence() {
        XCTAssertTrue(OpenSourceNotices.apacheLicense.contains("TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION"))
        XCTAssertEqual(CreditsText.licenseSections.last?.title, "Apache License 2.0")
    }

    func testGraphicsCredits_KeepTheParallaxArtAsOurs() {
        let graphics = CreditsText.sections.first { $0.title == "Graphics" }?.body ?? ""
        XCTAssertTrue(graphics.contains("ship silhouettes were drawn for Parallax by Silent Spice"))
        XCTAssertTrue(graphics.contains("planet icons were made by Darrell Root"))
    }

    func testGraphicsCredits_NameTheClassicShipArtists() {
        // The optional Classic ship art ships in the app, so both sets of
        // sprites are credited again.
        let graphics = CreditsText.sections.first { $0.title == "Graphics" }?.body ?? ""
        XCTAssertTrue(graphics.contains("optional Classic ship art"))
        XCTAssertTrue(graphics.contains("Federation, Roman and Independent ship icons came from the MacTrek"))
        XCTAssertTrue(graphics.contains("Chris and Judith Lukassen, distributed under the Artistic License"))
        XCTAssertTrue(graphics.contains("Kazari and Orion ship icons are by the artist Pascal Gagnon"))
        // His licence asks that its terms be made clear on every reuse.
        XCTAssertTrue(graphics.contains("Creative Commons Attribution licence"))
        XCTAssertTrue(graphics.contains("https://creativecommons.org/licenses/by/2.0/fr/"))
    }

    func testSoundCredits_NameEachLicenceAndTheExplosionsAuthor() {
        // Checked on freesound 2026-11-12 (SSS-360): the jonccox set and the
        // explosion are CC BY 3.0.
        let sounds = CreditsText.section("sounds")?.body ?? ""
        XCTAssertTrue(sounds.contains("Attribution 3.0"))
        XCTAssertTrue(sounds.contains("https://creativecommons.org/licenses/by/3.0/"))
        XCTAssertTrue(sounds.contains("Teenke"))
        for id in ["175262", "175265", "175266", "175267", "175269", "175270", "399303"] {
            XCTAssertTrue(sounds.contains("https://freesound.org/s/\(id)/"), id)
        }
        // The whoosh is gone; the shields and cloak use our own sound (leak check 2026-11-24).
        XCTAssertFalse(sounds.contains("71852"))
        XCTAssertTrue(sounds.contains("parallax-shield.wav"))
        XCTAssertFalse(sounds.contains("\u{2014}"), "no em dashes")
        // Our own five sounds are CC BY 4.0 from 1.0, like the ship outlines (SSS-404).
        XCTAssertTrue(sounds.contains("Creative Commons Attribution 4.0"))
        XCTAssertTrue(sounds.contains("https://creativecommons.org/licenses/by/4.0/"))
    }

    func testMacTrek_CarriesTheArtisticLicenseAndWhereToGetIt() {
        // The Artistic License asks a binary to say where the Standard
        // Version can be had.
        let section = CreditsText.licenseSections.first { $0.title == "MacTrek (Artistic License)" }
        let body = section?.body ?? ""
        XCTAssertTrue(body.contains("MacTrek - Copyright (c) 2008 Chris Lukassen"))
        // Shown above the licence text.
        XCTAssertEqual(section?.url, "https://sourceforge.net/projects/mactrek/")
        XCTAssertTrue(body.contains("\"Standard Version\" refers to such a Package"))
        XCTAssertTrue(body.contains("THIS PACKAGE IS PROVIDED \"AS IS\""))
        // Parallax uses MacTrek's icons, not its code, so the notices of the
        // clients MacTrek grew from are not carried.
        XCTAssertFalse(body.contains("JTrek"))
    }

    // MARK: - Browsing (sections, links)

    private var allSections: [CreditsSection] { CreditsText.groups.flatMap(\.sections) }

    func testSectionIDs_AreUnique() {
        let ids = allSections.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testEveryLicence_IsInTheLicencesGroup() {
        let group = CreditsText.groups.first { $0.id == "licences" }
        XCTAssertEqual(group?.sections.map(\.title), CreditsText.licenseSections.map(\.title))
        XCTAssertTrue(group?.sections.allSatisfy(\.isLicence) ?? false)
    }

    func testEveryInScreenLink_OpensASectionThatExists() {
        let link = /\]\(parallax-credits:\/\/([^)]+)\)/
        let targets = CreditsText.sections.flatMap { $0.body.matches(of: link).map { String($0.output.1) } }
        XCTAssertFalse(targets.isEmpty)
        for target in targets {
            XCTAssertNotNil(CreditsText.section(target), target)
            XCTAssertEqual(CreditsText.sectionID(for: URL(string: "parallax-credits://\(target)")!), target)
        }
    }

    func testEveryWebLink_IsAWholeURL() {
        let link = /\]\(([^)]+)\)/
        for section in CreditsText.sections {
            for match in section.body.matches(of: link) {
                let target = String(match.output.1)
                guard !target.hasPrefix("parallax-credits:") else { continue }
                XCTAssertTrue(target.hasPrefix("https://") || target.hasPrefix("mailto:"), "\(section.id): \(target)")
                XCTAssertNotNil(URL(string: target), target)
            }
        }
    }

    func testOnAppleTV_LinksReadAsWordsAndAddress() {
        let plain = GuideText.plain("See [Gytha](https://github.com/quozl/gytha) and [its licence](parallax-credits://licence-mactrek).",
                                      showAddresses: true)
        XCTAssertEqual(plain, "See Gytha (github.com/quozl/gytha) and its licence.")
        XCTAssertEqual(GuideText.plain("[https://example.com/a](https://example.com/a)", showAddresses: true),
                       "example.com/a")
        XCTAssertEqual(GuideText.plain("at [studio.example/app](https://studio.example/app/)", showAddresses: true),
                       "at studio.example/app")
        XCTAssertEqual(GuideText.plain("[help@studio.example](mailto:help@studio.example)", showAddresses: true),
                       "help@studio.example")
    }

    func testWebLinks_AreNotOurInScreenLinks() {
        XCTAssertNil(CreditsText.sectionID(for: CreditsLinks.source))
    }

    func testProse_HasNoEmDashesOrDoubleSpaces() {
        for section in CreditsText.sections {
            XCTAssertFalse(section.body.contains("—"), section.id)
            XCTAssertFalse(section.body.contains(".  "), section.id)
            XCTAssertFalse(section.summary.isEmpty, section.id)
        }
    }

    func testPriorClientCredits_StayInPlace() {
        // They credit code and help, not art, so they stay.
        let titles = CreditsText.sections.map(\.title)
        XCTAssertTrue(titles.contains("Prior Netrek Client: MacTrek"))
        XCTAssertTrue(titles.contains("Prior Netrek Client: Gytha"))
    }
}
