//
//  CreditsStudioTests.swift
//  ParallaxCoreTests
//
//  The open tree keeps the studio only as the original author. Contact, privacy
//  and the description of the official app come from the studio's build (SSS-398).
//

import XCTest
import ParallaxMissions
import NetrekProtocol
import SinglePlayerAPI
@testable import Parallax

@MainActor
final class CreditsStudioTests: XCTestCase {
    private let studioAbout = AppAbout(summary: "Studio summary.", body: "Studio body, [a link](https://example.org).")

    func testWithNoStudioDescription_TheOpenWordsShow() {
        let section = CreditsText.parallaxSection(about: nil, name: "Netrek Client")
        XCTAssertEqual(section.id, "parallax")
        XCTAssertEqual(section.title, "Netrek Client")
        XCTAssertTrue(section.body.hasPrefix("This is a build of the open-source Netrek client first developed by Lismond Bernard "
                       + "at Silent Spice. It isn't the Parallax app from the App Store, and Silent Spice doesn't support it.\n"))
        XCTAssertFalse(section.summary.isEmpty)
    }

    func testTheOpenWords_NameTheAuthorAndNoAddress() {
        let section = CreditsText.parallaxSection(about: nil, name: "Netrek Client")
        let text = section.summary + section.body
        XCTAssertTrue(text.contains("Lismond Bernard at Silent Spice"))
        XCTAssertFalse(text.contains("@"))
        XCTAssertFalse(text.contains("http"))
        XCTAssertFalse(text.contains("—"))
    }

    /// What this build's Credits say about the app names no studio host (SSS-401): with the open-source stub
    /// the config names no host and the About section and tagline have no domain-shaped word at all; the
    /// studio build names exactly the hosts its own config sets.
    @MainActor
    func testThisBuildsCredits_NameNoStudioHost() throws {
        let catalog = MissionCatalog(defaults: makeScratchDefaults(), provider: makeSinglePlayerProvider())
        let about: AppAbout? = catalog.provider.appAbout
        let sections: [CreditsSection] = CreditsText.groups(about: about, name: StudioConfig.current.displayName)
            .flatMap { $0.sections }
        // The text that says what this build is and who made it; the licence and credit sections name
        // other projects' addresses (github.com and so on) on purpose.
        let parallax = sections.first { $0.id == "parallax" }
        var text = (parallax?.summary ?? "") + "\n" + (parallax?.body ?? "")
        text += "\n" + CreditsText.tagline(about: about)
        XCTAssertNotNil(parallax)
        let config = StudioConfig.current
        var hosts: [String] = []
        for address in [config.websiteAddress, config.supportEmail, config.privacyPageAddress] {
            guard let first = address.split(separator: "/").first else { continue }
            let host = String(first.split(separator: "@").last ?? first)
            if !host.isEmpty { hosts.append(host) }
        }
        if ClosedPackage.isStub {
            XCTAssertEqual(hosts, [], "the stub's config names no studio host")
            XCTAssertEqual(CreditsHostScan.domains(in: text), [], "the open build's About text names a web or mail host")
        } else {
            XCTAssertFalse(hosts.isEmpty, "the studio's config names its hosts")
        }
        for host in hosts where !ClosedPackage.isStub {
            XCTAssertTrue(text.contains(host), "the studio build's Credits name \(host), from its own config")
        }
    }

    func testWithAStudioDescription_ItReplacesTheOpenWords() {
        let section = CreditsText.parallaxSection(about: studioAbout, name: "Parallax")
        XCTAssertEqual(section.body, studioAbout.body)
        XCTAssertEqual(section.summary, studioAbout.summary)
    }

