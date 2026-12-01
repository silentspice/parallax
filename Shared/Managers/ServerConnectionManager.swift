//
//  ServerConnectionManager.swift
//  Netrek2
//
//  Manages server connections, TCP reader, and packet analysis
//

import Foundation
import SwiftUI
import Combine
import NetrekProtocol
import SinglePlayerAPI

/// What the manager needs from its connection to an online server: a
/// `TcpReader`, or a fake in tests, so no test opens a socket.
nonisolated protocol ServerReader: NetworkSending {
    var hostname: String { get }
    func receive()
    func resetConnection()
}

extension TcpReader: ServerReader {}

/// One reader's callbacks, handed to that reader as its delegate. The
/// manager acts on them only while that reader is still its own, so a
/// late end or late bytes from a reader it already closed can't touch
/// the next connection (SSS-311).
nonisolated final class ReaderCallbacks: NetworkDelegateExtended, @unchecked Sendable {
    private weak var manager: ServerConnectionManager?

    init(manager: ServerConnectionManager) {
        self.manager = manager
    }

    func gotData(data: Data, from: String, port: Int) {
        guard !data.isEmpty else { return }
        Task { @MainActor in self.manager?.readerGotData(data, from: self) }
    }

    func connectionEnded(_ end: ConnectionEnd) {
        Task { @MainActor in self.manager?.readerEnded(end, from: self) }
    }

    func connectionStateChanged(connected: Bool) {
        Task { @MainActor in self.manager?.readerChanged(connected: connected, from: self) }
    }
}

/// The built-in server's callbacks, one set per game, like
/// `ReaderCallbacks`. The manager reads a game's packets only while that
/// game is its own, so a late packet from a game the player left, or from
/// the one Retry replaced, can't start or end another (SSS-246).
nonisolated final class BridgeCallbacks: NetworkDelegateExtended, @unchecked Sendable {
    private weak var manager: ServerConnectionManager?

    init(manager: ServerConnectionManager) {
        self.manager = manager
    }

    func gotData(data: Data, from: String, port: Int) {
        guard !data.isEmpty else { return }
        Task { @MainActor in self.manager?.bridgeGotData(data, from: self) }
    }

    func connectionStateChanged(connected: Bool) {
        Task { @MainActor in self.manager?.bridgeChanged(connected: connected, from: self) }
    }
}

@MainActor
class ServerConnectionManager: ObservableObject {
    // Network components
    @Published var metaServer: MetaServer?
    var reader: ServerReader?
    /// The callbacks of `reader`; anything from other callbacks is old news.
    private var readerCallbacks: ReaderCallbacks?
    /// Opens a connection to an online server. Tests swap in a fake.
    var makeReader: (_ hostname: String, _ port: Int, _ delegate: NetworkDelegateExtended) -> ServerReader? = {
        TcpReader(hostname: $0, port: $1, delegate: $2)
    }
    var analyzer: PacketAnalyzer?
    /// The game on the built-in server, for missions and Skirmish (SSS-334).
    var localSession: (any LocalGameSession)?
    /// The callbacks of `localSession`; anything from other callbacks is old news.
    private var bridgeCallbacks: BridgeCallbacks?

    // Server capabilities
    var serverFeatures: [String] = []
    /// RC_DISTRESS: classic servers relay distress calls in binary, which
    /// the app words itself (SSS-349).
    let clientFeatures: [String] = ["FEATURE_PACKETS", "SHIP_CAP", "SP_GENERIC_32", "TIPS", "RC_DISTRESS"]

    // Dependencies
    weak var gameStateManager: GameStateManager?
    var loginInformationController: LoginInformationController

    // Computed property for connected server hostname
    var connectedServerHostname: String? {
        if localSession != nil { return "local" }
        return reader?.hostname
    }

    // Whether we're connected to an in-process embedded server
    var isLocalConnection: Bool {
        return localSession != nil
    }

    /// False while the window is too narrow to play (SSS-219). The iPad
    /// screen sets it from its size class; Mac and Apple TV leave it true.
    /// Every way into a game checks it, not just the buttons that are hidden.
    var hasRoomToPlay = true

