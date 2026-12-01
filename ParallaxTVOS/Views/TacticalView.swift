//
//  TacticalView.swift
//  ParallaxTVOS
//
//  Tactical game view for tvOS — Canvas-based rendering with strategic overlays
//

import SwiftUI
import MetalKit
import NetrekProtocol

struct TacticalView: View {

    @EnvironmentObject var universe: Universe

    var me: Player
    @ObservedObject var help: Help

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Metal-based rendering for all tactical entities
                MetalTacticalView(
                    universe: universe,
                    me: me
                )

                // Dim what a public server leaves out (#80).
                ServerViewBoxOverlay(visualWidth: universe.visualWidth)
                // Info on a planet or ship (SSS-292).
                MapInfoOverlay(map: .tactical(visualWidth: universe.visualWidth))

                // Strategic overlays — planets off-screen shown on perimeter
                ForEach(universe.planets, id: \.planetId) { planet in
                    IosPlanetStrategicView(planet: planet, me: me, universe: universe, screenWidth: geo.size.width, screenHeight: geo.size.height)
                        .offset(x: IosPlanetStrategicView.xPos(me: me, planet: planet, size: geo.size), y: IosPlanetStrategicView.yPos(me: me, planet: planet, size: geo.size))
                }

                // Strategic overlays — players off-screen shown on perimeter
                ForEach(universe.alivePlayers, id: \.playerId) { player in
                    IosPlayerStrategicView(player: player, me: me, universe: universe, screenWidth: geo.size.width, screenHeight: geo.size.height)
                        .offset(x: IosPlayerStrategicView.xPos(me: me, player: player, size: geo.size), y: IosPlayerStrategicView.yPos(me: me, player: player, size: geo.size))
                }

                // Help text overlay
                HelpView(help: help)

                // The last message is drawn by ContentView, above the
                // tutorial prompt.
            }
            // The scale comes from the view's size, as on iPad (SSS-325).
            .onAppear { applyZoom(size: geo.size) }
            .onChange(of: geo.size) { size in applyZoom(size: size) }
        }
        .border(me.alertCondition.color)
    }

    private func applyZoom(size: CGSize) {
        let width = TacticalZoom.visualWidth(for: size)
        if universe.visualWidth != width {
            universe.visualWidth = width
        }
    }
}
