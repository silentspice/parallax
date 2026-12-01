//
//  PickServer.swift
//  ParallaxiPad
//
//  Created by Darrell Root on 6/6/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
//import Speech
import Combine
import NetrekProtocol

struct PickServerView: View {
    @ObservedObject var metaServer: MetaServer
    @ObservedObject var universe: Universe
    @Environment(\.horizontalSizeClass) var hSizeClass
    @Environment(\.verticalSizeClass) var vSizeClass

    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager

    @State var manualServer = "" // see serverBinding below

    private var hasRoomToPlay: Bool { hSizeClass != .compact }

    @State private var keyboardHeight: CGFloat = 0
    
    //@Environment(\.horizontalSizeClass) var hSizeClass
    //@Environment(\.verticalSizeClass) var vSizeClass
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
    var body: some View {
        
        let serverBinding = Binding<String> ( get: {
            self.manualServer
        }, set: {
            self.manualServer = $0.lowercased()
        })

        
        return VStack(alignment: .leading) {
            HStack {
                Button(action: { gameStateManager.gameScreen = .noServerSelected }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Text("Play Online").font(bigText)
                Spacer()
                // Balance the back button
                Text("Back").opacity(0)
            }
            Text(PlayMenuItem.playOnline.subtitle(in: [], about: nil)).font(regularText)
                .foregroundColor(.secondary)
            LostServerLine()
            List {
                ForEach(metaServer.servers.keys.sorted(), id: \.self) { hostname in
                    HStack {
                        Text("\(hostname)\(self.metaServer.servers[hostname]?.isLocal == true ? " (Local)" : "") \(self.metaServer.servers[hostname]?.type.description ?? "Unknown") players \(self.metaServer.servers[hostname]?.players ?? 0)")
                                .onTapGesture {
                                    guard self.hasRoomToPlay else { return }
                                    debugPrint("server \(hostname) selected")
                                    self.connectionManager.playOnline(hostname: hostname)
                        }
                        Spacer()
                    }
                    .padding(8)
                }
            }.font(bigText)
            .refreshable {
                metaServer.update()
                metaServer.refreshLocalDiscovery()
            }

            Spacer()
            Text("We recommend \"Bronco\" servers for new Netrek players")
                .font(regularText)
            PlayingAsLine()
            Spacer()
            if !hasRoomToPlay {
                // Browse only: see who's playing, join from a wider window (SSS-219)
                Label(RoomToPlay.needMoreRoom, systemImage: "rectangle.landscape.rotate")
                    .font(regularText)
                    .foregroundColor(.yellow)
            } else {
            HStack {
                Text("Manually Enter Server Hostname or IP Address")
                TextField("servername", text: serverBinding)
                Button("Connect to Manual Server") {
                    self.connectionManager.playOnline(hostname: self.manualServer)
                }
            }.font(regularText)
            }
            /* speech commands did not work, may try again
            Button("Enable Speech Commands") {
                SFSpeechRecognizer.requestAuthorization { authStatus in
                    switch authStatus {
                    case .authorized:
                        self.appDelegate.enableSpeech()
                    case .restricted:
                        debugPrint("speech restricted")
                        break
                    case .notDetermined:
                        debugPrint("speech not determined")
                        break
                    case .denied:
                        debugPrint("speech denied")
                        break
                    }
                }
            }*/
            
        }// main Vstack
            .padding([.leading,.top,.trailing])
            .padding(.bottom, keyboardHeight)
            .onReceive(Publishers.keyboardHeight) {
                self.keyboardHeight = $0
        }
    }//var body
}

/*struct PickServer_Previews: PreviewProvider {
    static var previews: some View {
        PickServerView()
    }
}*/