    /// The name screen to show (SSS-286), or nil. Each app presents it.
    @Published var namePrompt: NamePrompt?
    /// The login sent to the server now connected, or nil before one.
    @Published private(set) var currentLogin: OnlineLogin?
    /// The last server joined, for a new login after a new name.
    private var lastServer: (hostname: String, port: Int)?

    /// Why the app last left an online server on its own, for the server
    /// list (SSS-311). Cleared by the next connection.
    @Published private(set) var lostServer: LostServer?
    /// What the server said just before it was lost, if anything: a
    /// second line under the reason. Cleared with it.
    @Published private(set) var lostServerLastWords: String?

    /// Nil makes the apps' own (an in-memory one under the test host).
    init(loginInformationController: LoginInformationController? = nil) {
        self.loginInformationController = loginInformationController ?? LoginInformationController()

        // Initialize metaserver
        self.metaServer = MetaServer(
            primary: "metaserver.netrek.org",
            backup: "metaserver2.netrek.org",
            port: 3521
        )
    }

    // Refresh metaserver list
    func refreshMetaserver() {
        metaServer?.update()
    }

    // Configure metaserver with specific hosts
    func configureMetaserver(primary: String, backup: String, port: Int = 3521) {
        self.metaServer = MetaServer(primary: primary, backup: backup, port: port)
        metaServer?.update()
    }

    /// Play Online's way into a server: the first time, or when a question
    /// about the name is open, the name screen shows first and the game
    /// starts when the player answers it (SSS-286). False when nothing started.
    @discardableResult
    func playOnline(hostname: String) -> Bool {
        let hostname = hostname.trimmingCharacters(in: .whitespaces)
        guard !hostname.isEmpty, hasRoomToPlay,
              gameStateManager?.gameState == .noServerSelected || gameStateManager?.gameState == .serverSelected
        else { return false }
        if case .ask(let reason) = loginInformationController.plan(for: hostname) {
            namePrompt = NamePrompt(reason: reason, host: hostname)
            return false
        }
        return connectToServerFromMetaserver(hostname: hostname)
    }

    /// "Choose a name" on team select or the server list.
    func chooseName() {
        let host = gameStateManager?.gameState == .loginAccepted ? connectedServerHostname : nil
        namePrompt = NamePrompt(reason: .chosen, host: host, rejoins: host != nil)
    }

    /// The player answered the name screen.
    func finishNamePrompt(_ prompt: NamePrompt, _ outcome: NamePromptOutcome) {
        namePrompt = nil
        loginInformationController.apply(outcome, to: prompt.reason, host: prompt.host)
        switch NamePromptFollowUp.after(prompt, outcome) {
        case .nothing:
            break
        case .connect(let host):
            _ = connectToServerFromMetaserver(hostname: host)
        case .rejoin(let host):
            // Leave and join again, so the server sees the new name.
            let port = lastServer?.port ?? WELLKNOWNPORT
            gameStateManager?.newGameState(.noServerSelected)
            _ = connectToServer(hostname: host, port: port)
        }
    }

    // Connect to a server from metaserver list by hostname
    func connectToServerFromMetaserver(hostname: String) -> Bool {
        if let server = metaServer?.servers[hostname] {
            return connectToServer(hostname: server.hostname, port: server.port)
        } else {
            // Server not in metaserver list, try default port
            return connectToServer(hostname: hostname, port: WELLKNOWNPORT)
        }
    }

    // Connect to a server
    func connectToServer(hostname: String, port: Int = WELLKNOWNPORT) -> Bool {
        guard hasRoomToPlay else {
            GameLogger.debug("Not starting a game: the window is too narrow to play", category: .connection)
            return false
        }
        guard gameStateManager?.gameState == .noServerSelected ||
              gameStateManager?.gameState == .serverSelected else {
            GameLogger.debug("Cannot connect while in state \(gameStateManager?.gameState.rawValue ?? "unknown")", category: .connection)
            return false
        }

        if reader != nil {
            resetConnection()
        }

        GameLogger.debug("Connecting to server \(hostname):\(port)", category: .connection)
        clearLostServer()
        lastServer = (hostname, port)
        currentLogin = nil
        let callbacks = ReaderCallbacks(manager: self)
        if let reader = makeReader(hostname, port, callbacks) {
            self.reader = reader
            self.readerCallbacks = callbacks
            gameStateManager?.newGameState(.serverSelected)
            return true
        } else {
            GameLogger.debug("ServerConnectionManager failed to create TcpReader", category: .connection)
            return false
        }
    }

