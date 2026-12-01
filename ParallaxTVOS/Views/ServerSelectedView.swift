//
//  ServerSelectedView.swift
//  ParallaxTVOS
//

import SwiftUI

struct ServerSelectedView: View {
    @EnvironmentObject var gameStateManager: GameStateManager

    var server: String

    var body: some View {
        VStack {
            Button {
                gameStateManager.newGameState(.noServerSelected)
            } label: {
                HStack {
                    Image(systemName: "chevron.left")
                    Text("Abort Connection")
                }
            }
            .padding()

            Spacer()
            Text("Server \(server) Selected")
            Text("Attempting to connect")
            Spacer()
        }.font(.title)
    }
}
