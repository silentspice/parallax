//
//  TutorialPromptOverlay.swift
//  Parallax
//
//  The tutorial's prompt over the game view (SSS-195): what
//  to do next and the controls for it, named for whatever the player is
//  holding. It looks at the ship several times a second and moves on when
//  the step is done.
//

import SwiftUI
import NetrekProtocol
import SinglePlayerAPI

struct TutorialPromptOverlay: View {
    @EnvironmentObject var catalog: MissionCatalog
    @Environment(\.keymapController) var keymapController
    @ObservedObject private var controllers = GameControllerManager.shared

    /// Held in @State so it survives the view being rebuilt. As a plain
    /// property each rebuild made a new timer: the iPad and tvOS HUDs rebuild
    /// on every server update (20 a second), so a 0.1 s timer never fired
    /// and the tutorial never moved on.
    @State private var tick = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var scheme: ControlScheme {
        ControlsGuide.scheme(platform: .current, controllerConnected: controllers.isPhysicalControllerConnected,
                             lastInputWasController: controllers.lastInputWasController)
    }

    private var keymap: [Control: Command] {
        keymapController?.keymap ?? [:]
    }

    var body: some View {
        Group {
            if let step = catalog.tutorial?.current {
                prompt(step)
                    .id(step.prompt)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: catalog.tutorial?.current?.prompt)
        .onReceive(tick) { _ in
            guard catalog.tutorial?.isFinished == false else { return }
            let scheme = scheme, keymap = keymap
            catalog.updateTutorial(ShipSnapshot.current()) {
                ControlsGuide.hint($0, scheme: scheme, keymap: keymap) != nil
            }
        }
    }

    private func prompt(_ step: TutorialStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if catalog.showsTutorialStepDone() {
                Label("Done", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundColor(.green)
            }
            Text(step.prompt)
                .font(.headline)
                .foregroundColor(.white)
            ForEach(ControlsGuide.hints(step.controls, scheme: scheme, keymap: keymap), id: \.self) { hint in
                HStack(spacing: 8) {
                    Text(hint.input)
                        .fontWeight(.semibold)
                        .foregroundColor(.yellow)
                    Text(hint.action)
                        .foregroundColor(.white.opacity(0.85))
                }
                .font(.subheadline)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        .allowsHitTesting(false)
    }
}

extension ShipSnapshot {
    /// The player's ship as the client's universe has it now.
    static func current(in universe: Universe = .universe) -> ShipSnapshot {
        guard let ship = universe.players[safe: universe.me] else { return ShipSnapshot() }
        let torpedoes = (universe.me * 8 ..< universe.me * 8 + 8).compactMap { universe.torpedoes[safe: $0] }
        let near = universe.planets.filter { planet in
            let dx = Double(planet.positionX - ship.positionX), dy = Double(planet.positionY - ship.positionY)
            return (dx * dx + dy * dy).squareRoot() <= Double(TutorialTrigger.nearDistance)
        }
        return ShipSnapshot(
            direction: ship.direction,
            speed: ship.speed,
            shieldsUp: ship.shieldsUp,
            orbiting: ship.orbit,
            planetLock: ship.planetLock,
            torpedoesInFlight: torpedoes.filter { $0.status == 1 }.count,
            phaserFiring: (universe.lasers[safe: universe.me]?.status ?? 0) != 0,
            nearPlanets: Set(near.map(\.name))
        )
    }
}
