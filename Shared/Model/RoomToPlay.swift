//
//  RoomToPlay.swift
//  Parallax
//
//  Netrek can't be played in a compact-width window (SSS-219). The game is
//  offered only in regular width; compact width (an iPhone in portrait, a
//  small iPhone in landscape, iPad Slide Over or a narrow Split View) gets
//  the screens that work small: the server list, help, controls, credits.
//
//  Decided by size class alone, never by device: an iPhone Max in landscape
//  is regular width and can play.
//

import Foundation

enum RoomToPlay {
    /// What the app says wherever play is held back for lack of width.
    static let needMoreRoom = "Turn your device or widen the window to play."

    /// What it says over a game whose window became too narrow.
    static let widenToKeepPlaying = "Widen the window to keep playing."
    static let missionPaused = "The mission is paused."
    static let shipStillFlying = "Your ship is still in the game and can be attacked."
}

extension GameScreen {
    /// A game, or the steps of joining one, is on screen.
    var isInGame: Bool {
        switch self {
        case .serverSelected, .serverConnected, .serverSlotFound, .loginAccepted, .gameActive:
            return true
        case .noServerSelected, .howToPlay, .credits, .preferences, .missionSelect,
             .missionBriefing, .missionResults, .playOnline, .controls, .skirmishSetup, .ships:
            return false
        }
    }
}

extension PlayMenuItem {
    /// Whether the Play menu offers this item. Without room to play, the
    /// Tutorial still opens the Controls screen and Play Online still lists
    /// the servers, but nothing starts a game.
    func isAvailable(hasRoomToPlay: Bool) -> Bool {
        guard isAvailable else { return false }
        switch self {
        case .tutorial, .playOnline:
            return true
        case .missions, .skirmish:
            return hasRoomToPlay
        }
    }
}
