//
//  TacticalHudView.swift
//  ParallaxTVOS
//
//  Simplified HUD for tvOS — no keyboard, controller-focused
//  Sidebar removed: all commands mapped to game controller
//

import SwiftUI
import NetrekProtocol

struct TacticalHudView: View {
    @Environment(\.keymapController) var keymapController
    @Environment(\.messagesController) var messagesController
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @EnvironmentObject var gameStateManager: GameStateManager

    @ObservedObject var serverUpdate = Universe.universe.serverUpdate
    @ObservedObject var universe: Universe
    @ObservedObject var me: Player
    @ObservedObject var help: Help

    @ObservedObject var controllerManager = GameControllerManager.shared

    /// Screenshots of the game screen in a simulator with no controller:
    /// launch with -hideConnectControllerPrompt.
    private static let hidesConnectPrompt: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-hideConnectControllerPrompt")
        #else
        return false
        #endif
    }()

    var body: some View {
        ZStack {
            TacticalView(me: universe.players[universe.me], help: help)
                // The objective marker (SSS-240), clear of the status boxes
                // and objective box along the top. It keeps to the safe area.
                .overlay { ObjectiveMarkerOverlay(insets: EdgeInsets(top: 110, leading: 20, bottom: 20, trailing: 20)) }
                // Space runs to the screen edges, so no system backdrop
                // shows around the game; the HUD stays in the safe area
                // (SSS-367).
                .ignoresSafeArea()

            // Non-focusable status HUD overlay, with the small galactic
            // map under the right-hand panel (SSS-268). The map's outline
            // is the whole tactical view, safe area included.
            GeometryReader { geo in
                StatusOverlay(me: me, universe: universe, tacticalSize: CGSize(
                    width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                    height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom))
            }

            // Radial quick menu overlay (Right Trigger)
            RadialMenuView()

            // Refit at the home planet (SSS-288); it takes focus.
            RefitPickerView()

            // Controller required overlay; the pause menu takes its place
            // while paused, so focus stays on Resume (SSS-239)
            if !controllerManager.isControllerConnected && !gameStateManager.isPaused && !Self.hidesConnectPrompt {
                ConnectControllerView()
            }
        }
    }
}

// MARK: - Status Overlay

struct StatusOverlay: View {
    @ObservedObject var me: Player
    let universe: Universe
    let tacticalSize: CGSize

    var body: some View {
        VStack {
            // Two panels, so neither corner is crowded: the ship's condition
            // on the left (where the speed and fuel box used to be), what it
            // is doing on the right (SSS-273).
            HStack(alignment: .top) {
                ShipStatusOverlay(me: me, section: .condition)
                Spacer()
                VStack(alignment: .trailing, spacing: 16) {
                    ShipStatusOverlay(me: me, section: .flight)
                    MiniMapTV(universe: universe, tacticalSize: tacticalSize)
                        .padding(.trailing, 12)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)

            // CLOAKED and REPAIRING are drawn by TacticalBottomStack, above
            // the last message (SSS-306).
            Spacer()
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Bottom stack

/// The bottom of the tactical screen, top to bottom: CLOAKED, REPAIRING,
/// the server's last message, then the tutorial prompt. One stack, so none
/// of them draw over another (SSS-241, SSS-306).
struct TacticalBottomStack: View {
    @ObservedObject var me: Player

    var body: some View {
        VStack(spacing: 12) {
            // A controller connecting mid-game says so for 3 s (SSS-366).
            ControllerToastView()
            // The last message that shows (not a muted player's, SSS-285),
            // fading 6 s after it arrives (SSS-366).
            FadingMessageLine { message, shows in
                ForEach(ShipStatusReadout.bottomLines(cloaked: me.cloak, repairing: me.repair,
                                                      message: shows ? message : ""), id: \.self) { line in
                    switch line {
                    case .cloaked:
                        Text("CLOAKED")
                            .font(.system(.title2, design: .monospaced))
                            .foregroundColor(.red)
                    case .repairing:
                        Text("REPAIRING")
                            .font(.system(.title2, design: .monospaced))
                            .foregroundColor(.yellow)
                    case .message(let text):
                        Text(text)
                            .font(.title3)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .allowsHitTesting(false)
            TutorialPromptOverlay()
        }
        .padding(.bottom, 24)
    }
}
