//
//  ParallaxApp.swift
//  ParallaxTVOS
//
//  SwiftUI App lifecycle entry point for tvOS
//

import SwiftUI
import GameController
import GameKit
import NetrekProtocol

@main
struct ParallaxApp: App {
    // Managers
    @StateObject private var gameStateManager = GameStateManager()
    @StateObject private var eligibleTeams = EligibleTeams()

    // Non-observable shared resources
    private let help = Help()
    private let keymapController: KeymapController
    private let loginInformationController = LoginInformationController()
    private let messagesController: MessagesController
    private let connectionManager: ServerConnectionManager
    private let timerManager: GameTimerManager
    private let missionCatalog = MissionCatalog()
    private let gameControllerManager: GameControllerManager

    init() {
        let keymap = KeymapController()
        self.keymapController = keymap

        let connManager = ServerConnectionManager(loginInformationController: loginInformationController)
        self.connectionManager = connManager

        self.timerManager = GameTimerManager()

        self.messagesController = MessagesController(universe: Universe.universe)

        self.gameControllerManager = GameControllerManager.shared
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(
                metaServer: connectionManager.metaServer!,
                universe: Universe.universe
            )
            .environmentObject(Universe.universe)
            .environmentObject(gameStateManager)
            .environmentObject(connectionManager)
            .environmentObject(eligibleTeams)
            .environmentObject(missionCatalog)
            .task { await UnlockStore.launch(catalog: missionCatalog) }
            .environment(\.keymapController, keymapController)
            .environment(\.messagesController, messagesController)
            .environment(\.help, help)
            .environment(\.loginInformationController, loginInformationController)
            .onAppear {
                setupDependencies()
                startApp()
            }
        }
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                connectionManager.refreshMetaserver()
            case .background:
                gameStateManager.newGameState(.noServerSelected)
            default:
                break
            }
        }
    }

    private func setupDependencies() {
        gameStateManager.connectionManager = connectionManager
        gameStateManager.help = help

        connectionManager.gameStateManager = gameStateManager

        timerManager.gameStateManager = gameStateManager
        timerManager.connectionManager = connectionManager

        keymapController.networkSender = connectionManager
        keymapController.gameStateProvider = gameStateManager
        keymapController.onQuit = { [weak gameStateManager] in gameStateManager?.disconnect() }
        timerManager.onTick = { [weak keymapController] in keymapController?.shipTick() }

        gameControllerManager.keymapController = keymapController
        gameControllerManager.gameStateProvider = gameStateManager

        messagesController.networkSender = connectionManager
        messagesController.gameStateProvider = gameStateManager

        missionCatalog.gameStateManager = gameStateManager
        missionCatalog.connectionManager = connectionManager

        // Mutes are kept per server (SSS-285).
        ChatSafety.shared.serverName = { [weak connectionManager] in connectionManager?.connectedServerHostname }

        Universe.universe.wireGameStateManager(gameStateManager)
    }

    private func startApp() {
        timerManager.startTimer()
        connectionManager.refreshMetaserver()
        GCController.startWirelessControllerDiscovery { }

        // Game Center and analytics are for the App Store build only; the
        // open build has no single-player to report on and no sink (SSS-334, SSS-402).
        let availability = missionCatalog.availability
        if availability.usesGameCenter {
            GameCenterManager.shared.authenticate()
            GameCenterManager.shared.configureAccessPoint()
        }

        // The studio's analytics sink, if the provider has one (SSS-222, SSS-402).
        AppAnalytics.start(provider: missionCatalog.provider)
    }
}
