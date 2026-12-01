//
//  OnScreenControllerHost.swift
//  ParallaxiPad
//
//  The on-screen controller (SSS-215): Apple's GCVirtualController with two
//  sticks and four buttons, run hidden. OnScreenControlsView draws the
//  controls and passes each touch here as a stick position or a button
//  value. To the app it is an ordinary game controller, so
//  GameControllerManager's macOS/iPad mapping drives it unchanged: left
//  stick steers, right stick aims, A torpedo, B laser, X shields, Y cloak.
//  It is taken away whenever a real controller is connected.
//

import GameController
import UIKit

@MainActor
final class OnScreenControllerHost {
    static let shared = OnScreenControllerHost()

    private var controller: GCVirtualController?

    /// Show or hide the controller; safe to call repeatedly.
    func update(show: Bool) {
        if show {
            guard controller == nil else { return }
            connect()
        } else if let shown = controller {
            // The manager forgets it when the disconnect notification comes:
            // clearing it here first made that notification look like a
            // real controller leaving ("Game controller disconnected").
            controller = nil
            shown.disconnect()
        }
    }

    /// A stick moved, -1...1 on each axis with up positive.
    func setPosition(_ position: CGPoint, stick: String) {
        controller?.setPosition(position, forDirectionPadElement: stick)
    }

    func setPressed(_ pressed: Bool, button: String) {
        controller?.setValue(pressed ? 1 : 0, forButtonElement: button)
    }

    private func connect() {
        let configuration = GCVirtualController.Configuration()
        configuration.elements = [
            GCInputLeftThumbstick, GCInputRightThumbstick,
            GCInputButtonA, GCInputButtonB, GCInputButtonX, GCInputButtonY,
        ]
        // GameController's own drawing can't be coloured, sized or placed;
        // OnScreenControlsView draws the controls instead.
        configuration.isHidden = true
        let virtual = GCVirtualController(configuration: configuration)
        controller = virtual
        let manager = GameControllerManager.shared
        virtual.connect { error in
            Task { @MainActor in
                if let error {
                    GameLogger.debug("On-screen controller failed to connect: \(error)", category: .gameState)
                    if self.controller === virtual { self.controller = nil }
                    return
                }
                // It may have been hidden again while connecting.
                guard self.controller === virtual else {
                    virtual.disconnect()
                    return
                }
                manager.setOnScreenController(virtual.controller)
            }
        }
    }
}
