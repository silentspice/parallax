//
//  SelectTeamView.swift
//  ParallaxTVOS
//
//  Focus-based team and ship selection for tvOS using native List navigation
//

import SwiftUI
import NetrekProtocol

struct SelectTeamView: View {
    @ObservedObject var eligibleTeams: EligibleTeams
    @ObservedObject var universe: Universe
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @Environment(\.help) var help

    /// Players and Chat shows in place of the lists (SSS-285). Its Back
    /// button and the Menu button return here; neither leaves the server.
    #if DEBUG
    // Screenshots: -showPlayersAndChat opens it at once.
    @State private var showsPlayers = ProcessInfo.processInfo.arguments.contains("-showPlayersAndChat")
    #else
    @State private var showsPlayers = false
    #endif
    @FocusState private var playersFocused: Bool

    var body: some View {
        if showsPlayers {
            PlayersAndChatView {
                showsPlayers = false
                playersFocused = true
            }
            .padding(48)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            teamSelect
        }
    }

    private var teamSelect: some View {
        HStack(spacing: 0) {
            // Left column: team and ship selection
            List {
                Section {
                    Button {
                        gameStateManager.newGameState(.noServerSelected)
                    } label: {
                        Label("Select Server", systemImage: "chevron.left")
                    }

                    // Mute and report players (App Review 1.2).
                    Button {
                        showsPlayers = true
                    } label: {
                        Label("Players and Chat", systemImage: "person.2")
                    }
                    .focused($playersFocused)

                    // A new name logs in again (SSS-286).
                    PlayingAsLine(onlyAsGuest: true)
                }

                Section("Select Team") {
                    teamButton(.federation, label: "Federation", players: universe.federationPlayers, eligible: eligibleTeams.fedEligible)
                    teamButton(.roman, label: "Roman", players: universe.romanPlayers, eligible: eligibleTeams.romEligible)
                    teamButton(.kazari, label: "Kazari", players: universe.kazariPlayers, eligible: eligibleTeams.kazariEligible)
                    teamButton(.orion, label: "Orion", players: universe.orionPlayers, eligible: eligibleTeams.oriEligible)
                }

                Section("Launch Ship") {
                    shipButton(.scout, label: "Scout")
                    shipButton(.destroyer, label: "Destroyer")
                    shipButton(.cruiser, label: "Cruiser")
                    shipButton(.battleship, label: "Battleship")
                    shipButton(.assault, label: "Assault Ship")
                }
            }
            .listStyle(.grouped)
            .frame(maxWidth: .infinity)

            // Right column: status info
            VStack(alignment: .leading) {
                Text("Server \(connectionManager.connectedServerHostname ?? "unknown")")
                    .font(.title3)

                Text("Team: \(eligibleTeams.preferredTeam.description)")
                    .font(.title2)
                    .fontWeight(.bold)
                    .padding(.bottom, 8)

                // Why the last ship died (SSS-310).
                LastDeathLine()
                    .padding(.bottom, 8)

                if !universe.selectionError.isEmpty {
                    Text(universe.selectionError)
                        .font(.title3)
                        .foregroundColor(.red)
                        .padding(.bottom, 8)
                }

                Text("There is no I in team.")
                    .font(.title)
                    .padding(.bottom, 16)

                TeamListView(universe: universe)

                Spacer()

                ScrollView {
                    MessagesView(universe: universe)
                }
                .focusable(false)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            universe.selectionError = ""
        }
    }

    // MARK: - Button Builders

    private func teamButton(_ team: Team, label: String, players: Int, eligible: Bool) -> some View {
        Button {
            eligibleTeams.preferredTeam = team
            gameStateManager.selectTeam(team)
        } label: {
            HStack {
                Text(label)
                    .fontWeight(eligible ? .bold : .regular)
                Spacer()
                Text("\(players) Players")
                    .foregroundColor(.secondary)
                if eligibleTeams.preferredTeam == team {
                    Image(systemName: "checkmark")
                        .foregroundColor(.blue)
                }
            }
        }
    }

    private func shipButton(_ ship: ShipType, label: String) -> some View {
        Button {
            universe.selectionError = "Launching \(eligibleTeams.preferredTeam) \(label)"
            gameStateManager.selectShip(ship)
        } label: {
            Text(label)
        }
    }
}
