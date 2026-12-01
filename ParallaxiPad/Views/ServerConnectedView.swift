//
//  ServerConnectedView.swift
//  ParallaxiPad
//
//  Created by Darrell Root on 6/11/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import NetrekProtocol

struct ServerConnectedView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var universe: Universe

    var body: some View {
        VStack {
            HStack {
                HStack {
                    Image(systemName: "chevron.left")
                    Text("Disconnect From Server")
                }.onTapGesture {
                    self.gameStateManager.newGameState(.noServerSelected)
                }
                Spacer()
            }//HStack
            Spacer()
            Text("Server \(connectionManager.connectedServerHostname ?? "unknown") Connected")
            Text("Wait Queue \(universe.waitQueue)")
            Spacer()
        }//VStack
    }//var body
}

/*struct ServerConnectedView_Previews: PreviewProvider {
    static var previews: some View {
        ServerConnectedView()
    }
}*/
