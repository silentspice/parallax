//
//  ServerConnectedView.swift
//  ParallaxTVOS
//

import SwiftUI
import NetrekProtocol

struct ServerConnectedView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var universe: Universe

    var body: some View {
        VStack {
            Button {
                gameStateManager.newGameState(.noServerSelected)
            } label: {
                HStack {
                    Image(systemName: "chevron.left")
                    Text("Disconnect From Server")
                }
            }
            .padding()

            Spacer()
            Text("Server \(connectionManager.connectedServerHostname ?? "unknown") Connected")
            Text("Wait Queue \(universe.waitQueue)")
            Spacer()
        }
    }
}
