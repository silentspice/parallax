//
//  PlayMenuView.swift
//  Parallax
//
//  The entry screen. It leads with single-player play (Tutorial, Missions,
//  Skirmish) and puts the public servers behind Play online. Shown whenever
//  gameScreen is .noServerSelected, so every way out of a game returns here.
//

import SwiftUI
import NetrekProtocol
import SinglePlayerAPI

enum PlayMenuItem: CaseIterable {
    case tutorial
    case missions
    case skirmish
    case playOnline

    var title: String {
        switch self {
        case .tutorial: return "Tutorial"
        case .missions: return "Missions"
        case .skirmish: return "Skirmish"
        case .playOnline: return "Play Online"
        }
    }

    /// The line under the title. The count is the provider's ladder's, so the open build never claims fifteen
    /// missions, and how each line ends is the provider's own phrase, as written (`appAbout`, SSS-401): the
    /// open build names no mission and changes no title.
    func subtitle(in ladder: [ClientMission], about: AppAbout?) -> String {
        switch self {
        case .tutorial:
            let lead = "The controls for what you are holding"
            return about?.tutorialGoal.map { lead + ", then \($0)." } ?? lead + "."
        case .missions:
            let noun = ladder.count == 1 ? "mission" : "missions"
            let count = "\(Self.countWord(ladder.count)) \(noun)"
            return about?.missionsSpan.map { count + ", \($0)." } ?? count + "."
        case .skirmish: return "A battle against robots that lasts as long as you like."
        case .playOnline: return "Live games against people on the public servers."
        }
    }

    /// "Fifteen" for 15: the count as a capitalised word.
    static func countWord(_ count: Int) -> String {
        let word = spellOut.string(from: NSNumber(value: count)) ?? String(count)
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    private static let spellOut: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    /// The row's cyan icon, echoing the badges (SSS-250).
    var icon: CockpitIcon.Kind {
        switch self {
        case .tutorial: return .chevron
        case .missions: return .radar
        case .skirmish: return .brackets
        case .playOnline: return .planet
        }
    }

    /// Every item is built; kept for items that arrive disabled.
    var isAvailable: Bool {
        true
    }

    /// The single-player rows the provider can fill, in menu order; none in
    /// the open build (SSS-334).
    static func singlePlayerItems(in availability: SinglePlayerAvailability) -> [PlayMenuItem] {
        [PlayMenuItem.tutorial, .missions, .skirmish].filter { item in
            switch item {
            case .tutorial: return availability.showsTutorial
            case .missions: return availability.showsMissions
            case .skirmish: return availability.showsSkirmish
            case .playOnline: return false
            }
        }
    }

    /// From the Controls screen: open the first tutorial mission's briefing.
    @MainActor
    static func startFirstTutorialMission(gameStateManager: GameStateManager, catalog: MissionCatalog) {
        catalog.loadMissions()
        guard let first = catalog.tutorialMissions.first else { return }
        catalog.startMission(first)
        gameStateManager.gameScreen = .missionBriefing
    }

    @MainActor
    func choose(gameStateManager: GameStateManager, catalog: MissionCatalog) {
        switch self {
        case .tutorial:
            gameStateManager.gameScreen = .controls
        case .missions:
            gameStateManager.gameScreen = .missionSelect
        case .skirmish:
            gameStateManager.gameScreen = .skirmishSetup
        case .playOnline:
            gameStateManager.gameScreen = .playOnline
        }
    }
}

/// Apple TV focus order on the Play menu, top to bottom: the single-player
/// rows shown, Play Online, then the four buttons along the bottom. The
/// starfield nudge (SSS-249) spreads over `count`.
struct PlayMenuFocus: Equatable {
    let singlePlayerCount: Int
    var playOnline: Int { singlePlayerCount }
    var bottomRow: [Int] { Array(singlePlayerCount + 1 ... singlePlayerCount + 4) }
    var count: Int { singlePlayerCount + 5 }
}

struct PlayMenuView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    private var hasRoomToPlay: Bool { hSizeClass != .compact }
    #else
    private let hasRoomToPlay = true
    #endif
    /// The focused row, top to bottom. On Apple TV focus moves nudge the
    /// starfield (SSS-249); elsewhere it stays unset.
    @FocusState private var focusedRow: Int?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            AppTitle()
                .padding(.top)

            #if os(tvOS)
            ControllerNeededNote()
            #endif

            if !hasRoomToPlay {
                Label(RoomToPlay.needMoreRoom, systemImage: "rectangle.landscape.rotate")
                    .font(.headline)
                    .foregroundColor(.yellow)
                    .frame(maxWidth: Self.cardWidth)
            }

