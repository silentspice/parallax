//
//  PlaySheetView.swift
//  Parallax
//
//  The macOS entry screen (SSS-192). macOS has no screen stack, so the Play
//  menu is an overlay card on the game window, shown by ParallaxApp whenever
//  WindowManager.showsPlayMenu is true. It routes on gameScreen itself, so
//  Tutorial, Play Online and Missions stay inside one card.
//

import SwiftUI
import NetrekProtocol

struct PlaySheetView: View {
    @EnvironmentObject var gameStateManager: GameStateManager

    var body: some View {
        Group {
            switch gameStateManager.gameScreen {
            case .controls:
                ControlsView()
            case .playOnline:
                PlayOnlineView()
            case .missionSelect:
                MissionSelectView()
            case .skirmishSetup:
                SkirmishSetupView()
            case .ships:
                ShipsGuideView()
            case .howToPlay:
                HowToPlayView()
            case .credits:
                CreditsView()
            default:
                PlayMenuView()
            }
        }
    }
}

/// The public server list from the metaserver, with manual entry as the fallback.
struct PlayOnlineView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager

    @State private var manualHostname = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Button(action: { gameStateManager.gameScreen = .noServerSelected }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Text("Play Online")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Spacer()
                Text("Back").opacity(0)
            }

            Text(PlayMenuItem.playOnline.subtitle(in: [], about: nil))
                .foregroundColor(.secondary)

            LostServerLine()

            if let metaServer = connectionManager.metaServer, !metaServer.servers.isEmpty {
                ServerList(metaServer: metaServer)
            } else {
                Text("Looking for servers…")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack {
                Text("We recommend \"Bronco\" servers for new Netrek players")
                    .font(.callout)
                    .foregroundColor(.secondary)
                Spacer()
                PlayingAsLine()
            }

            HStack {
                TextField("Or type a server's hostname or IP address", text: $manualHostname)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(connectManually)
                Button("Connect", action: connectManually)
                    .disabled(manualHostname.isEmpty)
                Button("Refresh") { connectionManager.refreshMetaserver() }
            }
        }
        .padding()
    }

    private func connectManually() {
        let hostname = manualHostname.trimmingCharacters(in: .whitespaces).lowercased()
        guard !hostname.isEmpty else { return }
        connectionManager.playOnline(hostname: hostname)
    }
}

private struct ServerList: View {
    @ObservedObject var metaServer: MetaServer
    @EnvironmentObject var connectionManager: ServerConnectionManager

    var body: some View {
        List(metaServer.servers.keys.sorted(), id: \.self) { hostname in
            Button {
                connectionManager.playOnline(hostname: hostname)
            } label: {
                HStack {
                    Text(hostname)
                    if metaServer.servers[hostname]?.isLocal == true {
                        Text("(Local)")
                            .foregroundColor(.orange)
                            .font(.caption)
                    }
                    Spacer()
                    Text(metaServer.servers[hostname]?.type.description ?? "Unknown")
                        .foregroundColor(.secondary)
                    Text("\(metaServer.servers[hostname]?.players ?? 0) players")
                        .foregroundColor(.secondary)
                        .frame(width: 90, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
        }
    }
}