    /// Start a mission or Skirmish on the built-in server (SSS-334): the
    /// provider builds the game, and its packets come back through
    /// `BridgeCallbacks` as an online server's come through the reader.
    /// False, and nothing started, when there is no room to play, the app
    /// is mid-connection, or the provider has no such game.
    func connectToGame(_ request: GameRequest,
                       provider: any SinglePlayerProvider,
                       events: MissionEvents = MissionEvents()) -> Bool {
        guard hasRoomToPlay else {
            GameLogger.debug("Not starting a game: the window is too narrow to play", category: .connection)
            return false
        }
        guard gameStateManager?.gameState == .noServerSelected ||
              gameStateManager?.gameState == .serverSelected else {
            GameLogger.debug("Cannot start a game while in state \(gameStateManager?.gameState.rawValue ?? "unknown")", category: .connection)
            return false
        }

        // Ask before leaving the game the app has: a request the provider
        // can't serve must end nothing.
        guard provider.hasGame(request) else {
            GameLogger.debug("The single-player provider has no game for \(request)", category: .connection)
            return false
        }

        if reader != nil || localSession != nil {
            resetConnection()
        }

        GameLogger.debug("Starting a game on the built-in server", category: .connection)
        let callbacks = BridgeCallbacks(manager: self)
        guard let session = provider.startGame(request, connection: callbacks, events: events) else {
            GameLogger.debug("The single-player provider has no game for \(request)", category: .connection)
            return false
        }
        clearLostServer()
        bridgeCallbacks = callbacks
        localSession = session
        createPacketAnalyzer()

        // Drive the state machine synchronously in correct order.
        // (connectionStateChanged uses Task{} which would defer, so we
        //  call newGameState directly since we're already @MainActor.)
        gameStateManager?.newGameState(.serverSelected)
        gameStateManager?.newGameState(.serverConnected)

        // Now flush initial server data (SP_MOTD + SP_YOU).
        // This triggers serverSlotFound via PacketAnalyzer, which is the
        // correct next state after serverConnected.
        session.start()
        return true
    }

    // Create packet analyzer when connection is established
    func createPacketAnalyzer() {
        let analyzer = PacketAnalyzer(delegate: self)
        // The built-in server hands over whole packets in every flush, so
        // after a bad one the next flush starts on a packet: drop the batch
        // and read on, as before SSS-311. Online, the place in the stream
        // is lost, so the analyzer stops and the app leaves the server.
        analyzer.unreadablePolicy = localSession != nil ? .dropBatch : .stopReading
        // A binary distress call goes into the list as text, which
        // UniverseEvents then rewords (SSS-349), never as raw bytes.
        analyzer.expandsDistressCalls = true
        self.analyzer = analyzer
    }

