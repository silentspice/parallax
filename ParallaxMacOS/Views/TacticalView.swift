//
//  TacticalView.swift
//  Parallax
//
//  Created by Darrell Root on 5/5/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import MetalKit
import NetrekProtocol


struct TacticalView: View, TacticalOffset {

    @Environment(\.keymapController) var keymapController

    //@EnvironmentObject var universe: Universe
    var universe = Universe.universe
    @ObservedObject var serverUpdate = Universe.universe.serverUpdate
    @ObservedObject var help: Help
    @ObservedObject var preferencesController: PreferencesController
    // Hides the tip behind the mission sheets (SSS-326).
    @EnvironmentObject var gameStateManager: GameStateManager

    /*@State var pt: CGPoint = CGPoint() {
        didSet {
            debugPrint("point \(pt)")
        }
    }*/
    var fakeTorpedo = Torpedo(torpedoId: 999)
    var fakeLaser = Laser(laserId: 999)
    var fakePlasma = Plasma(plasmaId: 999)

    //@ObservedObject var players: [Player] = universe.players.values
    var body: some View {
        return GeometryReader { geo in
            ZStack {
                // Metal-based rendering for all tactical entities
                MetalTacticalView(
                    universe: self.universe,
                    me: self.universe.players[self.universe.me]
                )

                // Dim what a public server leaves out (#80).
                ServerViewBoxOverlay(visualWidth: self.universe.visualWidth)
                // Info on a planet or ship (SSS-292).
                MapInfoOverlay(map: .tactical(visualWidth: self.universe.visualWidth))

                // Help text overlay
                if gameStateManager.gameScreen.showsGameWindowTip {
                    HelpView(help: self.help, preferencesController: self.preferencesController)
                }

                // Mouse and keyboard input overlay
                Rectangle().opacity(0.01).pointingMouse(takesKeysAfterChat: true) { event, location in
                    debugPrint("event \(event) location \(location)")
                    let option = event.modifierFlags.contains(.option)
                    let control = event.modifierFlags.contains(.control)
                    switch event.type {
                    case .leftMouseDown:
                        self.mouseDown(control: Control.forMouseDown(.left, option: option, control: control),
                                       eventLocation: location, size: geo.size)
                    case .rightMouseDown:
                        self.mouseDown(control: Control.forMouseDown(.right, option: option, control: control),
                                       eventLocation: location, size: geo.size)
                    case .otherMouseDown:
                        self.mouseDown(control: Control.forMouseDown(.other, option: option, control: control),
                                       eventLocation: location, size: geo.size)
                    case .leftMouseDragged:
                        if let dragged = Control.forMouseDrag(.left, option: option) {
                            self.mouseDown(control: dragged, eventLocation: location, size: geo.size)
                        }
                    case .rightMouseDragged:
                        if let dragged = Control.forMouseDrag(.right, option: option) {
                            self.mouseDown(control: dragged, eventLocation: location, size: geo.size)
                        }
                    case .keyDown:
                        // Keys aim at the pointer, so convert it like a click
                        self.keyDown(with: event, location: self.netrekLocation(eventLocation: location, size: geo.size))
                    default:
                        break
                    }
                }

                
            }
        }.frame(minWidth: 500, idealWidth: 800, maxWidth: nil, minHeight: 500, idealHeight: 800, maxHeight: nil, alignment: .center)
            /*.gesture(DragGesture(minimumDistance: 0.0)
                .onChanged { tap in
                    let location = tap.location
                    debugPrint("tap location \(location)")
                }
            )*/
    }
    func netrekLocation(eventLocation: NSPoint, size: CGSize) -> CGPoint {
        let me = universe.players[universe.me]
        return worldLocation(ofTapAt: eventLocation, viewSize: size,
                             myPositionX: me.positionX, myPositionY: me.positionY,
                             visualWidth: universe.visualWidth)
    }
    func mouseDown(control: Control, eventLocation: NSPoint, size: CGSize) {
        let location = netrekLocation(eventLocation: eventLocation, size: size)
        self.keymapController?.execute(control,location: location)
    }
    
    func keyDown(with event: NSEvent, location: CGPoint) {
        debugPrint("TacticalScene.keyDown characters \(String(describing: event.characters))")
        guard let keymap = keymapController else {
            debugPrint("TacticalScene.keyDown unable to find keymapController")
            return
        }
       
        // Every key goes through the keymap, so Preferences can change it.
        // Control keys send distress calls (SSS-348).
        guard let control = Control.forKeyPress(characters: event.characters,
                                                ignoringModifiers: event.charactersIgnoringModifiers,
                                                control: event.modifierFlags.contains(.control)) else {
            debugPrint("\(String(describing: event.characters)) has no command")
            return
        }
        keymap.execute(control, location: location)
    }

}
//.offset(x: CGFloat(Int.random(in: -200 ..< 200)), y: CGFloat(Int.random(in: -200 ..< 200)))

/*struct TacticalView_Previews: PreviewProvider {
    static var previews: some View {
        TacticalView()
    }
}*/
