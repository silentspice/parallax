//
//  TacticalView.swift
//  ParallaxiPad
//
//  Created by Darrell Root on 6/7/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import MetalKit
import NetrekProtocol

struct TacticalView: View, TacticalOffset {

    @Environment(\.keymapController) var keymapController

    #if os(macOS)
    let minHeight: CGFloat? = 500
    #elseif os(iOS)
    let minHeight: CGFloat? = nil
    #endif

    //@EnvironmentObject var universe: Universe
    @ObservedObject var serverUpdate = Universe.universe.serverUpdate

    var universe: Universe
    var me: Player
    @ObservedObject var help: Help
    /// Steer, or aim a command picked from the More menu (SSS-216).
    var tapMode: Binding<MapTapMode> = .constant(.steer)
    @State var lastLaser = Date()
    @State var nextCommand = ""
    @Environment(\.horizontalSizeClass) var hSizeClass
    @Environment(\.verticalSizeClass) var vSizeClass

    /// The pinch kept between gestures; 1 is the size-based zoom (SSS-325).
    @State private var pinch: CGFloat = 1

    var bigText: Font {
        guard let vSizeClass = vSizeClass else {
            return Font.headline
        }
        switch vSizeClass {
        case .regular:
            return .title
        case .compact:
            return .headline
        }
    }
    var regularText: Font {
        guard let vSizeClass = vSizeClass else {
            return Font.body
        }
        switch vSizeClass {

        case .regular:
            return .headline
        case .compact:
            return Font.body
        }
    }


    //@ObservedObject var preferencesController: PreferencesController
    @State var pt: CGPoint = CGPoint() {
        didSet {
            debugPrint("point \(pt)")
        }
    }
    var fakeTorpedo = Torpedo(torpedoId: 999)
    var fakeLaser = Laser(laserId: 999)
    var fakePlasma = Plasma(plasmaId: 999)

    func visualHeight(viewWidth: CGFloat, viewHeight: CGFloat) -> CGFloat {
        return self.universe.visualWidth * (viewHeight / viewWidth)
    }

    //@ObservedObject var players: [Player] = universe.players.values
    var body: some View {
        return GeometryReader { geo in

            return ZStack {
                // Metal-based rendering for all tactical entities
                MetalTacticalView(
                    universe: self.universe,
                    me: self.me
                )

                // Dim what a public server leaves out (#80).
                ServerViewBoxOverlay(visualWidth: self.universe.visualWidth)
                // Info on a planet or ship (SSS-292).
                MapInfoOverlay(map: .tactical(visualWidth: self.universe.visualWidth))

                // Strategic overlays — planets off-screen shown on perimeter
                ForEach(self.universe.planets, id: \.planetId) { planet in
                    IosPlanetStrategicView(planet: planet, me: self.me, universe: self.universe, screenWidth: geo.size.width, screenHeight: geo.size.height)
                        .offset(x: IosPlanetStrategicView.xPos(me: self.me, planet: planet, size: geo.size), y: IosPlanetStrategicView.yPos(me: self.me, planet: planet, size: geo.size))
                }

                // Strategic overlays — players off-screen shown on perimeter
                ForEach(self.universe.alivePlayers, id: \.playerId) { player in
                    IosPlayerStrategicView(player: player, me: self.me, universe: self.universe, screenWidth: geo.size.width, screenHeight: geo.size.height)
                        .offset(x: IosPlayerStrategicView.xPos(me: self.me, player: player, size: geo.size), y: IosPlayerStrategicView.yPos(me: self.me, player: player, size: geo.size))
                }

                // Help text overlay
                HelpView(help: self.help)

                // The last message is drawn by TacticalHudView, under the
                // tutorial prompt, so the two never overlap (SSS-241).

                // Next command display
                Text(self.nextCommand)
                    .offset(y: -geo.size.height / 4)
                    .font(self.bigText)
                    .foregroundColor(Color.red)

                // Touch input overlay
                Rectangle().opacity(0.01)
                .gesture(MagnificationGesture()
                    .onChanged { value in
                        self.applyZoom(size: geo.size, pinch: self.pinch * value.magnitude)
                    }
                    .onEnded { value in
                        self.pinch = TacticalZoom.clampedPinch(self.pinch * value.magnitude, for: geo.size)
                        self.applyZoom(size: geo.size, pinch: self.pinch)
                    }
            )
                    .gesture(DragGesture(minimumDistance: 0.0, coordinateSpace: .local)
                        /*.onChanged { gesture in
                            if abs(gesture.translation.width) < 20 && abs(gesture.translation.height) < 20 {
                               {
                         self.nextCommand = "Fire Torpedo"
                            } else {
                                let dragMagnitude = sqrt(gesture.translation.width * gesture.translation.width + gesture.translation.height * gesture.translation.height)
                                let screenMagnitude = (geo.size.width + geo.size.height) / 4
                                let requestedSpeed = min(Int(13 * dragMagnitude / screenMagnitude),12)
                                self.nextCommand = "Speed \(requestedSpeed)"
                            }
                    }*/
                        .onEnded { gesture in
                            self.nextCommand = ""
                            // Where the finger lifted, not predictedEndLocation:
                            // that adds the finger's momentum and moves the target.
                            let endLocation = gesture.location
                            // A tap steers; weapons are on the on-screen
                            // controller. After Tractor, Pressor, Lock or
                            // Plasma in the More menu, the tap aims that once.
                            if case .target(let command) = self.tapMode.wrappedValue {
                                self.tapMode.wrappedValue = .steer
                                self.keymapController?.execute(command, location: self.netrekLocation(eventLocation: endLocation, size: geo.size))
                            } else {
                                self.mouseDown(control: .rightMouse, eventLocation: endLocation, size: geo.size)
                            }
                            /*if abs(gesture.translation.width) < geo.size.width / 20 && abs(gesture.translation.height) < geo.size.height / 20 {
                                self.mouseDown(control: .leftMouse, eventLocation: startLocation, size: geo.size)
                            } else {
                                // treat as drag
                                self.mouseDown(control: .rightMouse, eventLocation: endLocation, size: geo.size)
                                let dragMagnitude = sqrt(gesture.translation.width * gesture.translation.width + gesture.translation.height * gesture.translation.height)
                                let screenMagnitude = (geo.size.width + geo.size.height) / 4
                                let requestedSpeed = min(Int(13 * dragMagnitude / screenMagnitude),12)
                                
                                debugPrint("dragMagnitude \(dragMagnitude) screenMagnitude \(screenMagnitude) requested speed \(requestedSpeed)")
                                guard requestedSpeed >= 0 && requestedSpeed < 13 else {
                                    debugPrint("invalid requested speed \(requestedSpeed)")
                                    return
                                }
                                self.appDelegate.keymapController.setSpeed(requestedSpeed)
                            }*/
                        }
                )

            }
            // Larger views zoom in, so ships are drawn bigger (SSS-325).
            .onAppear { self.applyZoom(size: geo.size, pinch: self.pinch) }
            .onChange(of: geo.size) { size in self.applyZoom(size: size, pinch: self.pinch) }
        }
        .frame(minWidth: 500, idealWidth: 800, maxWidth: nil, minHeight: minHeight, idealHeight: 800, maxHeight: nil, alignment: .center)
        .border(me.alertCondition.color)
        /*.gesture(DragGesture(minimumDistance: 0.0)
         .onChanged { tap in
         let location = tap.location
         debugPrint("tap location \(location)")
         }
         )*/
    }
    