    // Send login credentials to server
    func sendLogin() {
        // Training and Skirmish run on the built-in server: the player's
        // name with no password, or guest when there is none (SSS-307).
        let login: OnlineLogin = localSession != nil
            ? OnlineLoginPlanner.localLogin(name: loginInformationController.playerName)
            : loginInformationController.login(for: connectedServerHostname ?? "")
        currentLogin = login
        let cpLogin: Data
        switch login {
        case .named(let name, let password):
            cpLogin = MakePacket.cpLogin(name: name, password: password, login: NetrekUserInfo.neutral)
        case .guest:
            cpLogin = MakePacket.cpLogin(name: "guest", password: "", login: "")
        }

        if let localSession {
            localSession.send(content: cpLogin)
        } else if let reader = reader {
            DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 0.2) {
                reader.send(content: cpLogin)
            }
        } else {
            GameLogger.debug("ERROR: ServerConnectionManager.sendLogin: no reader", category: .connection)
            gameStateManager?.newGameState(.noServerSelected)
        }
    }

    // Send socket and feature packets when connection is established
    func sendSocketAndFeatures() {
        if let localSession {
            // For local mode, send socket and features directly
            let cpSocket = MakePacket.cpSocket()
            localSession.send(content: cpSocket)
            for feature in clientFeatures {
                let cpFeature: Data
                if feature == "SP_GENERIC_32" {
                    cpFeature = MakePacket.cpFeatures(feature: feature, arg1: 2)
                } else {
                    cpFeature = MakePacket.cpFeatures(feature: feature)
                }
                localSession.send(content: cpFeature)
            }
            return
        }

        guard let reader = reader else {
            GameLogger.debug("ERROR: sendSocketAndFeatures: no reader", category: .connection)
            return
        }
        let cpSocket = MakePacket.cpSocket()
        DispatchQueue.global(qos: .background).async {
            reader.send(content: cpSocket)
        }
        for feature in clientFeatures {
            let cpFeature: Data
            if feature == "SP_GENERIC_32" {
                cpFeature = MakePacket.cpFeatures(feature: feature, arg1: 2)
            } else {
                cpFeature = MakePacket.cpFeatures(feature: feature)
            }
            DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 0.1) {
                self.reader?.send(content: cpFeature)
            }
        }
    }

    /// Leaves an online server the app can no longer play on, and keeps the
    /// reason for the server list (SSS-311). Missions and Skirmish never
    /// get here: their server is in the app. Nor does a game already left.
    func lose(_ reason: LostServer, detail: String) {
        guard let gameStateManager, !gameStateManager.isLocalGame,
              gameStateManager.gameState != .noServerSelected else {
            GameLogger.debug("Not leaving for \(reason): no online game (\(detail))", category: .connection)
            return
        }
        GameLogger.error("Leaving \(connectedServerHostname ?? "the server"): \(reason.message) \(detail)",
                         category: .connection)
        lostServer = reason
        // Leaving clears the message board, so keep what the server said
        // just before, a ghostbust or shutdown warning for example.
        lostServerLastWords = LostServer.lastWords(analyzer?.lastServerNotice, now: Date())
        gameStateManager.pendingGameScreen = .playOnline
        gameStateManager.newGameState(.noServerSelected)
    }

    private func clearLostServer() {
        lostServer = nil
        lostServerLastWords = nil
    }

    /// Pause or resume the in-process training server. No-op for non-local
    /// connections — multiplayer pause is intentionally unsupported.
    func setLocalServerPaused(_ paused: Bool) {
        localSession?.setPaused(paused)
    }

    // Reset and close connection
    func resetConnection() {
        GameLogger.debug("ServerConnectionManager.resetConnection", category: .connection)

        if let state = gameStateManager?.gameState {
            if state == .gameActive || state == .serverConnected ||
               state == .serverSlotFound || state == .loginAccepted {
                // Only an online server hears the goodbye. The built-in
                // server answers it with "Goodbye!", which reached the message
                // board after the board was cleared and stayed there into the
                // next mission; disconnect() below ends its game instead.
                if localSession == nil {
                    reader?.send(content: MakePacket.cpBye())
                }
            }
        }

        // From here on, anything this built-in server reports is old news,
        // apart from its disconnect, which finishes the leave (see bridgeChanged).
        bridgeCallbacks = nil
        if let session = localSession {
            session.disconnect()
            localSession = nil
        }

        // From here on, anything this reader reports is old news.
        readerCallbacks = nil
        reader?.resetConnection()
        reader = nil
    }

    // MARK: - The online reader's callbacks, on main

    private func isCurrent(_ callbacks: ReaderCallbacks, _ what: String) -> Bool {
        guard callbacks === readerCallbacks else {
            GameLogger.debug("Ignoring \(what) from a reader already closed", category: .connection)
            return false
        }
        return true
    }

    fileprivate func readerGotData(_ data: Data, from callbacks: ReaderCallbacks) {
        guard isCurrent(callbacks, "\(data.count) bytes") else { return }
        analyzer?.analyze(incomingData: data)
    }

    /// The reader stopped: the server closed the connection, a receive
    /// failed, or the connection did (SSS-311). Before, none of these was
    /// noticed and the game froze.
    fileprivate func readerEnded(_ end: ConnectionEnd, from callbacks: ReaderCallbacks) {
        guard isCurrent(callbacks, "an end (\(end))") else { return }
        lose(LostServer(end), detail: "(\(end))")
    }

    fileprivate func readerChanged(connected: Bool, from callbacks: ReaderCallbacks) {
        guard isCurrent(callbacks, "connected \(connected)") else { return }
        connectionStateChanged(connected: connected)
    }

    // MARK: - The built-in server's callbacks, on main (SSS-246)

    fileprivate func bridgeGotData(_ data: Data, from callbacks: BridgeCallbacks) {
        guard callbacks === bridgeCallbacks else {
            GameLogger.debug("Ignoring \(data.count) bytes from a built-in game already left", category: .connection)
            return
        }
        analyzer?.analyze(incomingData: data)
    }

    /// A game's disconnect lands after resetConnection, and Retry waits for
    /// it, so an old game's end still finishes leaving that game. It ends
    /// nothing newer: once another game has started, or the game has been
    /// left already (which would send the player to the Play menu from the
    /// screen they left to), it is ignored.
    fileprivate func bridgeChanged(connected: Bool, from callbacks: BridgeCallbacks) {
        if callbacks !== bridgeCallbacks {
            guard !connected, bridgeCallbacks == nil, readerCallbacks == nil,
                  gameStateManager?.gameState != .noServerSelected else {
                GameLogger.debug("Ignoring connected \(connected) from a built-in game already left",
                                 category: .connection)
                return
            }
        }
        connectionStateChanged(connected: connected)
    }
}

