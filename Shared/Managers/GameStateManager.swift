//
//  GameStateManager.swift
//  Netrek2
//
//  Manages game state transitions with thread safety via @MainActor
//

import Foundation
import SwiftUI
import Combine
import NetrekProtocol

@MainActor
class GameStateManager: ObservableObject {
    @Published private(set) var gameState: GameState = .noServerSelected {
        didSet {
            // If a pending screen override was set (e.g. returning to mission select
            // after disconnect), use it instead of the default sync.
            if let pending = pendingGameScreen {
                gameScreen = pending
                pendingGameScreen = nil
                return
            }
            // Sync gameScreen to match gameState
            switch gameState {
            case .noServerSelected:
                gameScreen = .noServerSelected
            case .serverSelected: gameScreen = .serverSelected
            case .serverConnected: gameScreen = .serverConnected
            case .serverSlotFound: gameScreen = .serverSlotFound
            case .loginAccepted: gameScreen = .loginAccepted
            case .gameActive:
                gameScreen = .gameActive
            }
            // The Game Center bubble hides during a game (SSS-287).
            GameCenterManager.shared.accessPointGameStateChanged(gameState)
        }
    }
    /// UI screen routing — mirrors gameState but can be manually set for help/credits/preferences
    @Published var gameScreen: GameScreen = .noServerSelected {
        didSet {
            // Apple TV shows the Game Center bubble on the Play menu only (SSS-367).
            GameCenterManager.shared.accessPointScreenChanged(gameScreen)
            // Every way to the public server list comes through here.
            if gameScreen == .playOnline && oldValue != .playOnline {
                AppAnalytics.shared.track(.playOnlineChosen)
            }
            // Ships and Controls open from the Play menu or from How To
            // Play; Back goes to whichever it was.
            if gameScreen == .ships || gameScreen == .controls {
                guideReturnScreen = oldValue == .howToPlay ? .howToPlay : .noServerSelected
            }
        }
    }

    /// Where Back on the Ships and Controls screens returns: the Play menu,
    /// or How To Play when that opened them.
    private(set) var guideReturnScreen: GameScreen = .noServerSelected

    /// Set this before a disconnect to override the screen that gameState's didSet would navigate to.
    var pendingGameScreen: GameScreen?

    /// When true, a training mission is running. Player deaths are handled
    /// by the server (auto-respawn) and the mission system (failure detection)
    /// rather than navigating to the outfit screen.
    var inTrainingMission = false

    /// When true, the pause menu is showing. In training the local server's
    /// world tick is paused too; online the game keeps running on the server
    /// and the menu only offers Resume or Leave Game.
    @Published var isPaused: Bool = false

    /// The unlock offer card is on screen (SSS-329). Escape and a
    /// controller's Menu close the card; they must not open the pause menu
    /// under it (the results screen still has its finished game connected).
    var unlockOfferIsOpen = false

    // Dependencies injected from App
    weak var connectionManager: ServerConnectionManager?
    weak var help: Help?
    var clientTypeSent = false

    var preferredTeam: Team = .federation
    var preferredShip: ShipType = .cruiser
    var initialTeamSet = false

    /// Where packets go. Nil means `connectionManager`; tests set a mock here.
    var packetSender: NetworkSending?

    /// How often the outfit request is re-sent while waiting to enter the game.
    static var outfitRetryInterval: Duration = .seconds(2)

    /// Re-sends the outfit request until the server answers (SSS-260). Nil
    /// when not waiting, including after a refusal, until the player picks again.
    private(set) var outfitRetryTask: Task<Void, Never>?

    /// Why the last ship died online, in a plain sentence (SSS-310). Set
    /// when the server reports the death; cleared on leaving the server.
    @Published var lastDeath: String?

    /// Counts deaths online, so two deaths with the same sentence still
    /// show twice. The overlay is keyed on it, not on the text.
    @Published private(set) var deathCount = 0

    /// A new death: count it, with its reason as first read.
    func shipDied(reason: String?) {
        deathCount += 1
        lastDeath = reason
    }

    /// The reason read again a moment later, for the same death only.
    func updateDeathReason(_ reason: String?, forDeath count: Int) {
        guard count == deathCount, let reason else { return }
        lastDeath = reason
    }

    /// A mission or Skirmish on the built-in server, as opposed to an online
    /// game. The one test for it, used by the tips and the launch screen.
    var isLocalGame: Bool {
        inTrainingMission || connectionManager?.isLocalConnection == true
    }

    /// Whether the screen shows "Launching" in place of the online
    /// connection and team select screens (SSS-308). The Apple TV and iPad
    /// ask this; the Mac routes its screens differently.
    func coversConnectionScreens(slot: SlotStatus) -> Bool {
        GameScreen.coversConnectionScreens(gameScreen, slot: slot, localGame: isLocalGame)
    }

