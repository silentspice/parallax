//
//  GameCenterManager.swift
//  Parallax
//
//  Wraps GameKit for authentication, achievements, leaderboards,
//  Access Point visibility, and dashboard presentation.
//

import Foundation
import GameKit
import NetrekProtocol

#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor
class GameCenterManager: NSObject, ObservableObject, GKGameCenterControllerDelegate {
    static let shared = GameCenterManager()

    @Published var isAuthenticated = false
    @Published var localPlayerName: String?

    private override init() {
        super.init()
    }

    // MARK: - Authentication

    func authenticate() {
        #if DEBUG
        // Screenshots: -skipGameCenter keeps the sign-in sheet off a
        // simulator that has no Game Center account.
        if ProcessInfo.processInfo.arguments.contains("-skipGameCenter") { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            Task { @MainActor in
                guard let self = self else { return }

                if let error = error {
                    GameLogger.debug("Game Center auth failed: \(error.localizedDescription)", category: .gameState)
                    self.isAuthenticated = false
                    return
                }

                #if os(macOS)
                if let vc = viewController {
                    NSApp.keyWindow?.contentViewController?.presentAsSheet(vc)
                    return
                }
                #else
                if let vc = viewController {
                    self.topViewController()?.present(vc, animated: true)
                    return
                }
                #endif

                if GKLocalPlayer.local.isAuthenticated {
                    self.isAuthenticated = true
                    self.localPlayerName = GKLocalPlayer.local.displayName
                    GameLogger.debug("Game Center authenticated: \(GKLocalPlayer.local.displayName)", category: .gameState)
                }
            }
        }
    }

    // MARK: - Achievements

    func reportAchievement(id: String, percentComplete: Double) {
        guard isAuthenticated else { return }

        let achievement = GKAchievement(identifier: id)
        achievement.percentComplete = percentComplete
        achievement.showsCompletionBanner = true

        GKAchievement.report([achievement]) { error in
            if let error = error {
                GameLogger.debug("Achievement report failed: \(error.localizedDescription)", category: .gameState)
            }
        }
    }

    // MARK: - Leaderboards

    func submitScore(_ score: Int, leaderboardID: String) {
        guard isAuthenticated else { return }

        GKLeaderboard.submitScore(score, context: 0, player: GKLocalPlayer.local,
                                  leaderboardIDs: [leaderboardID]) { error in
            if let error = error {
                GameLogger.debug("Leaderboard submit failed: \(error.localizedDescription)", category: .gameState)
            }
        }
    }

    // MARK: - Access Point

    // The bubble draws above every window, so it hides during a game and
    // while a sheet is up (SSS-287). AccessPointRule decides; this keeps
    // the two inputs and applies the answer.
    private var accessPointGameState: GameState = .noServerSelected
    private var accessPointScreen: GameScreen = .noServerSelected
    private var windowSheetShowing = false
    private var dashboardShowing = false

    func configureAccessPoint() {
        GKAccessPoint.shared.location = .bottomLeading
        GKAccessPoint.shared.showHighlights = true
        applyAccessPoint()
    }

    /// The game moved to a new state.
    func accessPointGameStateChanged(_ gameState: GameState) {
        accessPointGameState = gameState
        applyAccessPoint()
    }

    /// The app moved to a new screen (Apple TV shows the bubble on the
    /// Play menu only, SSS-367).
    func accessPointScreenChanged(_ screen: GameScreen) {
        guard screen != accessPointScreen else { return }
        accessPointScreen = screen
        applyAccessPoint()
    }

    /// A sheet opened or closed in the game window (the Mac's sheets).
    func accessPointSheetChanged(showing: Bool) {
        windowSheetShowing = showing
        applyAccessPoint()
    }

    private func applyAccessPoint() {
        GKAccessPoint.shared.isActive = AccessPointRule.isVisible(
            gameState: accessPointGameState,
            screen: accessPointScreen,
            sheetShowing: windowSheetShowing || dashboardShowing,
            playMenuOnly: AccessPointRule.playMenuOnly)
    }

    // MARK: - Dashboard

    func showDashboard() {
        guard isAuthenticated else { return }
        dashboardShowing = true
        applyAccessPoint()

        let vc = GKGameCenterViewController(state: .default)
        vc.gameCenterDelegate = self

        #if os(macOS)
        NSApp.keyWindow?.contentViewController?.presentAsSheet(vc)
        #else
        topViewController()?.present(vc, animated: true)
        #endif
    }

    nonisolated func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) {
        Task { @MainActor in
            dashboardShowing = false
            applyAccessPoint()
            #if os(macOS)
            gameCenterViewController.dismiss(nil)
            #else
            gameCenterViewController.dismiss(animated: true)
            #endif
        }
    }

    // MARK: - Helpers

    #if !os(macOS)
    private func topViewController() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first,
              let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
        else { return nil }

        var top = root
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
    #endif
}
