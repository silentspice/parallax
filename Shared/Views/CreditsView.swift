//
//  CreditsView.swift
//  Parallax
//
//  Created by Darrell Root on 6/12/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//
//  Shared by iPad, Mac and Apple TV, because the licence notices at the end
//  have to ship in every copy of the app (OpenSourceNotices.swift,
//  ArtLicenceNotices.swift).
//
//  Laid out for browsing, not as one wall of text: a card with the app's
//  links, a bar that jumps to each group, and sections that open and close.
//  Section bodies are Markdown. Links go out to the web, or, with the
//  parallax-credits scheme, open and scroll to another section here. Apple TV
//  can't open web pages, so there the links read as plain text with their
//  address after them. The header, chips, rows and prose are shared with
//  How To Play (GuideScreen.swift).
//

import SwiftUI
import SinglePlayerAPI

struct CreditsSection: Hashable, Identifiable {
    let id: String
    let title: String
    /// One line, shown while the section is closed.
    let summary: String
    /// Markdown, for the prose sections. Licence text is shown as written.
    let body: String
    var isLicence = false
    /// Where a licensed work can be had, shown above its licence.
    var url: String?
}

struct CreditsGroup: Identifiable {
    let id: String
    var title: String
    var sections: [CreditsSection]
    /// The jump bar's label, where the title is too long for a chip.
    var shortTitle: String?
}

enum CreditsLinks {
    /// The studio's own links, from its build config; nil (and no button) in an open-source build.
    static var website: URL? { StudioConfig.current.websiteURL }
    static var support: URL? { StudioConfig.current.supportURL }
    static var privacy: URL? { StudioConfig.current.privacyURL }
    static let source = URL(string: "https://github.com/silentspice/NetrekProtocol")!

    /// Links to another section on this screen: parallax-credits://<section id>
    static let scheme = "parallax-credits"
}

// The credits are prose, kept as whole paragraphs.
// swiftlint:disable line_length
enum CreditsText {
    /// The first section. `about` is what the studio's build says the app is (the provider's
    /// `appAbout`); with none it is the open build's neutral one. `name` is the app's display name.
    static func parallaxSection(about: AppAbout?, name: String) -> CreditsSection {
        CreditsSection(
            id: "parallax",
            title: name,
            summary: about?.summary ?? "A build of the open-source Netrek client.",
            body: about?.body ?? """
This is a build of the open-source Netrek client first developed by Lismond Bernard at Silent Spice. It isn't the Parallax app from the App Store, and Silent Spice doesn't support it.

The client's code is released under the MIT License (see [its licence](parallax-credits://licence-parallax)). Its ship outlines are under Creative Commons Attribution 4.0, and the Classic ship art and the sounds have their own terms, listed below.
"""
        )
    }

    /// The line under the app's name in the About card: the studio's from its `appAbout`, else the
    /// open client's (SSS-401).
    static func tagline(about: AppAbout?) -> String {
        about?.tagline ?? openTagline
    }

    static let openTagline = "An open-source Netrek client first developed by Lismond Bernard at Silent Spice, built on "
        + "Darrell Root's Swift Netrek, and on more than thirty years of other people's Netrek."

    /// The groups for a build: the fixed ones, built once, with only the first section made
    /// from the build's description and name.
    /// `packages` are the licence notices of packages the studio's build adds (the provider's
    /// `packageNotices`, SSS-402); the open build has none.
    static func groups(about: AppAbout?, name: String, packages: [PackageNotice] = []) -> [CreditsGroup] {
        var all = fixedGroups
        all[0].title = name
        all[0].sections[0] = parallaxSection(about: about, name: name)
        guard !packages.isEmpty else { return all }
        guard let placed = addingPackages(packages, to: all) else {
            // A studio package's licence must never be dropped: the groups lost their licences group.
            preconditionFailure("Credits have no licences group for the studio's package notices")
        }
        return placed
    }

    /// `groups` with the licences group (found by id, wherever it is) rebuilt to hold `packages`;
    /// nil when there is no licences group.
    static func addingPackages(_ packages: [PackageNotice], to groups: [CreditsGroup]) -> [CreditsGroup]? {
        guard let index = groups.firstIndex(where: { $0.id == "licences" }) else { return nil }
        var placed = groups
        placed[index].sections = licenseSections(adding: packages)
        return placed
    }

    /// This build's own groups (no studio description unless one is passed in).
    static var groups: [CreditsGroup] { groups(about: nil, name: StudioConfig.current.displayName) }