    /// A random tip between games online. Missions and Skirmish show none:
    /// the tutorial prompts teach the controls there, and a tip asked for
    /// on the way in drew over the start of the mission (SSS-309).
    private func queueTip() {
        if isLocalGame {
            help?.noTip()
        } else {
            help?.nextTip()
        }
    }

    // Transition to new game state with side effects
    func newGameState(_ newState: GameState) {
        GameLogger.debug("Game State: moving from \(self.gameState.rawValue) to \(newState.rawValue)", category: .gameState)

        switch newState {
        case .noServerSelected:
            stopOutfitRequests()
            isPaused = false
            connectionManager?.resetConnection()
            lastDeath = nil
            // The Play menu is never a game, so it always gets its tip,
            // even when a mission ended without clearing inTrainingMission.
            // A mission launched from it cancels the tip again.
            help?.nextTip()
            Universe.universe.reset()
            self.gameState = newState
            // Every leave, Retry and backgrounding comes through here, so it
            // isn't an error to show the player; the log keeps it.
            GameLogger.debug("GameState \(newState): connection reset", category: .gameState)
            connectionManager?.refreshMetaserver()

        case .serverSelected:
            queueTip()
            self.gameState = newState
            connectionManager?.createPacketAnalyzer()

        case .serverConnected:
            queueTip()
            self.clientTypeSent = false
            self.gameState = newState

            guard connectionManager?.reader != nil || connectionManager?.isLocalConnection == true else {
                self.newGameState(.noServerSelected)
                return
            }

            connectionManager?.sendSocketAndFeatures()

        case .serverSlotFound:
            self.gameState = newState
            GameLogger.debug("GameStateManager.newGameState: .serverSlotFound", category: .gameState)

            // Send login credentials
            connectionManager?.sendLogin()

        case .loginAccepted:
            queueTip()
            // Online, a death ends the game the menu was open over, so the
            // next ship starts unpaused. Training pauses its own server.
            if !inTrainingMission { isPaused = false }
            self.gameState = newState

            // Auto-select ship to launch game (similar to team auto-selection)
            startOutfitRequests(firstAfter: .milliseconds(500))

        case .gameActive:
            help?.noTip()
            self.gameState = newState
            stopOutfitRequests()

            if !clientTypeSent && !inTrainingMission {
                let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
                let buildVersion = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "unknown"

                #if os(macOS)
                let platform = "MacOS"
                #elseif os(tvOS)
                let platform = "tvOS"
                #elseif os(iOS)
                let platform = "iPadOS"
                #endif

                let data = MakePacket.cpMessage(
                    message: "I am using the Parallax Client version \(appVersion) build \(buildVersion) on \(platform)",
                    team: .ogg,
                    individual: 0
                )
                clientTypeSent = true
                connectionManager?.send(content: data)
            }
        }
    }

    // Ship selection with network protocol
    func selectShip(_ ship: ShipType) {
        GameLogger.debug("selectShip called with ship: \(ship), gameState: \(gameState), preferredTeam: \(preferredTeam)", category: .gameState)
        self.preferredShip = ship

        if self.gameState == .loginAccepted {
            guard let sender else {
                GameLogger.debug("selectShip: No connection available in loginAccepted state", category: .gameState)
                return
            }
            GameLogger.debug("selectShip: Sending cpUpdates and cpOutfit for team: \(preferredTeam), ship: \(preferredShip)", category: .gameState)
            sender.send(content: MakePacket.cpUpdates())
            sender.send(content: MakePacket.cpOutfit(team: self.preferredTeam, ship: self.preferredShip))
            // A pick after a refusal keeps trying too, in case it lands
            // while the server is still ignoring input.
            if outfitRetryTask == nil {
                startOutfitRequests(firstAfter: Self.outfitRetryInterval)
            }
        }

        if self.gameState == .gameActive {
            guard let sender else {
                GameLogger.debug("selectShip: No connection available in gameActive state", category: .gameState)
                return
            }
            GameLogger.debug("selectShip: Sending cpRefit for ship: \(preferredShip)", category: .gameState)
            sender.send(content: MakePacket.cpRefit(newShip: self.preferredShip))
        }

        if self.gameState != .loginAccepted && self.gameState != .gameActive {
            GameLogger.debug("selectShip: gameState is \(gameState), not loginAccepted or gameActive - no packet sent", category: .gameState)
        }
    }

    private var sender: NetworkSending? {
        if let packetSender { return packetSender }
        guard let connectionManager,
              connectionManager.reader != nil || connectionManager.isLocalConnection else { return nil }
        return connectionManager
    }

