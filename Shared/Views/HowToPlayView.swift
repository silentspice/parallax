//
//  HowToPlayView.swift
//  Parallax
//
//  The guide to the game, on Mac, iPad and Apple TV: what the teams fight
//  for, how planets change hands, how to read the map, and what to expect
//  online. The controls are not here; they live on the Controls screen,
//  which this screen opens, so they are written in one place.
//
//  Laid out like Credits: an intro card, a jump bar, and sections that
//  open and close. Section bodies are Markdown; links go to the web, or
//  with the parallax-howtoplay scheme to another section here. Rows that
//  open another screen (Ships, Controls, Credits) sit among the sections.
//
//  Every fact comes from the game engine (NetrekServerLib), the HUD, the
//  mission briefings or the Netrek Newbie Manual at netrek.org, so the
//  text says what the game does, not what we remember of it.
//

import SwiftUI
import NetrekProtocol

/// A row of the guide: a section that opens, or a way to another screen.
enum HowToPlayRow: Identifiable {
    case section(GuideSection)
    case screen(id: String, title: String, summary: String, screen: GameScreen)

    var id: String {
        switch self {
        case .section(let section): return section.id
        case .screen(let id, _, _, _): return id
        }
    }
}

struct HowToPlayGroup: Identifiable {
    let id: String
    let title: String
    let rows: [HowToPlayRow]
}

enum HowToPlayLinks {
    static let utm = "utm_source=parallax-app&utm_medium=how-to-play"
    static let netrek = "https://www.netrek.org/?\(utm)"
    static let newbieManual = "https://www.netrek.org/beginner/newbie.php?\(utm)"

    /// Links to another section on this screen: parallax-howtoplay://<section id>
    static let scheme = "parallax-howtoplay"
}

// The guide is prose, kept as whole paragraphs.
// swiftlint:disable line_length
enum HowToPlayText {
    /// The section open when the screen appears.
    static let firstOpen = "goal"

    static let intro = "Netrek is a team game from 1989: four fleets, one galaxy, and planets that change hands. "
        + "This is the game in a few minutes. The controls have a screen of their own."

