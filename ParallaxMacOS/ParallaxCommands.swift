//
//  ParallaxCommands.swift
//  Parallax
//
//  Defines menu structure for macOS using SwiftUI Commands API
//

import SwiftUI

// MARK: - Commands

struct ParallaxCommands: Commands {
    // Use @FocusedObject for reactive updates from ObservableObject managers
    @FocusedObject var gameStateManager: GameStateManager?
    @FocusedObject var connectionManager: ServerConnectionManager?
    @FocusedObject var windowManager: WindowManager?
    @ObservedObject var panels = DetachedPanels.shared
    @ObservedObject var lists = GameListWindowState.shared
    @AppStorage(PlayerListVisibility.key) private var playerListShown = true
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    /// From the app's mission catalog: the open build has no missions (SSS-334).
    let showsMissions: Bool

    /// Pause opens over a game in play, and Resume closes it again.
    private var canPause: Bool {
        guard let gameStateManager else { return false }
        return gameStateManager.isPaused || GameStateManager.canOpenPauseMenu(gameState: gameStateManager.gameState)
    }

    var body: some Commands {
        // Server Menu
        CommandGroup(replacing: .newItem) {
            Menu("Server") {
                Button("Refresh Metaserver") {
                    connectionManager?.refreshMetaserver()
                    GameLogger.debug("Refresh Metaserver menu item clicked", category: .commands)
                }
                .disabled(gameStateManager?.gameState != .noServerSelected)

                Divider()

                Button("Play Online...") {
                    gameStateManager?.gameScreen = .playOnline
                }
                .disabled(gameStateManager?.gameState != .noServerSelected)

                if showsMissions {
                    Divider()

                    Button("Training Missions...") {
                        gameStateManager?.gameScreen = .missionSelect
                    }
                    .disabled(gameStateManager?.gameState != .noServerSelected)
                }
            }
        }

        // Team Menu
        CommandMenu("Team") {
            let preferredTeam = gameStateManager?.preferredTeam ?? .federation

            Button(preferredTeam == .federation ? "Federation ✓" : "Federation") {
                gameStateManager?.selectTeam(.federation)
            }

            Button(preferredTeam == .roman ? "Roman ✓" : "Roman") {
                gameStateManager?.selectTeam(.roman)
            }

            Button(preferredTeam == .kazari ? "Kazari ✓" : "Kazari") {
                gameStateManager?.selectTeam(.kazari)
            }

            Button(preferredTeam == .orion ? "Orion ✓" : "Orion") {
                gameStateManager?.selectTeam(.orion)
            }
        }

        // Ship Menu
        CommandMenu("Ship") {
            let preferredShip = gameStateManager?.preferredShip ?? .cruiser
            let gameState = gameStateManager?.gameState
            let canSelectShip = gameState == .loginAccepted || gameState == .gameActive

            Button(preferredShip == .scout ? "Scout ✓" : "Scout") {
                GameLogger.debug("Ship menu: Scout selected", category: .commands)
                gameStateManager?.selectShip(.scout)
            }
            .disabled(!canSelectShip)

            Button(preferredShip == .destroyer ? "Destroyer ✓" : "Destroyer") {
                GameLogger.debug("Ship menu: Destroyer selected", category: .commands)
                gameStateManager?.selectShip(.destroyer)
            }
            .disabled(!canSelectShip)

            Button(preferredShip == .cruiser ? "Cruiser ✓" : "Cruiser") {
                GameLogger.debug("Ship menu: Cruiser selected", category: .commands)
                gameStateManager?.selectShip(.cruiser)
            }
            .disabled(!canSelectShip)

            Button(preferredShip == .battleship ? "Battleship ✓" : "Battleship") {
                GameLogger.debug("Ship menu: Battleship selected", category: .commands)
                gameStateManager?.selectShip(.battleship)
            }
            .disabled(!canSelectShip)

            Button(preferredShip == .assault ? "Assault ✓" : "Assault") {
                GameLogger.debug("Ship menu: Assault selected", category: .commands)
                gameStateManager?.selectShip(.assault)
            }
            .disabled(!canSelectShip)

            Button(preferredShip == .starbase ? "Starbase ✓" : "Starbase") {
                GameLogger.debug("Ship menu: Starbase selected", category: .commands)
                gameStateManager?.selectShip(.starbase)
            }
            .disabled(!canSelectShip)

            Button(preferredShip == .battlecruiser ? "Battlecruiser ✓" : "Battlecruiser") {
                GameLogger.debug("Ship menu: Battlecruiser selected", category: .commands)
                gameStateManager?.selectShip(.battlecruiser)
            }
            .disabled(!canSelectShip)
        }

        // Move the galactic map or the chat to its own window, say on a
        // second display, and back (SSS-291).
        CommandGroup(before: .windowArrangement) {
            Button(panels.galacticMap ? "Put Galactic Map Back in Game Window" : "Galactic Map in Separate Window") {
                toggle(GalacticMapWindowView.windowID, isOpen: panels.galacticMap)
            }
            Button(panels.messages ? "Put Messages Back in Game Window" : "Messages in Separate Window") {
                toggle(MessagesWindowView.windowID, isOpen: panels.messages)
            }
            Divider()
            // The lists, also on L, P and U (SSS-350, SSS-351).
            Button(playerListShown ? "Hide Player List" : "Show Player List") {
                GameListToggle.toggle(.players, openWindow: openWindow, dismissWindow: dismissWindow)
            }
            Button(lists.planetList ? "Close Planet List" : "Planet List") {
                GameListToggle.toggle(.planets, openWindow: openWindow, dismissWindow: dismissWindow)
            }
            Button(lists.rankList ? "Close Ranks" : "Ranks") {
                GameListToggle.toggle(.ranks, openWindow: openWindow, dismissWindow: dismissWindow)
            }
            Divider()
        }

        // Nothing to print; Command-P pauses instead.
        CommandGroup(replacing: .printItem) { }

        // The Help menu opens How To Play in the Play menu card, in place
        // of the old Help book. Only from the menu: during a game the card
        // isn't shown.
        CommandGroup(replacing: .help) {
            Button("How To Play") {
                gameStateManager?.gameScreen = .howToPlay
            }
            .keyboardShortcut("?", modifiers: .command)
            .disabled(gameStateManager?.gameState != .noServerSelected)

            // A window of its own, so it works during a game too (SSS-312).
            // The game window stays the key window, so keys still reach the
            // game; only a click in the list moves the keyboard to it.
            Button("Keyboard Controls") {
                let gameWindow = NSApp.keyWindow
                openWindow(id: KeyboardControlsWindowView.windowID)
                // makeKey keeps the list in front; it only moves the keyboard back.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    if let gameWindow, gameWindow.isVisible { gameWindow.makeKey() }
                }
            }
        }