    private static let fixedGroups: [CreditsGroup] = [
        CreditsGroup(id: "parallax", title: "Parallax", sections: [
            parallaxSection(about: nil, name: "Parallax"),
            CreditsSection(
                id: "swift-netrek",
                title: "Based on Swift Netrek",
                summary: "Parallax grew out of Darrell Root's open-source Swift Netrek client.",
                body: """
Parallax grew out of the open-source [Swift Netrek](https://github.com/darrellroot/Netrek-SwiftUI) client (2019-2022), written by Darrell Root and released under the MIT License (see [its licence](parallax-credits://licence-swift-netrek)). Silent Spice builds Parallax on his work. Netrek has passed through many hands in its long history, and this app owes a debt to every one of them. The original client's credits are preserved below, lightly edited where they described that app rather than this one.
"""
            ),
            CreditsSection(
                id: "original-programmer",
                title: "Original Programmer",
                summary: "Darrell Root wrote the client and server Parallax grew from.",
                body: """
The Swift Netrek client that Parallax is built on was written by Darrell Root. The game server built into Parallax for the training missions and Skirmish grew from his [Swift Netrek server](https://github.com/darrellroot/netrek-server-swift), also released under the MIT License (see [its licence](parallax-credits://licence-swift-netrek-server)).
"""
            ),
        ]),
        CreditsGroup(id: "history", title: "Netrek History", sections: [
            CreditsSection(
                id: "xtrek",
                title: "XTrek",
                summary: "1986: Chris Guthrie's game for Unix workstations.",
                body: """
XTrek was developed for Unix Workstations running the X Window system in 1986 by Chris Guthrie (only 3 years after IP version 4 was deployed on January 1st 1983, and long before the invention of the "graphical web browser"). XTrek ran on one large server with multiple players "remote displayed" on Unix Workstations over a LAN. WAN play was not practical because the entire graphical display was transmitted over the network. XTrek had one ship type and up to 3 torpedoes per ship.
"""
            ),
            CreditsSection(
                id: "netrek",
                title: "Netrek",
                summary: "1989: Kevin P Smith and Scott Silvey's client-server game.",
                body: """
Netrek was originally implemented in C for Unix Workstations in 1989 by Kevin P Smith and Scott Silvey. Netrek used a client-server model with a "Netrek Server" running on one workstation and multiple clients connecting to the server. Netrek very efficiently minimized the amount of data to be transmitted over the network, allowing International network play over the Internet, despite the relatively small bandwidth WAN links of the time.

Both XTrek and Netrek had very lenient public domain copyright notices. Over the years, Netrek was gradually improved (short and generic packets optimizations) and modified (Paradise and Sturgeon variants). Netrek clients were implemented for different platforms (Microsoft Windows, Mac) and in different languages (Python, HTML5, and now Swift). Many programmers learned network and game programming on Netrek and went on to program for some of the largest corporations on the planet.

While this client does not use source code from any prior client (wrong language) it uses the API's from the original Netrek. Swift Netrek acknowledged its debt to this open source software by being free to play and open source; Parallax carries those credits forward here. More at [netrek.org](https://www.netrek.org/).
"""
            ),
            CreditsSection(
                id: "servers",
                title: "Netrek Servers",
                summary: "The public servers that keep the game running.",
                body: """
This client is only part of Netrek. Playing the game would not be possible without the Netrek servers which are still running on the Internet. As of April 2019, this includes pickled.netrek.org, continuum.us.netrek.org, and netrek.beesenterprises.com.
"""
            ),
        ]),
        CreditsGroup(id: "art", title: "Art and Sound", sections: [
            CreditsSection(
                id: "graphics",
                title: "Graphics",
                summary: "Ships by Silent Spice; Classic art by Judith Lukassen and Pascal Gagnon.",
                body: """
The planet icons were made by Darrell Root based on screenshots of the original COW Netrek Client from the 1990's.

The ship silhouettes were drawn for Parallax by Silent Spice, in the style of the app icon.

The optional Classic ship art, chosen with the Ship art setting, uses the ship icons of two earlier clients.

The Federation, Roman and Independent ship icons came from the MacTrek 1.5 client by Chris and Judith Lukassen, distributed under the Artistic License (see [the licence](parallax-credits://licence-mactrek)). Judith did the artwork.

The Kazari and Orion ship icons are by the artist Pascal Gagnon ("defcom"), from the Gytha Netrek client by James Cameron. Pascal Gagnon made them available in 2006 under the Creative Commons Attribution licence (CC BY 2.0 France, [https://creativecommons.org/licenses/by/2.0/fr/](https://creativecommons.org/licenses/by/2.0/fr/)), which allows anyone to copy, share, modify and use them, commercially too, provided he is credited and these terms are passed on.
"""
            ),
            CreditsSection(
                id: "sounds",
                title: "Sounds",
                summary: "Weapon and explosion sounds from freesound.org.",
                body: """
Most of the game sounds are from the "Dartoxian Space Weapons" set by [jonccox](https://freesound.org/people/jonccox/) on freesound.org, used under the Creative Commons Attribution 3.0 licence (CC BY 3.0, [https://creativecommons.org/licenses/by/3.0/](https://creativecommons.org/licenses/by/3.0/)):

- [Gun cannon](https://freesound.org/s/175262/) `175262__jonccox__gun-cannon.wav`, used when a plasma torpedo explodes
- [Gun thumper](https://freesound.org/s/175265/) `175265__jonccox__gun-thumper.wav`, used for the laser
- [Gun spark](https://freesound.org/s/175266/) `175266__jonccox__gun-spark.wav`, used when a torpedo explodes
- [Gun plasma](https://freesound.org/s/175267/) `175267__jonccox__gun-plasma.wav`, used for firing a plasma torpedo
- [Gun zap 2](https://freesound.org/s/175269/) `175269__jonccox__gun-zap2.wav`, used for firing torpedoes
- [Gun zap](https://freesound.org/s/175270/) `175270__jonccox__gun-zap.wav`, used for detonating torpedoes

One more sound comes from freesound.org:

- [Explosion](https://freesound.org/s/399303/) `399303__deleted-user-5405837__explosion-012.mp3`, used when a ship explodes, by "Teenke" (a freesound member whose account has since been deleted), also under the Creative Commons Attribution 3.0 licence (CC BY 3.0)

The red alert, message, new ship, self destruct and shield sounds (`parallax-shield.wav`, used for shields and the cloak) are our own, made for Parallax. They are under the Creative Commons Attribution 4.0 licence (CC BY 4.0, [https://creativecommons.org/licenses/by/4.0/](https://creativecommons.org/licenses/by/4.0/)), like the ship outlines.
"""
            ),
        ]),
        CreditsGroup(id: "thanks", title: "With Thanks", sections: [
            CreditsSection(
                id: "mactrek",
                title: "Prior Netrek Client: MacTrek",
                summary: "Chris and Judith Lukassen, Objective-C, around 2006.",
                body: """
Chris and Judith Lukassen wrote [Mac Trek](https://sourceforge.net/projects/mactrek/) in Objective C around 2006. While this client does not use any of their source code, Darrell learned much about both Netrek and programming from their code.
"""
            ),
            CreditsSection(
                id: "gytha",
                title: "Prior Netrek Client: Gytha",
                summary: "James Cameron (Quozl), Python, 2012.",
                body: """
James Cameron (aka Quozl) wrote the [Gytha](https://github.com/quozl/gytha) netrek client in 2012. Implemented in Python, we used the code as a resource during our development. James Cameron helpfully answered several questions during our development.
"""
            ),
            CreditsSection(
                id: "brmh",
                title: "Prior Netrek Client: BRMH",
                summary: "A C client from the 1990s, by many hands.",
                body: """
Developed in C in the 1990's, we also used this client as a resource during development. There are too many developers of BRMH to list here, so we refer you to [the BRMH page on netrek.org](https://www.netrek.org/files/archive/BRMH/BRMH.html) for more information.
"""
            ),
            CreditsSection(
                id: "vanilla",
                title: "Netrek Vanilla Server",
                summary: "The reference server, maintained by James Cameron.",
                body: """
We used the Netrek Vanilla Server (written in C, maintained by James Cameron) as a reference during development. See [github.com/quozl/netrek-server](https://github.com/quozl/netrek-server) for more information.
"""
            ),
            CreditsSection(
                id: "hints",
                title: "Netrek Hints",
                summary: "Advanced hints from Bill Balcerski's Windows client.",
                body: """
Many of the advanced hints on the tactical screen came from the Windows netrek client courtesy of Bill Balcerski.
"""
            ),
            CreditsSection(
                id: "swift",
                title: "Programming Language and Environment",
                summary: "Written in Swift, with Apple's Network framework.",
                body: """
This client is written in……Swift! Chris Lattner was the originator and leader of the Swift project. Thank you Chris! We love this language.

Netrek uses the new "Network" framework from Apple. This is a new API for handling TCP and UDP sockets. It is noticeably easier to use than the old BSD socket API.

Swift Netrek version 1 used SpriteKit for displaying graphics, and version 2.0 used SwiftUI for the tactical map.
"""
            ),
        ]),
        CreditsGroup(id: "licences", title: "Open-Source Licences", sections: licenseSections, shortTitle: "Licences"),
    ]