    static let groups: [HowToPlayGroup] = [
        HowToPlayGroup(id: "game", title: "The Game", rows: [
            .section(GuideSection(
                id: "goal",
                title: "The goal",
                summary: "Four teams, 40 planets. Take the enemy's planets to win.",
                body: """
The galaxy has 40 planets and four teams: the Federation (yellow), the Romans (red), the Kazari (green) and the Orions (blue). Each team starts with ten planets in its own corner of the map.

You win by taking the enemy's planets. On a public server two teams fight at a time. A team that loses its last planet is wiped out, which Netrek calls a genocide. When a team is down to its last two planets a clock starts, and it has twenty minutes to win some back or it surrenders. Ranks only count in tournament mode, or T-mode, which the server enters once each side has at least four players.

The missions and Skirmish run on Parallax's own server, against robots. A mission ends when its briefing's goal is met; a Skirmish lasts as long as you like.
"""
            )),
            .section(GuideSection(
                id: "armies",
                title: "Armies and kills",
                summary: "Kills let you carry armies. Bomb theirs down, land yours.",
                body: """
Planets are taken with armies, and a ship can only carry armies once it has kills. Each kill lets most ships carry 2 armies; an Assault ship carries 3 per kill. Every class has a limit too: a Scout holds 2, a Destroyer 5, a Battleship 6, a Cruiser 10 and an Assault 20. The army pips in the status panel show what is on board, the room your kills have earned, and what is still locked.

To load up, orbit one of your own planets that has more than 4 armies and beam them up. A planet always keeps 4. To take an enemy planet, orbit it and bomb it down to 4, then beam your armies down. Each army you land removes one of theirs; when the last one is gone the planet goes independent (gray), and one more army makes it yours. So a planet bombed down to 4 takes 5 armies, which needs 3 kills in most ships, or 2 in an Assault. An Assault ship bombs harder than the rest, too.

Bombing and taking planets earn a little toward your next kill. If you die, you lose your kills and every army on board.
"""
            )),
            .section(GuideSection(
                id: "planets",
                title: "Planets",
                summary: "Colors show the owner. Fuel, repair and agricultural planets matter most.",
                body: """
A planet is drawn in its owner's color: yellow for the Federation, red for the Romans, green for the Kazari, blue for the Orions, and gray for an independent planet that nobody holds. A planet also stays gray, with nothing known about it, until someone on your team orbits it; after that your whole team sees what is there.

Three kinds of planet are worth more than a plain rock. A fuel planet refuels your ship twice as fast while you orbit it, and a repair planet repairs it twice as fast, both only while the planet is yours. An agricultural planet grows armies faster, so hold your own and bomb the enemy's first. The home planets (Earth, Rome, Kazari and Orion) have both fuel and repair.

The picture of a planet changes with fuel, repair and whether it has more than 4 armies. An enemy planet fires at ships that come close, and the more armies it has, the harder it hits.
"""
            )),
            .section(GuideSection(
                id: "map",
                title: "Reading the map",
                summary: mapSummary,
                body: mapBody(for: .current)
            )),
            .screen(id: "ships", title: "Ships", summary: "What each of the six ship classes is good at.", screen: .ships),
        ]),
        HowToPlayGroup(id: "online", title: "Playing Online", rows: [
            .section(GuideSection(
                id: "name",
                title: "Guest or a Netrek name",
                summary: nameSummary,
                body: nameBody
            )),
            .section(GuideSection(
                id: "robots",
                title: "Robots",
                summary: "A small chip icon marks a robot in the player lists.",
                body: """
Public servers send in robots when few people are on, so there is always someone to fight, and some keep a robot starbase. In the player lists a robot has a small chip icon after its name, which VoiceOver reads as Robot, so you can tell who is a person. The missions and Skirmish are played against robots too.
"""
            )),
            .section(GuideSection(
                id: "chat",
                title: "Chat",
                summary: ChatReport.isAvailable ? "Mute a player, hide chat or report someone from the pause menu."
                    : "Mute a player or hide chat from the pause menu.",
                body: """
Chat on a public server comes from strangers. Open the pause menu and choose Players and Chat to mute a player\(chatChoices). A muted player stays muted on that server, and the same choices are in \(settingsScreen). With chat off, kills, planet news and the server's own notices still show.
"""
            )),
            .section(GuideSection(
                id: "manners",
                title: "Team manners",
                summary: "Help your team, say what you carry, and don't go it alone.",
                body: """
Netrek is won by teams, not by lone pilots. A few habits your teammates will thank you for:

Read the chat and answer a call for help. Tell the team when you pick up armies and where you are taking them, so someone can fly escort.

Don't bomb or take a planet on your own and wander off. A taken planet needs holding, and a carrier needs cover. Don't drop a few armies on an agricultural planet unless you have enough to take it.

When your ship is about to go, steer away from your carrier or starbase. Keep it friendly: jokes are fine, abuse is not.
"""
            )),
        ]),
        HowToPlayGroup(id: "more", title: "More", rows: [
            .screen(id: "controls", title: "Controls", summary: "Every control for what you are holding, in one place.", screen: .controls),
            .section(GuideSection(
                id: "learn",
                title: "Learn more",
                summary: "netrek.org has the guides, the servers and the history.",
                body: """
[netrek.org](\(HowToPlayLinks.netrek)) has the public server list, the game's history and the [Netrek Newbie Manual](\(HowToPlayLinks.newbieManual)), which this guide follows for the rules of play. The people and projects behind Parallax are in Credits.
"""
            )),
            .screen(id: "credits", title: "Credits", summary: "Who made Parallax, and the Netrek it grew from.", screen: .credits),
        ]),
    ]