    func testTheCreditsGroups_UseTheDescriptionAndNameGiven() {
        let open = CreditsText.groups(about: nil, name: "Netrek Client")
        XCTAssertEqual(open.first?.title, "Netrek Client")
        XCTAssertEqual(open.first?.sections.first?.title, "Netrek Client")
        XCTAssertEqual(open.first?.sections.first?.body, CreditsText.parallaxSection(about: nil, name: "Netrek Client").body)
        let studio = CreditsText.groups(about: studioAbout, name: "Parallax")
        XCTAssertEqual(studio.first?.sections.first?.body, studioAbout.body)
        XCTAssertEqual(studio.first?.title, "Parallax")
        // only the first section differs; the rest of the groups are the same fixed ones
        XCTAssertEqual(open.dropFirst().map(\.id), studio.dropFirst().map(\.id))
        XCTAssertEqual(open.first?.sections.dropFirst().map(\.id), studio.first?.sections.dropFirst().map(\.id))
    }

    /// No state is carried between catalogs: a catalog with the open provider gives the open
    /// words even after a catalog with a studio description existed.
    func testACatalogGivesItsOwnProvidersDescription() {
        let studioCatalog = MissionCatalog(defaults: UserDefaults(suiteName: "CreditsStudioTests.a")!,
                                           provider: AboutProvider(about: studioAbout))
        let openCatalog = MissionCatalog(defaults: UserDefaults(suiteName: "CreditsStudioTests.b")!,
                                         provider: NoSinglePlayerProvider())
        XCTAssertEqual(CreditsText.groups(about: studioCatalog.provider.appAbout, name: "Parallax").first?.sections.first?.body, studioAbout.body)
        XCTAssertNil(openCatalog.provider.appAbout)
        XCTAssertEqual(CreditsText.groups(about: openCatalog.provider.appAbout, name: "Netrek Client").first?.sections.first?.body,
                       CreditsText.parallaxSection(about: nil, name: "Netrek Client").body)
    }

    /// The fixed groups are built once.
    func testTheFixedGroupsAreCached() {
        XCTAssertEqual(CreditsText.groups(about: nil, name: "A").last?.id, "licences")
        XCTAssertEqual(CreditsText.licenseSections.count, CreditsText.groups(about: nil, name: "A").last?.sections.count)
    }

    func testAuthorshipStays() {
        let swiftNetrek = CreditsText.section("swift-netrek")?.body ?? ""
        XCTAssertTrue(swiftNetrek.contains("Darrell Root"))
        XCTAssertTrue((CreditsText.section("graphics")?.body ?? "").contains("Silent Spice"))
        XCTAssertTrue((CreditsText.section("graphics")?.body ?? "").contains("Pascal Gagnon"))
    }

    func testAProviderWithNoDescription_HasNone() {
        XCTAssertNil(NoSinglePlayerProvider().appAbout)
    }

    /// A provider with only a description.
    @MainActor
    private final class AboutProvider: SinglePlayerProvider {
        let about: AppAbout
        init(about: AppAbout) { self.about = about }
        var missions: [ClientMission] { [] }
        var offersSkirmish: Bool { false }
        var appAbout: AppAbout? { about }
        func skirmishMission(_ config: SkirmishConfig) -> ClientMission? { nil }
        func startGame(_ request: GameRequest, connection: any NetworkDelegateExtended, events: MissionEvents) -> (any LocalGameSession)? { nil }
    }
}

/// Domain-shaped words in a text (SSS-401): name.tld, with any subdomains, in a link, an address or alone.
/// github.com is left out: the open words may point at the open-source code there.
enum CreditsHostScan {
    static let allowed: Set<String> = ["github.com"]

    static func domains(in text: String) -> [String] {
        let pattern = #"(?<![\w.-])(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}(?![\w-])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]).lowercased() }
        }.filter { !allowed.contains($0) && !$0.hasSuffix(".swift") }
    }
}

final class CreditsHostScanTests: XCTestCase {
    func testDomainShapedWordsAreFound_WhateverTheirEnding() {
        XCTAssertEqual(CreditsHostScan.domains(in: "Write to help@studio.example.org or see studio.example.net/app."),
                       ["studio.example.org", "studio.example.net"])
        XCTAssertEqual(CreditsHostScan.domains(in: "[the site](https://app.example.io/)"), ["app.example.io"])
    }

    func testPlainWordsAndTheOpenCodesHostAreNot() {
        XCTAssertEqual(CreditsHostScan.domains(in: "A Netrek client. Version 1.0 (22). See github.com/x/y."), [])
    }
}