            VStack(spacing: 16) {
                let singlePlayer = PlayMenuItem.singlePlayerItems(in: catalog.availability)
                ForEach(Array(singlePlayer.enumerated()), id: \.element) { index, item in
                    row(item)
                        .tvFocusRow($focusedRow, index)
                }
                if !singlePlayer.isEmpty {
                    Divider()
                        .overlay(BrandColors.cyan.opacity(0.3))
                        .padding(.vertical, 4)
                }
                row(.playOnline)
                    .tvFocusRow($focusedRow, focus.playOnline)
                if let notice = catalog.availability.notice {
                    Text(notice)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: Self.cardWidth)

            Spacer()

            #if os(iOS)
            HStack {
                Button("How To Play") { gameStateManager.gameScreen = .howToPlay }
                Spacer()
                Button("Settings") { gameStateManager.gameScreen = .preferences }
                Spacer()
                Button("Credits") { gameStateManager.gameScreen = .credits }
            }
            .font(.headline)
            .tint(BrandColors.cyan)
            .frame(maxWidth: 640)
            #endif
            #if os(tvOS)
            // Ships keeps its own row beside How To Play, which also opens it (SSS-271).
            HStack(spacing: 40) {
                Button("How To Play") { gameStateManager.gameScreen = .howToPlay }
                    .focused($focusedRow, equals: focus.bottomRow[0])
                Button("Ships") { gameStateManager.gameScreen = .ships }
                    .focused($focusedRow, equals: focus.bottomRow[1])
                Button("Settings") { gameStateManager.gameScreen = .preferences }
                    .focused($focusedRow, equals: focus.bottomRow[2])
                Button("Credits") { gameStateManager.gameScreen = .credits }
                    .focused($focusedRow, equals: focus.bottomRow[3])
            }
            #elseif os(macOS)
            // Settings live in the app menu; Credits carry the licence notices.
            // How To Play is also in the Help menu. Ships keeps its row (SSS-271).
            HStack(spacing: 24) {
                Button("How To Play") { gameStateManager.gameScreen = .howToPlay }
                Button("Ships") { gameStateManager.gameScreen = .ships }
                Button("Credits") { gameStateManager.gameScreen = .credits }
            }
            .buttonStyle(.link)
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        #if os(tvOS)
        .onChange(of: focusedRow) { _, row in
            guard let row else { return }
            StarfieldNudge.shared.move(to: Starfield.nudgeTarget(focusedIndex: row, count: focus.count))
        }
        .onDisappear { StarfieldNudge.shared.move(to: .zero) }
        #endif
        .onAppear {
            catalog.loadMissions()
            #if DEBUG
            // Play-testing: launch with -launchMission <id> to go straight
            // into a mission, once per run.
            let arguments = ProcessInfo.processInfo.arguments
            if !Self.launchedFromArguments, let flag = arguments.firstIndex(of: "-launchMission"),
               arguments.indices.contains(flag + 1),
               let mission = catalog.missions.first(where: { $0.id == arguments[flag + 1] }) {
                Self.launchedFromArguments = true
                catalog.launchMission(mission)
            }
            // Screenshots: -openScreen missions|skirmish|settings|ships|credits|
            // howtoplay|briefing|newship opens that menu screen, once per run;
            // skirmishgame starts a Skirmish.
            // briefing is the last tutorial mission's with its Destroyer already met, so
            // it shows About this ship; newship first forgets every class met,
            // so it shows the New ship card. teamselect is the online team
            // screen with three made-up players and a few chat lines.
            if !Self.launchedFromArguments, let flag = arguments.firstIndex(of: "-openScreen"),
               arguments.indices.contains(flag + 1) {
                Self.launchedFromArguments = true
                switch arguments[flag + 1] {
                case "missions": gameStateManager.gameScreen = .missionSelect
                case "skirmish": gameStateManager.gameScreen = .skirmishSetup
                // Straight into a Skirmish with the setup's defaults, for
                // screenshots of the game screen (SSS-325, SSS-268).
                // A moment after launch, so the iPad's window is up and turns
                // to landscape as a game starts.
                case "skirmishgame":
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2))
                        catalog.launchSkirmish(SkirmishConfig())
                    }
                case "settings": gameStateManager.gameScreen = .preferences
                case "ships": gameStateManager.gameScreen = .ships
                case "credits": gameStateManager.gameScreen = .credits
                case "howtoplay": gameStateManager.gameScreen = .howToPlay
                case "briefing", "newship":
                    if arguments[flag + 1] == "newship" {
                        ShipIntroductions().reset()
                    } else {
                        ShipIntroductions().markIntroduced(.destroyer)
                    }
                    if let mission = PlayMenuDebug.briefingMission(in: catalog.missions) {
                        catalog.startMission(mission)
                        gameStateManager.gameScreen = .missionBriefing
                    }
                // The unlock screens (SSS-329): the list with the offer up, a
                // locked mission's read-only briefing, and the results after
                // the last Intermediate mission.
                case "offer", "offerbuy":
                    UnlockDebugLaunch.opensOfferOnList = true
                    UnlockDebugLaunch.pressesBuy = arguments[flag + 1] == "offerbuy"
                    gameStateManager.gameScreen = .missionSelect
                case "lockedlist":
                    UnlockDebugLaunch.focusesListHeader = true
                    UnlockDebugLaunch.listStartsAtEnd = true
                    gameStateManager.gameScreen = .missionSelect
                case "lockedbriefing":
                    if let mission = catalog.firstPaidMission {
                        catalog.openBriefing(mission)
                        gameStateManager.gameScreen = .missionBriefing
                    }
                case "unlockresults":
                    catalog.activeMission = PlayMenuDebug.unlockResultsMission(in: catalog.missions)
                    catalog.lastMissionCompleted = true
                    catalog.lastCompletionTime = 171
                    catalog.lastDeathCount = 1
                    catalog.lastEarnedBadges = []
                    gameStateManager.gameScreen = .missionResults
                case "teamselect":
                    Self.seedTeamSelect()
                    gameStateManager.gameScreen = .loginAccepted
                case "results":
                    // A made-up finished run that earned two badges.
                    catalog.loadMissions()
                    catalog.activeMission = catalog.missions.first
                    catalog.lastMissionCompleted = true
                    catalog.lastCompletionTime = 48
                    catalog.lastDeathCount = 0
                    catalog.lastEarnedBadges = [.firstFlight, .speedDemon, .perfectionist]
                    gameStateManager.gameScreen = .missionResults
                default: break
                }
            }
            #endif
        }
    }

    /// The card's widest size. Apple TV text is large, so its card is wider
    /// and the subtitles fit on one line (SSS-243).
    #if os(tvOS)
    private static let cardWidth: CGFloat = 1100
    #else
    private static let cardWidth: CGFloat = 640
    #endif

    #if DEBUG
    private static var launchedFromArguments = false

    /// Made-up players and chat for -openScreen teamselect.
    private static func seedTeamSelect() {
        let universe = Universe.universe
        let people: [(slot: Int, team: Int, name: String, login: String)] = [
            (0, 1, "Me", "me"), (1, 1, "Ripley", "ellen"), (2, 2, "Guest", "guest"),
            (3, 4, "Mira", "mira"),
        ]
        for person in people {
            let player = universe.players[person.slot]
            player.update(team: person.team)
            player.update(rank: 0, name: person.name, login: person.login, monitor: "example.org")
            player.update(sp_pstatus: 1)
        }
        universe.gotMessage("F1->ALL Anyone want to play a round?")
        universe.gotMessage("R2->ALL hi")
        universe.gotMessage("K3->ALL Fed is full, join us")
    }
    #endif

    /// The focus order for the rows this build shows.
    private var focus: PlayMenuFocus {
        PlayMenuFocus(singlePlayerCount: PlayMenuItem.singlePlayerItems(in: catalog.availability).count)
    }

    private func row(_ item: PlayMenuItem) -> some View {
        Button {
            item.choose(gameStateManager: gameStateManager, catalog: catalog)
        } label: {
            HStack(spacing: 16) {
                CockpitIcon(kind: item.icon)
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.title2)
                        .fontWeight(.semibold)
                    Text(item.subtitle(in: catalog.ladder, about: catalog.provider.appAbout))
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
        }
        .buttonStyle(.cockpitCard)
        .disabled(!item.isAvailable(hasRoomToPlay: hasRoomToPlay))
    }
}