    /// The rest of the chat sentence. A build with no report address has no reporting to describe.
    static var chatChoices: String {
        let address = StudioConfig.current.chatReportAddress
        return address.isEmpty ? " or turn off Show Chat from Other Players"
            : ", turn off Show Chat from Other Players, or report a message to \(address)"
    }

    #if os(macOS)
    static let settingsScreen = "Preferences"
    #else
    static let settingsScreen = "Settings"
    #endif

    #if os(macOS)
    static let mapSummary = "The galaxy window, and what bold names mean."
    #else
    static let mapSummary = "The ring of markers at the edge, and what bold means."
    #endif

    /// How the map reads on each platform. iPad and Apple TV ring the
    /// tactical map with markers for what lies beyond its edge
    /// (IosPlanetStrategicView, IosPlayerStrategicView); the Mac shows the
    /// whole galaxy in a second window (StrategicView).
    static func mapBody(for platform: ControlsPlatform) -> String {
        switch platform {
        case .mac:
            return """
The left window is the map around your ship. The right window is the whole galaxy. Each planet is a marker in its owner's color with its short name beside it; a hollow gray marker is a planet your team has not orbited yet. Each ship is a dot with its team letter and slot beside it, such as F3. Only ships in play are shown. A planet name in bold has more than 4 armies: armies to pick up if it is yours, a planet to bomb if it is not. A cloaked ship shows as ?? in gray.
"""
        case .iPad, .tv:
            return """
The map follows your ship. Whatever lies beyond its edge is shown as a marker in a ring near the edge, in the direction it lies: a planet by its short name, in its owner's color (gray until your team has orbited it), and a ship by its team letter and slot, such as F3. Markers fade as things get farther away.

A bold planet marker has more than 4 armies: armies to pick up if it is yours, a planet to bomb if it is not. A bold ship marker is a player with 2 or more kills, so a carrier to watch or a threat. A cloaked ship shows as ?? in gray.
"""
        }
    }

    static let nameSummary = "Pick a name the first time you play online, or play as guest."
    static let nameBody = """
The first time you choose a server, Parallax asks for a name other players will see, or you can play as guest; the Netrek Newbie Manual suggests guest for your first few hours. On a Netrek server your name is your character: it keeps your rank and stats there and stops anyone else playing as you. Parallax makes a password for it, so you never type one, and you can see it in \(PlayerNameText.settingsPlace) to use the name from another client. Each server keeps its own names, so a name can belong to someone else on one server; Parallax tells you and plays as guest there. Netrek sends the password the old way, unencrypted, which is why Parallax makes one you use nowhere else.
"""

    // swiftlint:enable line_length

    /// The sections, in reading order.
    static var sections: [GuideSection] {
        groups.flatMap(\.rows).compactMap {
            if case .section(let section) = $0 { return section }
            return nil
        }
    }

    static func section(_ id: String) -> GuideSection? {
        sections.first { $0.id == id }
    }

    /// A row that opens another screen.
    static func screenRow(_ id: String) -> (title: String, screen: GameScreen)? {
        for row in groups.flatMap(\.rows) {
            if case .screen(let rowID, let title, _, let screen) = row, rowID == id {
                return (title, screen)
            }
        }
        return nil
    }

    /// The internal link a parallax-howtoplay URL points at, if it is one.
    static func sectionID(for url: URL) -> String? {
        GuideText.sectionID(for: url, scheme: HowToPlayLinks.scheme)
    }
}