    /// Taps and drawing both read `universe.visualWidth`, so they agree.
    func applyZoom(size: CGSize, pinch: CGFloat) {
        let width = TacticalZoom.visualWidth(for: size, pinch: pinch)
        if self.universe.visualWidth != width {
            self.universe.visualWidth = width
        }
    }

    func netrekLocation(eventLocation: CGPoint, size: CGSize) -> CGPoint {
        let me = universe.players[universe.me]
        return worldLocation(ofTapAt: eventLocation, viewSize: size,
                             myPositionX: me.positionX, myPositionY: me.positionY,
                             visualWidth: universe.visualWidth)
    }
    func mouseDown(control: Control, eventLocation: CGPoint, size: CGSize) {
        let location = netrekLocation(eventLocation: eventLocation, size: size)
        self.keymapController?.execute(control,location: location)
    }
    
    /*func mouseDown(control: Control, eventLocation: NSPoint, size: CGSize) {
     let meX = universe.players[universe.me].positionX
     let meY = universe.players[universe.me].positionY
     let diffX = Int(eventLocation.x) - (Int(size.width) / 2)
     let diffY = Int(eventLocation.y) - (Int(size.height) / 2)
     let deltaX = NetrekMath.displayDistance * diffX / Int(size.width)
     let deltaY = NetrekMath.displayDistance * diffY / Int(size.height)
     let finalX = meX + deltaX
     let finalY = meY - deltaY
     let location = CGPoint(x: finalX, y: finalY)
     self.keymapController?.execute(control,location: location)
     }*/
    
