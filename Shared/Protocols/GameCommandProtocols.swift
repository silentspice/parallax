//
//  GameCommandProtocols.swift
//  Netrek
//
//  Created for MVVM refactoring
//

import Foundation
import CoreGraphics
import SwiftUI
import NetrekProtocol

// NetworkSending and PacketAnalyzerDelegate live in the NetrekProtocol package.

// MARK: - GameCommandExecuting Protocol

/// Protocol for executing game commands
/// Used to abstract keyboard/mouse input handling
protocol GameCommandExecuting: AnyObject {
    /// Execute a control action (keyboard/mouse input)
    /// - Parameters:
    ///   - control: The control type to execute
    ///   - location: Optional game world location for positional commands
    func execute(_ control: Control, location: CGPoint?)
}

// MARK: - GameStateProviding Protocol

/// Protocol for providing game state information
/// Used to abstract the AppDelegate's game state management
protocol GameStateProviding: ObservableObject {
    var gameState: GameState { get }
    var inTrainingMission: Bool { get }
    /// The pause menu is open and takes the input.
    var isPaused: Bool { get }
    /// A mission or Skirmish on the built-in server (NetrekServerLib), not
    /// an online game.
    var isLocalGame: Bool { get }
}

extension GameStateProviding {
    var isPaused: Bool { false }
    var isLocalGame: Bool { inTrainingMission }
}