        // Game Menu
        CommandMenu("Game") {
            Button(gameStateManager?.isPaused == true ? "Resume" : "Pause") {
                withAnimation(.easeOut(duration: 0.2)) {
                    gameStateManager?.togglePauseMenu()
                }
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(!canPause)

            Button("Disconnect") {
                gameStateManager?.disconnect()
            }
            .disabled(gameStateManager?.gameState == .noServerSelected || gameStateManager?.gameState == nil)

            Divider()

            Button("Preferences...") {
                windowManager?.showingPreferences = true
            }
            .keyboardShortcut(",", modifiers: .command)

            Button("Login Information...") {
                windowManager?.showingLogin = true
            }

            Divider()

            Button("Player Statistics...") {
                windowManager?.showingStatistics = true
            }
            .disabled(!PlayerStatistics.menuEnabled(
                gameState: gameStateManager?.gameState,
                inTrainingMission: gameStateManager?.inTrainingMission ?? false))

            Divider()

            // The shared Controls screen, in the Play menu card, covers
            // controllers too, so there is one guide to keep up to date.
            Button("Game Controller Help...") {
                gameStateManager?.gameScreen = .controls
            }
            .disabled(!MacMenuRules.canOpenControls(gameState: gameStateManager?.gameState))

            Divider()

            Button("Game Center...") {
                GameCenterManager.shared.showDashboard()
            }
        }
    }

    private func toggle(_ windowID: String, isOpen: Bool) {
        if isOpen {
            dismissWindow(id: windowID)
        } else {
            openWindow(id: windowID)
        }
    }
}