    // The classic server ignores all input while our ship explodes and until
    // our last torpedoes and plasma expire (ntserv redraw.c), so an outfit
    // request sent then is lost. Keep asking until SP_PICKOK answers (SSS-260).
    private func startOutfitRequests(firstAfter delay: Duration) {
        outfitRetryTask?.cancel()
        outfitRetryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: delay)
            while !Task.isCancelled {
                guard let self, self.gameState == .loginAccepted else { return }
                GameLogger.debug("Requesting ship: \(self.preferredShip)", category: .gameState)
                self.selectShip(self.preferredShip)
                try? await Task.sleep(for: Self.outfitRetryInterval)
            }
        }
    }

    private func stopOutfitRequests() {
        outfitRetryTask?.cancel()
        outfitRetryTask = nil
    }

    /// Our slot reached the outfit state (SP_PSTATUS POUTFIT): the server is
    /// listening again, so ask now rather than at the next retry.
    func serverReadyForOutfit() {
        guard gameState == .loginAccepted, !inTrainingMission, outfitRetryTask != nil else { return }
        selectShip(preferredShip)
    }

    // Team selection
    func selectTeam(_ team: Team) {
        self.preferredTeam = team
    }

    // Team eligibility update from server
    // Leave the game or server and return to server selection. Goes through
    // .noServerSelected, which also says goodbye to the server, clears the
    // game, and refreshes the server list.
    /// Set by MissionCatalog: leaves a training mission or Skirmish and
    /// ends it, rather than dropping to the Play menu with it half-open.
    var leaveTrainingMission: (() -> Void)?

    func disconnect() {
        if inTrainingMission, let leave = leaveTrainingMission {
            leave()
            return
        }
        newGameState(.noServerSelected)
    }

    // MARK: - Pause menu

    /// Whether the pause menu can open: over a game in play, or over a death
    /// waiting for the next ship. Not over the menus or a connection starting.
    nonisolated static func canOpenPauseMenu(gameState: GameState) -> Bool {
        gameState == .gameActive || gameState == .loginAccepted
    }

    /// Opens the pause menu. A training mission or Skirmish pauses its own
    /// server; online there is no server of ours to pause, so the game
    /// keeps running and the menu only offers Resume or Leave Game.
    func openPauseMenu() {
        guard !isPaused, !unlockOfferIsOpen, Self.canOpenPauseMenu(gameState: gameState) else { return }
        if inTrainingMission {
            connectionManager?.setLocalServerPaused(true)
        }
        isPaused = true
    }

    func closePauseMenu() {
        // An iPad window too narrow to play keeps the mission waiting (SSS-219).
        if connectionManager?.hasRoomToPlay != false {
            connectionManager?.setLocalServerPaused(false)
        }
        isPaused = false
    }

    /// Escape, Command-P or a controller's Menu on the Mac and iPad: a
    /// second press closes the menu again.
    func togglePauseMenu() {
        if isPaused {
            closePauseMenu()
        } else {
            openPauseMenu()
        }
    }

    // The server refused the outfit request (SP_PICKOK 0): the player is not
    // in the game, so say so where they will see it.
    func outfitRefused() {
        stopOutfitRequests()
        GameLogger.debug("Outfit refused for \(preferredTeam) \(preferredShip)", category: .gameState)
        Universe.universe.gotMessage("The server refused \(preferredTeam.description) in a \(preferredShip.description). That team or ship may be full; choose another and try again.")
    }

    // Keep the player's team while the server allows it; otherwise switch to
    // the first open team, so the outfit request is never one the server refuses.
    // Runs on every SP_MASK, so a team left over from a training mission is
    // corrected on the next server.
    func updateTeamEligibility(mask: UInt8) {
        let playable: [Team] = [.federation, .roman, .kazari, .orion]
        let open = playable.filter { mask & UInt8($0.rawValue) != 0 }
        guard let firstOpen = open.first else { return }

        self.initialTeamSet = true
        if !open.contains(self.preferredTeam) {
            GameLogger.debug("Team \(preferredTeam) is closed on this server; switching to \(firstOpen)", category: .gameState)
            self.preferredTeam = firstOpen
        }
    }
}

// MARK: - GameStateProviding Conformance

extension GameStateManager: GameStateProviding {
    // Provides gameState to legacy components during transition
}

// MARK: - Notifications

extension Notification.Name {
    /// Posted when Menu on a controller is pressed during a game, training or
    /// online, and on the Mac when Escape is pressed over the map. The screen
    /// showing the game opens the pause menu (Mac and iPad: or closes it).
    static let pauseMenuRequested = Notification.Name("ParallaxPauseMenuRequested")
}

extension GameStateManager {
    /// Whether the message field, Send To All switch, MAYDAY and ESCORT
    /// controls are shown. Single-player games (training missions and
    /// Skirmish) have nobody to talk to, so they are hidden there. Incoming
    /// messages still show: missions use them for objectives and banners.
    var showsChatSendControls: Bool { !inTrainingMission }
}
