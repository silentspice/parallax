//
//  ConnectControllerView.swift
//  ParallaxTVOS
//
//  Overlay shown when no MFI game controller is connected during gameplay.
//  It keeps a way out (SSS-239): with the controller gone, the Siri Remote
//  works this screen, and Menu or the button pauses the mission.
//

import SwiftUI

struct ConnectControllerView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @Environment(\.keymapController) var keymapController

    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(0.85)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "gamecontroller.fill")
                    .font(.system(size: 80))
                    .foregroundColor(.white)

                Text("Connect a Game Controller")
                    .font(.largeTitle)
                    .foregroundColor(.white)

                Text("Flying needs an Xbox, PlayStation or MFi controller. The Siri Remote works in the menus only.")
                    .font(.title3)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 60)

                Text("The controller will be detected automatically when connected.")
                    .font(.callout)
                    .foregroundColor(.gray)

                Button(gameStateManager.inTrainingMission ? "Pause" : "Leave Game", action: menu)
                    .focused($focused)
                    .padding(.top, 12)
            }
        }
        .onAppear { focused = true }
        .onExitCommand(perform: menu)
    }

    /// What Menu does on a controller: pause a mission, leave an online game.
    private func menu() {
        if gameStateManager.inTrainingMission {
            NotificationCenter.default.post(name: .pauseMenuRequested, object: nil)
        } else {
            keymapController?.execute(Command.quitGame, location: nil)
        }
    }
}

/// Holds back a button that starts a mission until a game controller is
/// connected, with a note saying why (SSS-239). The Siri Remote can't fly.
struct NeedsGameController: ViewModifier {
    @ObservedObject private var controllers = GameControllerManager.shared

    private var canFly: Bool {
        FlightControls.current.canFly(controllerConnected: controllers.isControllerConnected)
    }

    func body(content: Content) -> some View {
        VStack(spacing: 8) {
            content
                .disabled(!canFly)
            if !canFly {
                Label(FlightControls.connectToFly, systemImage: "gamecontroller")
                    .font(.subheadline)
                    .foregroundColor(.yellow)
            }
        }
    }
}

extension View {
    func needsGameController() -> some View {
        modifier(NeedsGameController())
    }
}
