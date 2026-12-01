//
//  WindowManager.swift
//  Netrek2
//
//  Manages window and modal presentation state for macOS
//

import SwiftUI
import NetrekProtocol

/// Manages presentation state for modal sheets and windows.
/// Used by NetrekApp to show/hide preferences, login, statistics, and manual server modals.
/// Published properties are bound to .sheet() modifiers in NetrekApp.
@MainActor
class WindowManager: ObservableObject {
    /// Controls visibility of the Preferences sheet
    @Published var showingPreferences = false

    /// Controls visibility of the Login Information sheet
    @Published var showingLogin = false

    /// Controls visibility of the Player Statistics sheet
    @Published var showingStatistics = false

    /// Controls visibility of the Mission Briefing sheet
    @Published var showingMissionBriefing = false

    /// Controls visibility of the Mission Results sheet
    @Published var showingMissionResults = false

    /// True while any sheet other than the Play menu is up.
    var otherSheetShowing: Bool {
        showingPreferences || showingLogin || showingStatistics
            || showingMissionBriefing || showingMissionResults
    }

    /// The Play menu is the macOS entry screen (SSS-192): an overlay on the
    /// game window whenever no game or connection is under way. It hosts the
    /// menu, Controls, Play Online, the mission list, Ships and Credits, and steps
    /// aside for any sheet. (An overlay, not a sheet: a window with a sheet will not
    /// close, and SwiftUI then cancels Quit.)
    nonisolated static func showsPlayMenu(gameState: GameState, gameScreen: GameScreen, otherSheetShowing: Bool) -> Bool {
        guard gameState == .noServerSelected, !otherSheetShowing else { return false }
        return [.noServerSelected, .controls, .playOnline, .missionSelect, .skirmishSetup, .ships, .howToPlay, .credits]
            .contains(gameScreen)
    }
}