    // swiftlint:enable line_length

    /// The prose sections, every group but the licences.
    static var sections: [CreditsSection] {
        groups.filter { $0.id != "licences" }.flatMap(\.sections)
    }

    /// The open build's licence sections.
    static var licenseSections: [CreditsSection] { licenseSections(adding: []) }

    /// One section per open-source package, with the studio build's own packages after the two
    /// Swift Netrek ones, then MacTrek's licence for the Classic ship art, then the Apache License once.
    static func licenseSections(adding packages: [PackageNotice]) -> [CreditsSection] {
        let added = packages.map { OpenSourceNotice(name: $0.name, url: $0.url, license: $0.license, text: $0.text) }
        var open = OpenSourceNotices.all
        let afterSwiftNetrek = (open.lastIndex { $0.name.hasPrefix("Swift Netrek") } ?? -1) + 1
        open.insert(contentsOf: added, at: afterSwiftNetrek)
        let notices = (open + [ArtLicenceNotices.macTrek]).map {
            CreditsSection(
                id: licenceID($0.name),
                title: "\($0.name) (\($0.license))",
                summary: $0.url.replacingOccurrences(of: "https://", with: ""),
                body: $0.text,
                isLicence: true,
                url: $0.url
            )
        }
        let apacheNames = open.filter { $0.license == "Apache License 2.0" }.map(\.name)
        let apache = CreditsSection(
            id: "licence-apache",
            title: "Apache License 2.0",
            summary: "The full licence, for \(namesList(apacheNames)).",
            body: OpenSourceNotices.apacheLicense,
            isLicence: true
        )
        return notices + [apache]
    }