// MARK: - Connection state, from the online reader and the built-in server

extension ServerConnectionManager {
    nonisolated func connectionStateChanged(connected: Bool) {
        Task { @MainActor in
            if connected {
                GameLogger.debug("ServerConnectionManager: connection ready", category: .connection)
                gameStateManager?.newGameState(.serverConnected)
            } else {
                GameLogger.debug("ServerConnectionManager: connection failed/cancelled", category: .connection)
                gameStateManager?.newGameState(.noServerSelected)
            }
        }
    }
}

// MARK: - NetworkSending Conformance

extension ServerConnectionManager: NetworkSending {
    func send(content: Data) {
        if let localSession {
            localSession.send(content: content)
        } else {
            reader?.send(content: content)
        }
    }
}

// MARK: - PacketAnalyzerDelegate Conformance

extension ServerConnectionManager: PacketAnalyzerDelegate {
    var gameState: GameState {
        return gameStateManager?.gameState ?? .noServerSelected
    }

    func newGameState(_ state: GameState) {
        // Every game starts from a new connection, never from a packet: one
        // read after leaving, from the game just left, must not put the
        // player back in it (SSS-246).
        guard gameState != .noServerSelected || state == .noServerSelected else {
            GameLogger.debug("Ignoring \(state.rawValue) from a packet read after leaving", category: .connection)
            return
        }
        // A refused named login: someone else has the name on this server
        // (SSS-286). Say so once, and play as guest there from now on.
        if OnlineLoginPlanner.isNameRefused(from: gameState, to: state, sent: currentLogin),
           case .named(let name, _) = currentLogin, let host = connectedServerHostname, localSession == nil {
            loginInformationController.markTaken(name, on: host)
            namePrompt = NamePrompt(reason: .nameTaken(name: name), host: host)
        }
        gameStateManager?.newGameState(state)
    }

    func triggerReceive() {
        if localSession != nil {
            return // local mode: data arrives via flush callbacks, not pull-based
        }
        reader?.receive()
    }

    func updateTeamEligibility(mask: UInt8) {
        gameStateManager?.updateTeamEligibility(mask: mask)
    }

    func outfitRefused() {
        gameStateManager?.outfitRefused()
    }

    /// The analyzer lost its place in the stream and stopped reading
    /// (SSS-311). The log names the type, the offset and the first bytes.
    func packetStreamUnreadable(_ packet: UnreadablePacket) {
        lose(.unreadableData(packetType: packet.packetType), detail: packet.description)
    }
}
