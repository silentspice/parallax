//
//  ContentView.swift
//  ParallaxiPad
//
//  Created by Darrell Root on 6/7/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import NetrekProtocol

struct ContentView: View {

    @ObservedObject var serverUpdate = Universe.universe.serverUpdate
    @ObservedObject var metaServer: MetaServer
    @ObservedObject var universe: Universe

    // Environment objects from SceneDelegate
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @EnvironmentObject var eligibleTeams: EligibleTeams
    @Environment(\.help) var help
    @Environment(\.loginInformationController) var loginInformationController

    @State var displayHelp = false

    // Room to play (SSS-219): the game is offered only in regular width
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @EnvironmentObject var catalog: MissionCatalog
    @State private var pausedForRoom = false

    private var hasRoomToPlay: Bool { hSizeClass != .compact }

    var body: some View {
        screen
            // The menus' starfield (SSS-249). Gone whenever a game or a
            // connection is on screen, so it costs no frame time in play.
            .background {
                if !gameStateManager.gameScreen.isInGame {
                    StarfieldBackground()
                }
            }
            .overlay {
                if gameStateManager.gameScreen.isInGame && !hasRoomToPlay {
                    NarrowWindowNotice()
                }
            }
            .onChange(of: hasRoomToPlay, initial: true) { _, room in
                connectionManager.hasRoomToPlay = room
                pauseForRoom(room: room)
            }
            .onChange(of: gameStateManager.gameScreen.isInGame, initial: true) { _, inGame in
                OrientationLock.update(inGame: inGame)
                if !inGame { pausedForRoom = false }
            }
            // The name screen (SSS-286), on the way into a server or after one
            // refuses the name. Swiping it away starts nothing.
            .sheet(item: $connectionManager.namePrompt) { prompt in
                PlayerNamePromptSheet(prompt: prompt)
                    .environmentObject(connectionManager)
                    .background { StarfieldBackground() }
            }
            // A game controller's Menu; the Pause button opens the menu directly.
            .onReceive(NotificationCenter.default.publisher(for: .pauseMenuRequested)) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    gameStateManager.togglePauseMenu()
                }
            }
    }

    /// A training mission waits while its window is too narrow; it carries
    /// on when there is room again. A server game can't wait.
    private func pauseForRoom(room: Bool) {
        if !room, gameStateManager.gameScreen.isInGame, gameStateManager.inTrainingMission, !pausedForRoom {
            connectionManager.setLocalServerPaused(true)
            pausedForRoom = true
        } else if room, pausedForRoom {
            // With the pause menu open the mission stays paused for it.
            if !gameStateManager.isPaused {
                connectionManager.setLocalServerPaused(false)
            }
            pausedForRoom = false
        }
    }

    private var screen: some View {
        switch (gameStateManager.gameScreen, universe.players[universe.me].slotStatus) {
        // A mission or Skirmish on its way in: no online connection or team
        // select screens (SSS-308).
        case _ where gameStateManager.coversConnectionScreens(slot: universe.players[universe.me].slotStatus):
            return AnyView(MissionLaunchingView())
        case (.missionSelect, _):
            return AnyView(MissionSelectView())
        case (.missionBriefing, _):
            return AnyView(MissionBriefingView())
        case (.missionResults, _):
            return AnyView(MissionResultsView())
        case (.howToPlay, _):
            return AnyView(HowToPlayView())
        case (.ships, _):
            return AnyView(ShipsGuideView())
        case (.credits, _):
            return AnyView(CreditsView())
        case (.preferences, _):
            return AnyView(SettingsView(loginInformationController: connectionManager.loginInformationController))
        case (.noServerSelected, _):
            return AnyView(PlayMenuView())
        case (.controls, _):
            return AnyView(ControlsView())
        case (.skirmishSetup, _):
            return AnyView(SkirmishSetupView())
        case (.playOnline, _):
            return AnyView(PickServerView(metaServer: metaServer, universe: universe))
        case (.serverSelected, _):
            return AnyView(ServerSelectedView(server: connectionManager.connectedServerHostname ?? "unknown"))
        case (.serverConnected, _):
            return AnyView(ServerConnectedView(universe: universe))
        case (.serverSlotFound, _):
            return AnyView(ServerSlotView())
        case (.loginAccepted, .explode):
            return AnyView(TacticalHudView(universe: universe, me: universe.players[universe.me], help: help ?? Help())
                .overlay { LastDeathOverlay() }
                .overlay { pauseMenu })
        case (.loginAccepted, _):
            return AnyView(SelectTeamView(eligibleTeams: eligibleTeams, universe: universe))
        case (.gameActive, _):
            return AnyView(TacticalHudView(universe: universe, me: universe.players[universe.me], help: help ?? Help())
                .overlay(alignment: .top) { MissionObjectiveOverlay() }
                .overlay { MissionBannerOverlay() }
                .overlay { LastDeathOverlay() }
                .overlay { pauseMenu })
        }
    }

    @ViewBuilder
    private var pauseMenu: some View {
        if gameStateManager.isPaused { PauseOverlayView() }
    }
}
