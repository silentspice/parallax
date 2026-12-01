//
//  PauseOverlayView.swift
//  Parallax
//
//  Pause menu shown over a game on every platform. A training mission or
//  skirmish pauses: Resume / Restart / Exit. Online the server keeps
//  playing, so it offers Resume / Leave Game and says so.
//
//  Online it also opens Players and Chat (SSS-285), to mute or report a
//  player, in place of the buttons.
//
//  Opened by Menu on Apple TV, Escape or Command-P on the Mac, and the
//  Pause button on iPad. While it is open KeymapController ignores every
//  key, click, tap and stick, so nothing underneath flies the ship.
//

import SwiftUI

struct PauseOverlayView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog

    /// Players and Chat shows in the card in place of the menu.
    @State private var showsPlayers = false

    #if os(tvOS)
    @FocusState private var focused: Field?

    enum Field { case resume, players, restart, exit }
    #endif

    private var isOnline: Bool { !gameStateManager.inTrainingMission }

    var body: some View {
        ZStack {
            dimmedBackground

            Group {
                if showsPlayers && isOnline {
                    PlayersAndChatView { closePlayers() }
                } else {
                    menu
                }
            }
            .padding(48)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
        #if os(tvOS)
        .onAppear { focused = .resume }
        .onExitCommand { resume() }
        #endif
    }

    private var menu: some View {
        VStack(spacing: 24) {
            Text(isOnline ? "Menu" : "Paused")
                .font(.largeTitle)
                .fontWeight(.bold)

            if isOnline {
                Text("The game keeps running while this menu is open.")
                    .font(.title3)
                    .foregroundColor(.secondary)
            } else if let title = catalog.activeMission?.title {
                Text(title)
                    .font(.title3)
                    .foregroundColor(.secondary)
            }

            buttons
                .padding(.top, 8)

            #if os(tvOS)
            Text("Press the back button to resume")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
            #elseif os(macOS)
            Text("Press Escape to resume")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
            #endif
        }
    }

    @ViewBuilder
    private var dimmedBackground: some View {
        #if os(tvOS)
        Color.black.opacity(0.7).ignoresSafeArea()
        #else
        // Clicks and taps outside the menu stay here, off the map.
        Color.black
            .opacity(0.7)
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { }
        #endif
    }

    #if os(tvOS)
    private var buttons: some View {
        VStack(spacing: 16) {
            Button("Resume") { resume() }
                .focused($focused, equals: .resume)
            if isOnline {
                Button("Players and Chat") { showsPlayers = true }
                    .focused($focused, equals: .players)
                Button("Leave Game") { leaveOnlineGame() }
                    .focused($focused, equals: .exit)
            } else {
                // A Skirmish has no start to go back to: leaving returns to its setup.
                if !catalog.isSkirmish {
                    Button("Restart Mission") { restart() }
                        .focused($focused, equals: .restart)
                }
                Button(catalog.isSkirmish ? "Leave Skirmish" : "Exit to Missions") { exitToMissions() }
                    .focused($focused, equals: .exit)
            }
        }
    }
    #else
    private var buttons: some View {
        VStack(spacing: 12) {
            // Escape, or a hardware keyboard's Escape on iPad, resumes.
            Button { resume() } label: { menuLabel("Resume") }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            if isOnline {
                Button { showsPlayers = true } label: { menuLabel("Players and Chat") }
                    .buttonStyle(.bordered)
                Button(role: .destructive) { leaveOnlineGame() } label: { menuLabel("Leave Game") }
                    .buttonStyle(.bordered)
            } else {
                // A Skirmish has no start to go back to: leaving returns to its setup.
                if !catalog.isSkirmish {
                    Button { restart() } label: { menuLabel("Restart Mission") }
                        .buttonStyle(.bordered)
                }
                Button { exitToMissions() } label: { menuLabel(catalog.isSkirmish ? "Leave Skirmish" : "Exit to Missions") }
                    .buttonStyle(.bordered)
            }
        }
        .controlSize(.large)
    }

    private func menuLabel(_ title: String) -> some View {
        Text(title)
            .frame(minWidth: 220)
    }
    #endif

    private func closePlayers() {
        showsPlayers = false
        #if os(tvOS)
        focused = .players
        #endif
    }

    private func resume() {
        withAnimation(.easeIn(duration: 0.2)) {
            gameStateManager.closePauseMenu()
        }
    }

    /// The classic quit, as Menu on Apple TV used to send. It only goes
    /// while a ship is in play; over a death the menu just leaves the server.
    private func leaveOnlineGame() {
        gameStateManager.closePauseMenu()
        if gameStateManager.gameState == .gameActive {
            GameControllerManager.shared.leaveOnlineGame()
        } else {
            gameStateManager.disconnect()
        }
    }

    private func restart() {
        withAnimation(.easeIn(duration: 0.2)) {
            gameStateManager.closePauseMenu()
        }
        catalog.returnToMissionBriefing()
    }

    private func exitToMissions() {
        withAnimation(.easeIn(duration: 0.2)) {
            gameStateManager.closePauseMenu()
        }
        catalog.returnToMissionSelect()
    }
}