    /// "A", "A and B", "A, B and C".
    static func namesList(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }

    static func licenceID(_ name: String) -> String {
        "licence-" + name.lowercased().split(separator: " ").joined(separator: "-")
    }

    /// A section of `groups` (by default the open build's own) by id.
    static func section(_ id: String, in groups: [CreditsGroup] = groups) -> CreditsSection? {
        groups.flatMap(\.sections).first { $0.id == id }
    }

    /// The group a section sits in, to open it when a link points there.
    static func group(of sectionID: String, in groups: [CreditsGroup] = groups) -> CreditsGroup? {
        groups.first { $0.sections.contains { $0.id == sectionID } }
    }

    /// Every section's id: what "Expand all" opens.
    static func allSectionIDs(in groups: [CreditsGroup]) -> Set<String> {
        Set(groups.flatMap(\.sections).map(\.id))
    }

    /// The internal link a parallax-credits URL points at, if it is one.
    static func sectionID(for url: URL) -> String? {
        GuideText.sectionID(for: url, scheme: CreditsLinks.scheme)
    }
}

struct CreditsView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog
    @State private var expanded: Set<String> = ["parallax"]

    /// This build's groups: the studio's description if its package has one, else the open words.
    private var groups: [CreditsGroup] {
        CreditsText.groups(about: catalog.provider.appAbout, name: StudioConfig.current.displayName,
                           packages: catalog.provider.packageNotices)
    }

    var body: some View {
        VStack(spacing: 16) {
            GuideHeader(title: "Credits") { gameStateManager.gameScreen = .noServerSelected }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        about
                            .id("top")
                        #if !os(tvOS)
                        jumpBar(proxy)
                        #endif
                        ForEach(groups) { group in
                            groupView(group)
                                .id(group.id)
                        }
                    }
                    .frame(maxWidth: Self.readingWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(Self.focusInset)
                }
                .environment(\.openURL, OpenURLAction { url in
                    guard let id = CreditsText.sectionID(for: url) else { return .systemAction }
                    open(id, proxy: proxy)
                    return .handled
                })
                .scrollsToTopOnAppear(proxy, id: "top")
            }
        }
        .padding()
        #if os(tvOS)
        .onExitCommand { gameStateManager.gameScreen = .noServerSelected }
        #endif
    }

    #if os(tvOS)
    private static let readingWidth: CGFloat = 1300
    private static let focusInset: CGFloat = 24   // room for the focus glow
    #else
    private static let readingWidth: CGFloat = 760
    private static let focusInset: CGFloat = 0
    #endif

    // MARK: - About card

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(short) (\(build))"
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(StudioConfig.current.displayName)
                    .font(.title)
                    .fontWeight(.bold)
                    .foregroundStyle(BrandColors.cyan)
                Spacer()
                Text(version)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(CreditsText.tagline(about: catalog.provider.appAbout))
                .fixedSize(horizontal: false, vertical: true)
            #if os(tvOS)
            if let footer = StudioConfig.current.contactFooter {
                Text(footer)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            #else
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { aboutLinks }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) { aboutLinks.firstHalf }
                    HStack(spacing: 10) { aboutLinks.secondHalf }
                }
            }
            #endif
        }
        .cockpitCard()
        #if os(tvOS)
        .focusable()
        #endif
    }

    #if !os(tvOS)
    private var aboutLinks: AboutLinks { AboutLinks() }
    #endif

    // MARK: - Jump bar

    #if !os(tvOS)
    private func jumpBar(_ proxy: ScrollViewProxy) -> some View {
        // This build's groups, with the studio's packages, so Expand all opens their sections too.
        let groups = self.groups
        let all = CreditsText.allSectionIDs(in: groups)
        let allOpen = expanded == all
        return GuideJumpBar(
            chips: groups.map { (id: $0.id, title: $0.shortTitle ?? $0.title) },
            allOpen: allOpen,
            jump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } },
            toggleAll: { withAnimation { expanded = allOpen ? [] : all } }
        )
    }
    #endif

    // MARK: - Groups and sections

    private func groupView(_ group: CreditsGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            GuideGroupTitle(title: group.title)
            ForEach(group.sections) { section in
                sectionView(section)
                    .id(section.id)
            }
        }
    }

    private func sectionView(_ section: CreditsSection) -> some View {
        let isOpen = expanded.contains(section.id)
        return VStack(alignment: .leading, spacing: 12) {
            GuideSectionRow(title: section.title, summary: section.summary, isOpen: isOpen) { toggle(section.id) }
            if isOpen {
                sectionBody(section)
                    .padding(.horizontal, 20)
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func sectionBody(_ section: CreditsSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if section.isLicence {
                if let url = section.url {
                    #if os(tvOS)
                    Text(url).font(.callout).foregroundStyle(.secondary)
                    #else
                    if let destination = URL(string: url) {
                        Link(url, destination: destination).font(.callout)
                    }
                    #endif
                }
                ForEach(Array(GuideText.paragraphs(section.body).enumerated()), id: \.offset) { _, paragraph in
                    Text(verbatim: paragraph)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .modifier(ReadableParagraph())
                }
            } else {
                ForEach(Array(GuideText.paragraphs(section.body).enumerated()), id: \.offset) { _, paragraph in
                    GuideProse(markdown: paragraph)
                }
            }
        }
    }

    private func toggle(_ id: String) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    /// An in-screen link: open the section and bring it into view.
    private func open(_ id: String, proxy: ScrollViewProxy) {
        guard CreditsText.section(id, in: groups) != nil else { return }
        withAnimation { _ = expanded.insert(id) }
        DispatchQueue.main.async {
            withAnimation { proxy.scrollTo(id, anchor: .top) }
        }
    }
}

#if !os(tvOS)
/// The about card's buttons: website, support, privacy and source code.
private struct AboutLinks: View {
    /// The studio's links drop out when the build has none. Source Code is the open repo's.
    private static var all: [(String, String, URL)] {
        let links: [(String, String, URL?)] = [
            ("Website", "globe", CreditsLinks.website),
            ("Support", "envelope", CreditsLinks.support),
            ("Privacy", "hand.raised", CreditsLinks.privacy),
            ("Source Code", "chevron.left.forwardslash.chevron.right", CreditsLinks.source),
        ]
        return links.compactMap { title, icon, url in url.map { (title, icon, $0) } }
    }

    var firstHalf: some View { row(Self.all.prefix((Self.all.count + 1) / 2)) }
    var secondHalf: some View { row(Self.all.suffix(Self.all.count / 2)) }

    var body: some View { row(Self.all[...]) }

    private func row(_ links: ArraySlice<(String, String, URL)>) -> some View {
        ForEach(links, id: \.0) { title, icon, url in
            Link(destination: url) {
                Label(title, systemImage: icon)
            }
            .buttonStyle(ChipStyle())
        }
    }
}
#endif
