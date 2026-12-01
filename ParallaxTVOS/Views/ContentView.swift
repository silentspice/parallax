//
//  ContentView.swift
//  ParallaxTVOS
//
//  State-based navigation for tvOS
//

import SwiftUI
import NetrekProtocol

struct ContentView: View {

    @ObservedObject var serverUpdate = Universe.universe.serverUpdate
    @ObservedObject var metaServer: MetaServer
    @ObservedObject var universe: Universe

    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @EnvironmentObject var eligibleTeams: EligibleTeams
    @Environment(\.help) var help
    @Environment(\.loginInformationController) var loginInformationController

    @ObservedObject private var controllers = GameControllerManager.shared
    @ObservedObject private var refit = RefitController.shared

    /// Whether gameplay is active (controller input bypasses focus engine).
    /// While paused the focus engine must be on so the pause overlay is navigable.
    /// Without a game controller it stays on too, so the Siri Remote's Menu
    /// press reaches the screen and pauses (SSS-239).
    private var isGameplay: Bool {
        FlightControls.gameTakesControllerInput(
            gameOnScreen: isGameScreen,
            isPaused: gameStateManager.isPaused,
            controllerConnected: controllers.isControllerConnected,
            refitPickerOpen: refit.isOpen
        )
    }

    private var isGameScreen: Bool {
        switch (gameStateManager.gameScreen, universe.players[universe.me].slotStatus) {
        case (.gameActive, _), (.loginAccepted, .explode):
            return true
        default:
            return false
        }
    }

    /// A mission or Skirmish on its way in: no online connection or team
    /// select screens (SSS-308).
    private var coversConnectionScreens: Bool {
        gameStateManager.coversConnectionScreens(slot: universe.players[universe.me].slotStatus)
    }

    @ViewBuilder
    private func tacticalScreen() -> some View {
        TacticalHudView(universe: universe, me: universe.players[universe.me], help: help ?? Help())
            .overlay(alignment: .top) { MissionObjectiveOverlay() }
            // CLOAKED and REPAIRING, the server's last message and the
            // tutorial prompt in one stack, so none draw over another
            // (SSS-241, SSS-306).
            .overlay(alignment: .bottom) { TacticalBottomStack(me: universe.players[universe.me]) }
            .overlay { MissionBannerOverlay() }
            .overlay { LastDeathOverlay() }
            .overlay { if gameStateManager.isPaused { PauseOverlayView() } }
    }

    var body: some View {
        GameControllerEventView(gameplayActive: isGameplay) {
            switch (gameStateManager.gameScreen, universe.players[universe.me].slotStatus) {
            case _ where coversConnectionScreens:
                MissionLaunchingView()
            case (.missionSelect, _):
                MissionSelectView()
            case (.missionBriefing, _):
                MissionBriefingView()
            case (.missionResults, _):
                MissionResultsView()
            case (.noServerSelected, _):
                PlayMenuView()
            case (.controls, _):
                ControlsView()
            case (.skirmishSetup, _):
                SkirmishSetupView()
            case (.playOnline, _):
                PickServerView(metaServer: metaServer, universe: universe)
            case (.preferences, _):
                TVSettingsView()
            case (.ships, _):
                ShipsGuideView()
            case (.howToPlay, _):
                HowToPlayView()
            case (.credits, _):
                CreditsView()
            case (.serverSelected, _):
                ServerSelectedView(server: connectionManager.connectedServerHostname ?? "unknown")
            case (.serverConnected, _):
                ServerConnectedView(universe: universe)
            case (.serverSlotFound, _):
                ServerSlotView()
            case (.loginAccepted, .explode):
                tacticalScreen()
            case (.loginAccepted, _):
                SelectTeamView(eligibleTeams: eligibleTeams, universe: universe)
            case (.gameActive, _):
                tacticalScreen()
            default:
                PlayMenuView()
            }
        }
        // The hosted screens get the safe area from UIKit and keep to it;
        // only the game's space runs to the edges (SSS-367).
        .ignoresSafeArea()
        // The menus' starfield (SSS-249). Gone whenever a game or a
        // connection is on screen, so it costs no frame time in play.
        .background {
            if !gameStateManager.gameScreen.isInGame {
                StarfieldBackground()
            }
        }
        // The name screen (SSS-286), on the way into a server or after one
        // refuses the name. Menu closes it and starts nothing.
        .sheet(item: $connectionManager.namePrompt) { prompt in
            PlayerNamePromptSheet(prompt: prompt)
                .environmentObject(connectionManager)
        }
        .onReceive(NotificationCenter.default.publisher(for: .pauseMenuRequested)) { _ in
            // Online there is no server of ours to pause; the menu only opens.
            withAnimation(.easeOut(duration: 0.2)) {
                gameStateManager.openPauseMenu()
            }
        }
    }
}
