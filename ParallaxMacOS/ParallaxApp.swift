//
//  ParallaxApp.swift
//  Parallax
//
//  Main app entry point for macOS using SwiftUI App lifecycle
//

import SwiftUI
import GameController
import GameKit
import NetrekProtocol

@main
struct ParallaxApp: App {
    // Managers with @MainActor for thread safety
    @StateObject private var universe = Universe.universe
    @StateObject private var gameStateManager = GameStateManager()
    @StateObject private var connectionManager: ServerConnectionManager
    @StateObject private var timerManager = GameTimerManager()

    // Shared resources
    private let help = Help()
    private let preferencesController = PreferencesController(defaults: UserDefaults.standard)
    private let keymapController = KeymapController()
    private let loginInformationController = LoginInformationController()
    @StateObject private var missionCatalog = MissionCatalog()
    @StateObject private var windowManager = WindowManager()

    init() {
        // Initialize connection manager
        let connManager = ServerConnectionManager(loginInformationController: loginInformationController)
        _connectionManager = StateObject(wrappedValue: connManager)
    }

    var body: some Scene {
        WindowGroup {
            EverythingView(help: help, preferencesController: preferencesController)
                .environmentObject(universe)
                .environmentObject(gameStateManager)
                .environmentObject(connectionManager)
                .environmentObject(timerManager)
                .environmentObject(missionCatalog)
                .task { await UnlockStore.launch(catalog: missionCatalog) }
                .environment(\.keymapController, keymapController)
                // Publish focused objects for Commands to read reactively
                .focusedSceneObject(gameStateManager)
                .focusedSceneObject(connectionManager)
                .focusedSceneObject(windowManager)
                // L, P and U show and hide the lists (SSS-350, SSS-351).
                .gameListKeys()
                // EverythingView sets the smallest size for what it holds (SSS-291).
                // Nothing under the Play menu takes keyboard focus: AppKit draws
                // a focus ring above every view, so the message field's ring
                // showed through the menu as a blue bar.
                .disabled(showsPlayMenu)
                // The Play menu is an overlay, not a sheet: a window with a sheet
                // will not close, and SwiftUI then cancels Quit, so Command-Q
                // did nothing while the menu was up.
                .overlay {
                    if showsPlayMenu {
                        ZStack {
                            // The menus' starfield (SSS-249) covers the idle
                            // game window; it goes with the menu, so a game
                            // never draws it.
                            StarfieldBackground()
                                .contentShape(Rectangle())
                                .onTapGesture { }
                            // The overlay is outside the environment modifiers above.
                            PlaySheetView()
                                .environmentObject(gameStateManager)
                                .environmentObject(connectionManager)
                                .environmentObject(missionCatalog)
                                .environment(\.keymapController, keymapController)
                                .frame(width: 760, height: 600)
                                // Navy glass over the starfield; grey material clashed with it.
                                .background(BrandColors.navyDeep.opacity(0.72), in: RoundedRectangle(cornerRadius: 16))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16)
                                        .strokeBorder(BrandColors.cyan.opacity(0.15), lineWidth: 1)
                                }
                                .shadow(radius: 24)
                        }
                    }
                }
                // The pause menu (SSS-245) sits over the whole window, like
                // the Play menu, so EverythingView needs no change.
                .overlay {
                    if showsPauseMenu {
                        PauseOverlayView()
                            .environmentObject(gameStateManager)
                            .environmentObject(missionCatalog)
                    }
                }
                // Escape over the map, or a controller's Menu.
                .onReceive(NotificationCenter.default.publisher(for: .pauseMenuRequested)) { _ in
                    withAnimation(.easeOut(duration: 0.2)) {
                        gameStateManager.togglePauseMenu()
                    }
                }
                .onAppear {
                    setupDependencies()
                    startApp()
                    GameCenterManager.shared.accessPointSheetChanged(showing: windowManager.otherSheetShowing)
                    #if DEBUG
                    // Sample players for a screenshot of the statistics sheet.
                    if ProcessInfo.processInfo.arguments.contains("-seedPlayerStats") {
                        windowManager.showingStatistics = true
                    }
                    #endif
                }
                .sheet(isPresented: $windowManager.showingPreferences) {
                    PreferencesView(keymapController: keymapController, preferencesController: preferencesController)
                        // A sheet doesn't inherit the window's environment.
                        .environmentObject(missionCatalog)
                        // Taller for the chat switch (SSS-285).
                        .frame(width: 600, height: 500)
                        .withDoneButton()
                }
                .sheet(isPresented: $windowManager.showingLogin) {
                    LoginView(loginInformationController: loginInformationController)
                        .frame(width: 460, height: 380)
                        .withDoneButton()
                }
                // The name screen (SSS-286), on the way into a server or after
                // one refuses the name.
                .sheet(item: $connectionManager.namePrompt) { prompt in
                    PlayerNamePromptSheet(prompt: prompt)
                        .environmentObject(connectionManager)
                        .background(BrandColors.navyDeep)
                }
                .sheet(isPresented: $windowManager.showingStatistics) {
                    PlayerStatisticsView()
                        .environmentObject(gameStateManager)
                        .environmentObject(connectionManager)
                        // Opens big enough for every column, and can grow or shrink.
                        .frame(minWidth: 820, idealWidth: 1300, maxWidth: .infinity,
                               minHeight: 420, idealHeight: 560, maxHeight: .infinity)
                        .withDoneButton()
                        .background(BrandColors.navyDeep)
                        .presentationSizing(.fitted)
                }
                .sheet(isPresented: $windowManager.showingMissionBriefing) {
                    MissionBriefingView()
                        .environmentObject(gameStateManager)
                        .environmentObject(connectionManager)
                        .environmentObject(missionCatalog)
                        // A sheet doesn't inherit the window's environment; the
                        // briefing names the keys from the keymap (SSS-195).
                        .environment(\.keymapController, keymapController)
                        .frame(width: 550, height: 500)
                        .background { StarfieldBackground() }
                }
                .sheet(isPresented: $windowManager.showingMissionResults) {
                    MissionResultsView()
                        .environmentObject(gameStateManager)
                        .environmentObject(connectionManager)
                        .environmentObject(missionCatalog)
                        // Room for a new badge and three buttons; taller
                        // results scroll (MissionResultsView).
                        .frame(width: 560, height: 620)
                        .background { StarfieldBackground() }
                }
                // The Game Center bubble would cover any sheet (SSS-287).
                .onChange(of: windowManager.otherSheetShowing) { _, showing in
                    GameCenterManager.shared.accessPointSheetChanged(showing: showing)
                }
                .onChange(of: gameStateManager.gameScreen) { _, newScreen in
                    // Dismiss all mission sheets first
                    windowManager.showingMissionBriefing = false
                    windowManager.showingMissionResults = false

                    switch newScreen {
                    case .missionBriefing:
                        windowManager.showingMissionBriefing = true
                    case .missionResults:
                        windowManager.showingMissionResults = true
                    default:
                        break
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            ParallaxCommands(showsMissions: missionCatalog.availability.showsMissions)
        }

        // The galactic map in its own window (SSS-291), opened from the Window menu.
        Window("Galactic Map", id: GalacticMapWindowView.windowID) {
            GalacticMapWindowView()
                .environment(\.keymapController, keymapController)
                // So the menus still work while this window is in front.
                .focusedSceneObject(gameStateManager)
                .focusedSceneObject(connectionManager)
                .focusedSceneObject(windowManager)
        }
        .defaultSize(width: 800, height: 800)
        // ParallaxCommands names the item for both directions.
        .commandsRemoved()

        // The chat and player list in their own window (SSS-291).
        Window("Messages", id: MessagesWindowView.windowID) {
            MessagesWindowView()
                .environment(\.keymapController, keymapController)
                .environmentObject(universe)
                .environmentObject(gameStateManager)
                .environmentObject(connectionManager)
                .focusedSceneObject(gameStateManager)
                .focusedSceneObject(connectionManager)
                .focusedSceneObject(windowManager)
        }
        .defaultSize(width: 1100, height: 320)
        .commandsRemoved()

        // The planet list (P) and the rank list (U) in windows of their own
        // (SSS-351). Keys typed in them still fly the ship.
        Window("Planet List", id: PlanetListWindowView.windowID) {
            PlanetListWindowView()
                .environmentObject(gameStateManager)
                .focusedSceneObject(gameStateManager)
                .focusedSceneObject(connectionManager)
                .focusedSceneObject(windowManager)
        }
        .defaultSize(width: 560, height: 720)
        // A relaunch opens the game, never a list alone.
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Window("Ranks", id: RankListWindowView.windowID) {
            RankListWindowView()
                .focusedSceneObject(gameStateManager)
                .focusedSceneObject(connectionManager)
                .focusedSceneObject(windowManager)
        }
        .defaultSize(width: 520, height: 560)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        // The keys and buttons in use now, opened from the Help menu (SSS-312).
        Window("Keyboard Controls", id: KeyboardControlsWindowView.windowID) {
            KeyboardControlsWindowView(keymapController: keymapController)
                .focusedSceneObject(gameStateManager)
                .focusedSceneObject(connectionManager)
                .focusedSceneObject(windowManager)
        }
        .defaultSize(width: 560, height: 700)
        // A relaunch opens the game, never the help list alone.
        .restorationBehavior(.disabled)
        .commandsRemoved()
    }

