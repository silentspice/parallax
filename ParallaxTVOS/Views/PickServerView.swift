//
//  PickServerView.swift
//  ParallaxTVOS
//
//  tvOS-native server selection with focus-based navigation
//

import SwiftUI
import NetrekProtocol

struct PickServerView: View {
    @ObservedObject var metaServer: MetaServer
    @ObservedObject var universe: Universe

    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var body: some View {
        VStack(alignment: .leading) {
            Text("Parallax")
                .font(.largeTitle)
                .padding(.bottom, 4)

            Text("Play Online")
                .font(.title2)
            Text(PlayMenuItem.playOnline.subtitle(in: [], about: nil))
                .font(.callout)
                .foregroundColor(.secondary)
                .padding(.bottom, 8)
            LostServerLine()
                .padding(.bottom, 8)

            List {
                ForEach(metaServer.servers.keys.sorted(), id: \.self) { hostname in
                    Button {
                        debugPrint("server \(hostname) selected")
                        connectionManager.playOnline(hostname: hostname)
                    } label: {
                        HStack {
                            Text("\(hostname)\(metaServer.servers[hostname]?.isLocal == true ? " (Local)" : "")")
                            Spacer()
                            Text("\(metaServer.servers[hostname]?.type.description ?? "Unknown")")
                                .foregroundColor(.secondary)
                            Text("Players: \(metaServer.servers[hostname]?.players ?? 0)")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            Text("We recommend \"Bronco\" servers for new Netrek players")
                .font(.callout)
                .foregroundColor(.secondary)
                .padding(.top, 8)
            PlayingAsLine()
        }
        .padding()
        .onExitCommand {
            gameStateManager.gameScreen = .noServerSelected
        }
    }
}
