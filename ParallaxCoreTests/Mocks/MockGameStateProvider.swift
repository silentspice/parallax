//
//  MockGameStateProvider.swift
//  NetrekTests
//
//  Mock implementation of GameStateProviding for unit tests
//

import Foundation
import Combine
import NetrekProtocol
@testable import Parallax

/// Mock game state provider for testing
class MockGameStateProvider: GameStateProviding, ObservableObject {

    // MARK: - GameStateProviding

    @Published var gameState: GameState
    @Published var inTrainingMission: Bool
    @Published var isPaused = false

    // MARK: - Initialization

    init(gameState: GameState = .noServerSelected, inTrainingMission: Bool = false) {
        self.gameState = gameState
        self.inTrainingMission = inTrainingMission
    }

    // MARK: - Test Helpers

    /// Transition to a new game state
    func transition(to newState: GameState) {
        gameState = newState
    }

    /// Simulate full connection sequence
    func simulateConnection() {
        gameState = .serverSelected
        gameState = .serverConnected
        gameState = .serverSlotFound
        gameState = .loginAccepted
        gameState = .gameActive
    }

    /// Reset to initial state
    func reset() {
        gameState = .noServerSelected
    }
}