    /// The Play menu follows the game state.
    private var showsPlayMenu: Bool {
        WindowManager.showsPlayMenu(
            gameState: gameStateManager.gameState,
            gameScreen: gameStateManager.gameScreen,
            otherSheetShowing: windowManager.otherSheetShowing || connectionManager.namePrompt != nil)
    }

    /// The pause menu shows over a game, never over the Play menu.
    private var showsPauseMenu: Bool {
        gameStateManager.isPaused && !showsPlayMenu
    }

    // Setup bidirectional dependencies between managers
    private func setupDependencies() {
        // Wire up manager dependencies
        gameStateManager.connectionManager = connectionManager
        gameStateManager.help = help

        connectionManager.gameStateManager = gameStateManager

        timerManager.gameStateManager = gameStateManager
        timerManager.connectionManager = connectionManager

        // Wire up keymapController dependencies
        keymapController.networkSender = connectionManager
        keymapController.gameStateProvider = gameStateManager
        keymapController.onQuit = { [weak gameStateManager] in gameStateManager?.disconnect() }
        timerManager.onTick = { [weak keymapController] in keymapController?.shipTick() }

        // Wire GameControllerManager
        let gcManager = GameControllerManager.shared
        gcManager.keymapController = keymapController
        gcManager.gameStateProvider = gameStateManager
        GCController.startWirelessControllerDiscovery { }

        // Wire MissionCatalog
        missionCatalog.gameStateManager = gameStateManager
        missionCatalog.connectionManager = connectionManager

        // Mutes are kept per server (SSS-285).
        ChatSafety.shared.serverName = { [weak connectionManager] in connectionManager?.connectedServerHostname }

        // Wire GameStateManager into Player models
        Universe.universe.wireGameStateManager(gameStateManager)
    }

    // App startup sequence
    private func startApp() {
        // Force dark mode - safe to do here when app is fully initialized
        if let darkAppearance = NSAppearance(named: .darkAqua) {
            NSApp.appearance = darkAppearance
        }

        // Start metaserver
        connectionManager.refreshMetaserver()

        // Start game timer
        timerManager.startTimer()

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

// MARK: - Sheets

private struct DoneButtonBar: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            content
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
    }
}

extension View {
    /// A Done button along the bottom of a macOS sheet; Escape also closes it.
    func withDoneButton() -> some View {
        modifier(DoneButtonBar())
    }
}
