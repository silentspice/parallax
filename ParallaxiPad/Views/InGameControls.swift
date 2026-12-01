//
//  InGameControls.swift
//  ParallaxiPad
//
//  The iPad's in-game commands around the on-screen controller (SSS-216):
//  Leave, Pause and More at the top left of the map, and a tray of planet actions
//  along the bottom that shows only what would work right now. These
//  replace the old left column of ten text buttons.
//

import SwiftUI

// MARK: - Leave, Pause and More

struct InGameCommandBar: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @Environment(\.keymapController) var keymapController
    @Environment(\.messagesController) var messagesController
    @Binding var tapMode: MapTapMode

    @State private var confirmingLeave = false
    @State private var confirmingSelfDestruct = false

    var body: some View {
        HStack(spacing: 10) {
            // The way out of a game: a mission or Skirmish ends, a server
            // game disconnects.
            Button { askToLeave() } label: {
                Label("Leave", systemImage: "xmark")
            }
            .buttonStyle(InGameButtonStyle(tint: .red))
            .confirmationDialog(gameStateManager.inTrainingMission ? "Leave this game?" : "Leave this server?",
                                isPresented: $confirmingLeave, titleVisibility: .visible) {
                Button("Leave", role: .destructive) { gameStateManager.disconnect() }
            }
            .onChange(of: confirmingLeave) { _, asking in
                // Staying: the mission carries on, unless something else holds it.
                if !asking, gameStateManager.inTrainingMission, !gameStateManager.isPaused,
                   connectionManager.hasRoomToPlay {
                    connectionManager.setLocalServerPaused(false)
                }
            }

            // The pause menu (SSS-245): a mission or Skirmish waits; online
            // it offers Resume or Leave Game while the game keeps running.
            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    gameStateManager.openPauseMenu()
                }
            } label: {
                Label("Pause", systemImage: "pause.fill")
            }
            .buttonStyle(InGameButtonStyle())

            Menu {
                Button { run(.repair) } label: { Label("Repair", systemImage: "wrench.and.screwdriver") }
                Section {
                    Button { tapMode = .target(.tractorBeam) } label: { Label("Tractor Beam", systemImage: "arrow.down.right.and.arrow.up.left") }
                    Button { tapMode = .target(.pressorBeam) } label: { Label("Pressor Beam", systemImage: "arrow.up.left.and.arrow.down.right") }
                    Button { run(.tractorPressorOff) } label: { Label("Beams Off", systemImage: "xmark.circle") }
                    Button { tapMode = .target(.lockDestination) } label: { Label("Lock On", systemImage: "scope") }
                }
                Section {
                    Button { tapMode = .target(.firePlasma) } label: { Label("Fire Plasma", systemImage: "sun.max") }
                    Button { run(.detEnemy) } label: { Label("Detonate Enemy Torpedoes", systemImage: "burst") }
                    Button { run(.detOwn) } label: { Label("Detonate Your Torpedoes", systemImage: "circle.dotted") }
                    Button { run(.dockingPermission) } label: { Label("Allow Docking", systemImage: "dock.arrow.down.rectangle") }
                }
                Section {
                    Button { messagesController?.sendMayday() } label: { Label("Send MAYDAY", systemImage: "exclamationmark.bubble") }
                    Button { messagesController?.sendEscort() } label: { Label("Ask for Escort", systemImage: "person.2") }
                }
                Section {
                    Button(role: .destructive) { confirmingSelfDestruct = true } label: {
                        Label("Self Destruct", systemImage: "bolt.horizontal.circle")
                    }
                }
            } label: {
                Label("More", systemImage: "ellipsis")
                    .modifier(InGamePill())
            }
            .confirmationDialog("Self destruct?", isPresented: $confirmingSelfDestruct, titleVisibility: .visible) {
                Button("Self Destruct", role: .destructive) { run(.quitGame) }
            } message: {
                Text("Your ship blows up and damages anything close to it.")
            }
        }
    }

    /// A mission waits while the player decides whether to leave it.
    private func askToLeave() {
        if gameStateManager.inTrainingMission {
            connectionManager.setLocalServerPaused(true)
        }
        confirmingLeave = true
    }

    private func run(_ command: Command) {
        keymapController?.execute(command, location: nil)
    }
}

// MARK: - Planet actions

/// Orbit near a planet; Beam Up, Beam Down or Bomb in orbit.
struct PlanetActionTray: View {
    @Environment(\.keymapController) var keymapController
    @State private var context = PlanetContext()

    /// In @State so it survives the HUD rebuilding on every server update;
    /// a plain property would be a new timer each time and never fire.
    @State private var tick = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        let actions = PlanetActions.available(context)
        HStack(spacing: 10) {
            ForEach(actions, id: \.self) { action in
                Button {
                    keymapController?.execute(action.command, location: nil)
                } label: {
                    Label(action.title, systemImage: action.systemImage)
                }
                .buttonStyle(InGameButtonStyle(tint: .yellow, isOn: PlanetActions.isOn(action, in: context)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: actions)
        .onReceive(tick) { _ in
            let now = PlanetContext.current()
            if now != context { context = now }
        }
    }
}

// MARK: - Waiting for a target

/// "Tap a ship to tractor", with Cancel, while the map waits for a tap.
struct TargetPromptBanner: View {
    @Binding var tapMode: MapTapMode

    var body: some View {
        if let prompt = tapMode.prompt {
            HStack(spacing: 12) {
                Image(systemName: "hand.tap")
                Text(prompt)
                    .fontWeight(.semibold)
                Button("Cancel") { tapMode = .steer }
                    .buttonStyle(InGameButtonStyle())
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.75), in: Capsule())
            .overlay(Capsule().stroke(Color.yellow.opacity(0.6)))
        }
    }
}

// MARK: - Style

/// A rounded pill on dark glass, readable over the star field.
struct InGameButtonStyle: ButtonStyle {
    var tint: Color = .white
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(InGamePill(tint: tint, isOn: isOn, pressed: configuration.isPressed))
    }
}

struct InGamePill: ViewModifier {
    var tint: Color = .white
    var isOn = false
    var pressed = false

    func body(content: Content) -> some View {
        content
            .font(.headline)
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(isOn ? tint.opacity(0.35) : Color.black.opacity(pressed ? 0.9 : 0.65), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(tint == .white ? 0.3 : 0.7)))
            .contentShape(Capsule())
    }
}
