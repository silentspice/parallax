//
//  GameScreen.swift
//  NetrekIPad
//
//  Created by Darrell Root on 6/10/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import Foundation
import NetrekProtocol

//Whenever gameState changes, gameScreen matches
//But we can manually change gameScreen to go to help or credits without changing gameState

enum GameScreen: String, CaseIterable {
    case noServerSelected
    case serverSelected
    case serverConnected
    case serverSlotFound
    case loginAccepted
    case gameActive
    case howToPlay
    case credits
    case preferences
    case missionSelect
    case missionBriefing
    case missionResults
    case playOnline   // the public server list, behind the Play menu
    case controls     // Tutorial: the controls, then the first tutorial mission
    case skirmishSetup // Skirmish: team, ship, enemies and difficulty
    case ships        // every ship class on a card (SSS-271)
}

// MARK: - Starting a mission (SSS-308)

extension GameScreen {
    /// True while a mission or Skirmish is starting on the built-in server,
    /// when the screen would otherwise be one of the online connection
    /// screens: server found, slot found ("Logging in as guest", Disconnect
    /// From Server) or team select ("Choose a name"). A mission goes through
    /// the same game states as an online game, so they flashed for about a
    /// second on every launch. The explosion after a death still shows the
    /// tactical screen.
    static func coversConnectionScreens(_ screen: GameScreen, slot: SlotStatus, localGame: Bool) -> Bool {
        guard localGame else { return false }
        switch screen {
        case .serverSelected, .serverConnected, .serverSlotFound:
            return true
        case .loginAccepted:
            return slot != .explode
        default:
            return false
        }
    }
}

// MARK: - The game window's tip (SSS-326)

extension GameScreen {
    /// Whether the game window shows its tip on this screen. On the Mac the
    /// Play menu steps aside for the mission briefing and results sheets,
    /// which uncovered the game window and its tip behind them. The tip is
    /// only hidden there, not cleared, so it is back when the sheet closes.
    var showsGameWindowTip: Bool {
        self != .missionBriefing && self != .missionResults
    }
}
