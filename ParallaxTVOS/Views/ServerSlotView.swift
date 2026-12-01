//
//  ServerSlotView.swift
//  ParallaxTVOS
//

import SwiftUI

struct ServerSlotView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager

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
            Text("Server \(connectionManager.connectedServerHostname ?? "unknown") Slot Found")
            Text(OnlineLogin.loggingIn(connectionManager.currentLogin))
            Spacer()
        }
    }
}