private extension View {
    /// Tracks a Play menu row's focus on Apple TV; nothing elsewhere.
    @ViewBuilder
    func tvFocusRow(_ binding: FocusState<Int?>.Binding, _ index: Int) -> some View {
        #if os(tvOS)
        focused(binding, equals: index)
        #else
        self
        #endif
    }
}

#if os(tvOS)
/// On Apple TV the Siri Remote works the menus but can't fly the ship, so
/// say so before a mission starts. Hidden once a game controller connects.
struct ControllerNeededNote: View {
    @ObservedObject private var controllers = GameControllerManager.shared

    var body: some View {
        if !controllers.isControllerConnected {
            Label {
                Text("To fly, connect a game controller: Xbox, PlayStation or MFi. The Siri Remote works in the menus only.")
            } icon: {
                Image(systemName: "gamecontroller")
            }
            .font(.headline)
            .foregroundColor(.yellow)
            .frame(maxWidth: 1100)
        }
    }
}
#endif

#if DEBUG
/// Screenshots: `-openScreen offer` asks the mission list to open the
/// unlock offer once; `-openScreen offerbuy` also presses Buy once.
@MainActor
enum UnlockDebugLaunch {
    static var opensOfferOnList = false
    static var pressesBuy = false
    static var focusesListHeader = false
    static var listStartsAtEnd = false
}
#endif

/// Which missions the screenshot flags open, found from the content rather than named by id (SSS-401).
enum PlayMenuDebug {
    /// `-openScreen briefing`: the last tutorial mission.
    static func briefingMission(in missions: [ClientMission]) -> ClientMission? {
        missions.last(where: \.isTutorial)
    }

    /// `-openScreen unlockresults`: the last Intermediate mission, after which the unlock is offered.
    static func unlockResultsMission(in missions: [ClientMission]) -> ClientMission? {
        missions.last { $0.difficulty == .intermediate }
    }
}
