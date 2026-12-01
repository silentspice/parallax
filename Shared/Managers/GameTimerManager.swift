//
//  GameTimerManager.swift
//  Netrek2
//
//  Manages the 20Hz game update loop
//

import Foundation
import SwiftUI
import Combine
import NetrekProtocol

@MainActor
class GameTimerManager: ObservableObject {
    private var timer: Timer?
    private var timerCount = 0
    /// How long the online server has been quiet (SSS-311).
    private var packetSilence = PacketSilence()
    private let timerInterval: TimeInterval

    // Dependencies
    weak var gameStateManager: GameStateManager?
    weak var connectionManager: ServerConnectionManager?
    /// Runs at the end of each tick; the apps hand it the keymap's ship
    /// check, which leaves after Shift-Q's self destruct (SSS-386).
    var onTick: (() -> Void)?

    init(updateRate: Int = UPDATE_RATE) {
        self.timerInterval = 1.0 / Double(updateRate)
    }

    // Start the game timer
    func startTimer() {
        guard timer == nil else {
            GameLogger.debug("GameTimerManager: Timer already running", category: .performance)
            return
        }

        GameLogger.debug("GameTimerManager: Starting timer at \(1.0 / timerInterval)Hz", category: .performance)

        timer = Timer(
            timeInterval: timerInterval,
            target: self,
            selector: #selector(timerFired),
            userInfo: nil,
            repeats: true
        )
        timer?.tolerance = timerInterval / 10.0

        if let timer = timer {
            RunLoop.current.add(timer, forMode: .common)
        }
    }

    // Stop the game timer
    func stopTimer() {
        timer?.invalidate()
        timer = nil
        timerCount = 0
        GameLogger.debug("GameTimerManager: Timer stopped", category: .performance)
    }

    // Timer callback - runs at 20Hz
    @objc private func timerFired() {
        timerCount += 1

        // Update Universe seconds once per second
        if timerCount.isMultiple(of: Int(UPDATE_RATE)) {
            Universe.universe.seconds.increment()
        }

        checkServerSilence()
        onTick?()

        // Red alert, entering a ship and self destruct sounds (SSS-360).
        // Torpedo and plasma hits too.
        if let gameStateManager {
            let active = gameStateManager.gameState == .gameActive
            let universe = Universe.universe
            GameSounds.shared.tick(GameSounds.state(universe: universe, gameActive: active))
            GameSounds.shared.hits(torpedoes: GameSounds.torpedoDetonations(universe: universe, gameActive: active),
                                   plasmas: GameSounds.plasmaDetonations(universe: universe, gameActive: active))
        }

        // Send periodic updates in gameActive state
        if let state = gameStateManager?.gameState {
            switch state {
            case .gameActive:
                // Send cpUpdate every 100 ticks to prevent ghostbust
                let universe = Universe.universe
                let selfDestructing = universe.players.indices.contains(universe.me)
                    && universe.players[universe.me].selfDestruct
                if Self.sendsKeepAlive(tick: timerCount, selfDestructing: selfDestructing) {
                    let cpUpdates = MakePacket.cpUpdates()
                    connectionManager?.send(content: cpUpdates)
                }
            default:
                break
            }
        }
    }

    /// Whether this tick sends the CP_UPDATES keepalive. Never while my ship
    /// is self destructing: a vanilla server cancels the countdown on any
    /// packet but a ping reply (socket.c), which undid Shift-Q (SSS-386).
    nonisolated static func sendsKeepAlive(tick: Int, selfDestructing: Bool) -> Bool {
        tick % 100 == 0 && !selfDestructing
    }

    /// Ten seconds of ticks with no packets in an online game means the
    /// server is gone, whatever the connection says: leave and say so
    /// (SSS-311). Ticks, not time, so App Nap can't trip it.
    private func checkServerSilence() {
        guard let gameStateManager else { return }
        let state = gameStateManager.gameState
        let isLocal = gameStateManager.isLocalGame
        let quiet = packetSilence.quietTicks(count: Universe.universe.serverUpdate.count,
                                             watching: state == .gameActive && !isLocal)
        if ServerWatchdog.hasLostContact(quietTicks: quiet, isLocalGame: isLocal, gameState: state) {
            connectionManager?.lose(.silence, detail: "no packets for \(quiet) timer ticks")
        }
    }
}
