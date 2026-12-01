//
//  StrategicView.swift
//  Parallax
//
//  Created by Darrell Root on 5/9/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import NetrekProtocol

struct StrategicView: View {
    @Environment(\.keymapController) var keymapController
    
    var universe = Universe.universe
    @ObservedObject var updateCounter = Universe.universe.seconds
    
    var body: some View {
        return GeometryReader { geo in
            ZStack {
                Rectangle().colorInvert()
                // Planets with markers, names that never overlap (SSS-313).
                GalacticMapCanvas(universe: self.universe, tick: self.updateCounter.count)
                // Info on a planet or ship (SSS-292).
                MapInfoOverlay(map: .galactic)
                Rectangle().opacity(0.01).pointingMouse { event, location in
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
            }//ZStack
        }//Body
        .frame(minWidth: 500, idealWidth: 800, maxWidth: nil, minHeight: 500, idealHeight: 800, maxHeight: nil, alignment: .center)
        
    }
    func netrekLocation(eventLocation: NSPoint, size: CGSize) -> CGPoint {
        let netrekX = CGFloat(NetrekMath.galacticSize) * eventLocation.x / size.width
        let netrekY = CGFloat(NetrekMath.galacticSize) -  (CGFloat(NetrekMath.galacticSize) * eventLocation.y / size.height)
        return CGPoint(x: netrekX, y: netrekY)
    }
    func mouseDown(control: Control, eventLocation: NSPoint, size: CGSize) {
        let location = netrekLocation(eventLocation: eventLocation, size: size)
        self.keymapController?.execute(control,location: location)
    }
    func keyDown(with event: NSEvent, location: CGPoint) {
        debugPrint("StrategicScene.keyDown characters \(String(describing: event.characters))")
        guard let keymap = keymapController else {
            debugPrint("StrategicScene.keyDown unable to find keymapController")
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

/// The galactic map's planets and ships, drawn in one pass so that names
/// can be laid out around each other (`GalacticMapLayout`).
struct GalacticMapCanvas: View {
    let universe: Universe
    /// Changes once a second, so the map redraws as ships move.
    let tick: Int
    /// Planets don't move, so their names are laid out once per map size.
    @State private var planetCache = GalacticMapLayout.PlanetLabelCache()

    /// Inside the coloured border the map is framed with (10 points).
    private static let borderInset: CGFloat = 12
    private static let font = Font.system(size: 13)

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size).insetBy(dx: Self.borderInset, dy: Self.borderInset)
            guard bounds.width > 0, bounds.height > 0,
                  let me = universe.players[safe: universe.me] else { return }

            var planetTexts: [GraphicsContext.ResolvedText] = []
            var planetLabels: [GalacticMapLayout.Label] = []
            var markers: [(rect: CGRect, color: Color, seen: Bool)] = []
            for planet in universe.planets.prefix(universe.maxPlanets) {
                let seen = planet.isSeen(by: me.team)
                let color = seen ? NetrekMath.color(team: planet.owner) : Color.gray
                let weight: Font.Weight = seen && planet.armies > 4 ? .heavy : .regular
                let text = context.resolve(Text(planet.shortName).font(Self.font.weight(weight)).foregroundColor(color))
                let anchor = MapInfoCard.galacticPoint(x: planet.positionX, y: planet.positionY, viewSize: size)
                planetTexts.append(text)
                planetLabels.append(.init(anchor: anchor, size: text.measure(in: size)))
                markers.append((GalacticMapLayout.markerRect(at: anchor), color, seen))
            }
            let planetRects = planetCache.rects(for: planetLabels, in: bounds)

            var ships: [(text: GraphicsContext.ResolvedText, dot: CGRect, color: Color)] = []
            var shipLabels: [GalacticMapLayout.Label] = []
            for player in universe.players.prefix(universe.maxPlayers)
            where MapInfoCard.shipIsInPlay(status: player.slotStatus, x: player.positionX, y: player.positionY) {
                let color = player.cloak ? Color.gray : NetrekMath.color(team: player.team)
                let text = context.resolve(Text(Self.shipText(player)).font(Self.font).foregroundColor(color))
                let anchor = MapInfoCard.galacticPoint(x: player.positionX, y: player.positionY, viewSize: size)
                ships.append((text, GalacticMapLayout.shipDotRect(at: anchor), color))
                shipLabels.append(.init(anchor: anchor, size: text.measure(in: size)))
            }
            let shipRects = GalacticMapLayout.placeShipLabels(shipLabels, avoiding: planetRects + markers.map(\.rect),
                                                              in: bounds)

            for marker in markers {
                let circle = Path(ellipseIn: marker.rect)
                if marker.seen {
                    context.fill(circle, with: .color(marker.color))
                } else {
                    context.stroke(circle, with: .color(marker.color), lineWidth: 1)
                }
            }
            for (text, rect) in zip(planetTexts, planetRects) {
                context.draw(text, in: rect)
            }
            for (ship, rect) in zip(ships, shipRects) {
                context.fill(Path(ellipseIn: ship.dot), with: .color(ship.color))
                context.draw(ship.text, in: rect)
            }
        }
        .allowsHitTesting(false)
    }

    /// Team letter and slot, as classic clients show ships; "??" when cloaked.
    private static func shipText(_ player: Player) -> String {
        player.cloak ? "??" : NetrekMath.slotLabel(team: player.team, slot: player.playerId)
    }
}

/*struct StrategicView_Previews: PreviewProvider {
 static var previews: some View {
 StrategicView()
 }
 }*/