    /*func keyDown(with event: NSEvent, location: CGPoint) {
     debugPrint("TacticalScene.keyDown characters \(String(describing: event.characters))")
     guard let keymap = appDelegate.keymapController else {
     debugPrint("TacticalScene.keyDown unable to find keymapController")
     return
     }
     
     switch event.characters?.first {
     case "0":
     keymap.execute(.zeroKey, location: location)
     case "1":
     keymap.execute(.oneKey, location: location)
     case "2":
     keymap.execute(.twoKey, location: location)
     case "3":
     keymap.execute(.threeKey, location: location)
     case "4":
     keymap.execute(.fourKey, location: location)
     case "5":
     keymap.execute(.fiveKey, location: location)
     case "6":
     keymap.execute(.sixKey, location: location)
     case "7":
     keymap.execute(.sevenKey, location: location)
     case "8":
     keymap.execute(.eightKey, location: location)
     case "9":
     keymap.execute(.nineKey, location: location)
     case ")":
     keymap.execute(.rightParenKey, location: location)
     case "!": keymap.execute(.exclamationMarkKey, location: location)
     case "@": keymap.execute(.atKey, location: location)
     case "%": keymap.execute(.percentKey,location: location)
     case "#": keymap.execute(.poundKey,location: location)
     case "<":
     keymap.execute(.lessThanKey,location: location)
     case ">":
     keymap.execute(.greaterThanKey,location: location)
     case "]":
     keymap.execute(.rightBracketKey,location: location)
     case "[":
     keymap.execute(.leftBracketKey, location: location)
     case "{":
     keymap.execute(.leftCurly, location: location)
     case "}":
     keymap.execute(.rightCurly, location: location)
     case "_":
     keymap.execute(.underscore, location: location)
     case "^":
     keymap.execute(.carrot, location: location)
     case "$":
     keymap.execute(.dollar, location: location)
     case ";":
     keymap.execute(.semicolon, location: location)
     case "a":
     keymap.execute(.aKey, location: location)
     case "b":
     keymap.execute(.bKey, location: location)
     case "c":
     keymap.execute(.cKey, location: location)
     case "d":
     keymap.execute(.dKey, location: location)
     case "e":
     keymap.execute(.eKey, location: location)
     case "f":
     keymap.execute(.fKey, location: location)
     case "g":
     keymap.execute(.gKey, location: location)
     case "h":
     keymap.execute(.hKey, location: location)
     case "i":
     keymap.execute(.iKey, location: location)
     case "j":
     keymap.execute(.jKey, location: location)
     case "k":
     keymap.execute(.kKey, location: location)
     case "l":
     keymap.execute(.lKey, location: location)
     case "m":
     keymap.execute(.mKey, location: location)
     case "n":
     keymap.execute(.nKey, location: location)
     case "o":
     keymap.execute(.oKey, location: location)
     case "p":
     keymap.execute(.pKey, location: location)
     case "q":
     keymap.execute(.qKey, location: location)
     case "r":
     keymap.execute(.rKey, location: location)
     case "s":
     keymap.execute(.sKey, location: location)
     case "t":
     keymap.execute(.tKey, location: location)
     case "u":
     keymap.execute(.uKey, location: location)
     case "v":
     keymap.execute(.vKey, location: location)
     case "w":
     keymap.execute(.wKey, location: location)
     case "x":
     keymap.execute(.xKey, location: location)
     case "y":
     keymap.execute(.yKey, location: location)
     case "z":
     keymap.execute(.zKey, location: location)
     case "A":
     keymap.execute(.AKey, location: location)
     case "B":
     keymap.execute(.BKey, location: location)
     case "C":
     keymap.execute(.CKey, location: location)
     case "D":
     keymap.execute(.DKey, location: location)
     case "E":
     keymap.execute(.EKey, location: location)
     case "F":
     keymap.execute(.FKey, location: location)
     case "G":
     keymap.execute(.GKey, location: location)
     case "H":
     keymap.execute(.HKey, location: location)
     case "I":
     keymap.execute(.IKey, location: location)
     case "J":
     keymap.execute(.JKey, location: location)
     case "K":
     keymap.execute(.KKey, location: location)
     case "L":
     keymap.execute(.LKey, location: location)
     case "M":
     keymap.execute(.MKey, location: location)
     case "N":
     keymap.execute(.NKey, location: location)
     case "O":
     keymap.execute(.OKey, location: location)
     case "P":
     keymap.execute(.PKey, location: location)
     case "Q":
     keymap.execute(.QKey, location: location)
     case "R":
     keymap.execute(.RKey, location: location)
     case "S":
     keymap.execute(.SKey, location: location)
     case "T":
     keymap.execute(.TKey, location: location)
     case "U":
     keymap.execute(.UKey, location: location)
     case "V":
     keymap.execute(.VKey, location: location)
     case "W":
     keymap.execute(.WKey, location: location)
     case "X":
     keymap.execute(.XKey, location: location)
     case "Y":
     keymap.execute(.YKey, location: location)
     case "Z":
     keymap.execute(.ZKey, location: location)
     case "*":
     keymap.execute(.asteriskKey, location: location)
     case " ":
     keymap.execute(.spacebarKey, location: location)
     default:
     debugPrint("TacticalScene.TacticalView.keyDown unknown key \(String(describing: event.characters))")
     }
     }*/
    
}
//.offset(x: CGFloat(Int.random(in: -200 ..< 200)), y: CGFloat(Int.random(in: -200 ..< 200)))

/*struct TacticalView_Previews: PreviewProvider {
 static var previews: some View {
 TacticalView()
 }
 }*/
