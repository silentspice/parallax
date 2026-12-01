//
//  SkirmishSetupView.swift
//  Parallax
//
//  Skirmish setup (SSS-198): team, ship, how many enemies and how good they
//  are, then Start. Every choice is a segmented picker, which works with the
//  mouse, touch and the Siri Remote alike (tvOS has no Stepper). Each choice
//  sits on a cockpit card (SSS-250), and difficulty uses the missions' names
//  and ladder metals (SSS-245, SSS-251). The picked ship shows a compact
//  ship card under its picker (SSS-271).
//

import SwiftUI
import NetrekProtocol
import SinglePlayerAPI

struct SkirmishSetupView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    /// The header's ship icon, at the headline's size; unframed it fills the header.
    @ScaledMetric(relativeTo: .headline) private var headerShipSize: CGFloat = 28
    @EnvironmentObject var catalog: MissionCatalog
    @Environment(\.horizontalSizeClass) private var hSizeClass

    @State private var config = SkirmishConfig()

    #if os(tvOS)
    private let spacing: CGFloat = 8   // Apple TV text is large; keep every choice on screen (SSS-243)
    private let cardPadding: CGFloat = 8
    #else
    private let spacing: CGFloat = 20
    private let cardPadding: CGFloat = 14
    #endif

    var body: some View {
        VStack(spacing: spacing) {
            header

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    choice("Your team") {
                        Picker("Your team", selection: $config.team) {
                            ForEach(SkirmishConfig.teams, id: \.self) { Text($0.description).tag($0) }
                        }
                    }
                    choice("Ship (yours and theirs)") {
                        Picker("Ship", selection: $config.ship) {
                            ForEach(SkirmishConfig.ships, id: \.self) { Text(shipLabel($0)).tag($0) }
                        }
                    } detail: {
                        CompactShipClassCard(ship: config.ship, team: config.team)
                    }
                    choice("Enemies") {
                        Picker("Enemies", selection: $config.enemies) {
                            ForEach(SkirmishConfig.enemyCounts, id: \.self) { Text("\($0)").tag($0) }
                        }
                    }
                    choice("Difficulty") {
                        Picker("Difficulty", selection: $config.difficulty) {
                            ForEach(MissionDifficulty.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                    }

                    #if !os(tvOS)
                    briefing
                    #endif
                }
                .frame(maxWidth: 900, alignment: .leading)
                .padding(.horizontal)
            }

            #if os(tvOS)
            // Above the buttons and outside the scroll view, so it is never cut off (SSS-243).
            briefing
                .frame(maxWidth: 900, alignment: .leading)
                .padding(.horizontal)
            #endif

            HStack(spacing: 20) {
                Button("Back", action: back)
                #if !os(tvOS)
                .buttonStyle(.bordered)
                #endif

                Button("Start Skirmish") {
                    catalog.launchSkirmish(config)
                }
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                #endif
                .font(.headline)
                .disabled(hSizeClass == .compact)   // no room to play (SSS-219)
                #if os(tvOS)
                .needsGameController()   // the Siri Remote can't fly (SSS-239)
                #endif
            }
            #if !os(tvOS)
            // On Apple TV a tint fills the button and hides its label (SSS-365).
            .tint(BrandColors.cyan)
            #endif
            .padding(.bottom)
        }
        .padding(.top)
        .onAppear { config = catalog.skirmishConfig }
        #if os(tvOS)
        .onExitCommand(perform: back)
        #endif
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(config.difficulty.rawValue.uppercased())
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(config.difficulty.color)
                Text("Skirmish")
                    .font(.largeTitle)
                    .fontWeight(.bold)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Label {
                    Text(config.ship.name)
                } icon: {
                    // The ship class as it looks in the game, as on the briefing (SSS-253).
                    GameShipPicture(ship: config.ship, team: config.team)
                    .frame(width: headerShipSize, height: headerShipSize)
                }
                .font(.headline)
                HStack(spacing: 6) {
                    Circle()
                        .fill(NetrekMath.color(team: config.team))
                        .frame(width: 8, height: 8)
                    Text("\(config.team.description) against \(config.enemyTeam.description)")
                }
                .font(.subheadline)
                .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var briefing: some View {
        Text(config.briefing)
            .font(.body)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "Assault Ship" does not fit the picker on Apple TV, so it is "Assault" there.
    private func shipLabel(_ ship: ShipType) -> String {
        #if os(tvOS)
        return ship.shortName
        #else
        return ship.name
        #endif
    }

    private func choice<Content: View>(_ title: String, @ViewBuilder _ picker: () -> Content) -> some View {
        choice(title, picker) { EmptyView() }
    }

    /// A choice with something under its picker, such as the ship card.
    private func choice<Content: View, Detail: View>(
        _ title: String,
        @ViewBuilder _ picker: () -> Content,
        @ViewBuilder detail: () -> Detail
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            picker()
                .pickerStyle(.segmented)
                .labelsHidden()
            detail()
        }
        .cockpitCard(verticalPadding: cardPadding)
    }

    private func back() {
        catalog.skirmishConfig = config.valid
        gameStateManager.gameScreen = .noServerSelected
    }
}