struct HowToPlayView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @State private var expanded: Set<String> = [HowToPlayText.firstOpen]

    #if DEBUG
    /// Screenshots: -openSections none|goal,armies,... picks the sections
    /// open at launch, with -openScreen howtoplay.
    init() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-openSections"), arguments.indices.contains(flag + 1) else { return }
        let ids = arguments[flag + 1].split(separator: ",").map(String.init).filter { $0 != "none" }
        _expanded = State(initialValue: Set(ids))
    }
    #endif

    var body: some View {
        VStack(spacing: 16) {
            GuideHeader(title: "How To Play") { gameStateManager.gameScreen = .noServerSelected }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        intro
                            .id("top")
                        #if !os(tvOS)
                        jumpBar(proxy)
                        #endif
                        ForEach(HowToPlayText.groups) { group in
                            groupView(group)
                                .id(group.id)
                        }
                    }
                    .frame(maxWidth: Self.readingWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(Self.focusInset)
                }
                .environment(\.openURL, OpenURLAction { url in
                    guard let id = HowToPlayText.sectionID(for: url) else { return .systemAction }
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

    // MARK: - Intro card

    private var intro: some View {
        HStack(alignment: .top, spacing: 16) {
            CockpitIcon(kind: .planet)
                .frame(width: 44)
            Text(HowToPlayText.intro)
                .fixedSize(horizontal: false, vertical: true)
        }
        .cockpitCard()
        #if os(tvOS)
        .focusable()
        #endif
    }

    // MARK: - Jump bar

    #if !os(tvOS)
    private func jumpBar(_ proxy: ScrollViewProxy) -> some View {
        let all = Set(HowToPlayText.sections.map(\.id))
        let allOpen = expanded == all
        return GuideJumpBar(
            chips: HowToPlayText.groups.map { (id: $0.id, title: $0.title) },
            allOpen: allOpen,
            jump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } },
            toggleAll: { withAnimation { expanded = allOpen ? [] : all } }
        )
    }
    #endif

    // MARK: - Groups and rows

    private func groupView(_ group: HowToPlayGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            GuideGroupTitle(title: group.title)
            ForEach(group.rows) { row in
                rowView(row)
                    .id(row.id)
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: HowToPlayRow) -> some View {
        switch row {
        case .section(let section):
            sectionView(section)
        case .screen(let id, let title, let summary, let screen):
            screenRow(id: id, title: title, summary: summary, screen: screen)
        }
    }

    private func sectionView(_ section: GuideSection) -> some View {
        let isOpen = expanded.contains(section.id)
        return VStack(alignment: .leading, spacing: 12) {
            GuideSectionRow(title: section.title, summary: section.summary, isOpen: isOpen) { toggle(section.id) }
            if isOpen {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(GuideText.paragraphs(section.body).enumerated()), id: \.offset) { _, paragraph in
                        GuideProse(markdown: paragraph)
                    }
                }
                .padding(.horizontal, 20)
                .transition(.opacity)
            }
        }
    }

    /// A row that leaves for another screen: Ships, Controls or Credits.
    private func screenRow(id: String, title: String, summary: String, screen: GameScreen) -> some View {
        Button {
            gameStateManager.gameScreen = screen
        } label: {
            HStack(spacing: 16) {
                screenIcon(id)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(BrandColors.cyan)
            }
        }
        .buttonStyle(.cockpitCard)
        .accessibilityHint("Opens \(title)")
    }

    @ViewBuilder
    private func screenIcon(_ id: String) -> some View {
        switch id {
        case "ships":
            GameShipPicture(ship: .cruiser, team: gameStateManager.preferredTeam)
        case "controls":
            CockpitIcon(kind: .chevron)
        default:
            CockpitIcon(kind: .radar)
        }
    }

    private func toggle(_ id: String) {
        if expanded.contains(id) { expanded.remove(id) } else { expanded.insert(id) }
    }

    /// An in-screen link: open the section and bring it into view.
    private func open(_ id: String, proxy: ScrollViewProxy) {
        guard HowToPlayText.section(id) != nil else { return }
        withAnimation { _ = expanded.insert(id) }
        DispatchQueue.main.async {
            withAnimation { proxy.scrollTo(id, anchor: .top) }
        }
    }
}
