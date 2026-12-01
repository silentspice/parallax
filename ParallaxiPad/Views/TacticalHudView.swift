//
//  TacticalHudView.swift
//  ParallaxiPad
//
//  Created by Darrell Root on 6/9/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import NetrekProtocol

struct TacticalHudView: View {
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @EnvironmentObject var gameStateManager: GameStateManager

    //@EnvironmentObject var universe: Universe
    @ObservedObject var serverUpdate = Universe.universe.serverUpdate
    @ObservedObject var universe: Universe
    @ObservedObject var me: Player
    @ObservedObject var help: Help
    
    @ObservedObject var controllerManager = GameControllerManager.shared
    @State var newMessage: String = ""
    @State var sendToAll = true
    @State var showKeyboard = false
    @State private var tapMode: MapTapMode = .steer
    /// The tactical map's size, for the small map's outline (SSS-268).
    @State private var tacticalSize: CGSize = .zero
    
    @Environment(\.horizontalSizeClass) var hSizeClass
    @Environment(\.verticalSizeClass) var vSizeClass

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
    
    // Short labels where the screen is short (phones in landscape)
    var SendToAll: String {
        vSizeClass == .compact ? "All" : "Send To All"
    }
    var SendToMyTeam: String {
        vSizeClass == .compact ? "Team" : "Send To My Team"
    }
    var Speed: String {
        vSizeClass == .compact ? "S" : "Speed"
    }
    var Fuel: String {
        vSizeClass == .compact ? "F" : "Fuel"
    }



    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("\(self.Speed) \(self.me.speed) \(self.Fuel) \(self.me.fuel)")
                    .font(.system(.body, design: .monospaced))
                    .fixedSize()
                if !gameStateManager.showsChatSendControls {
                    Spacer()
                } else if controllerManager.isControllerConnected && !showKeyboard {
                    Button(action: { showKeyboard = true }) {
                        Text("Message")
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.2))
                            .cornerRadius(4)
                    }
                    Spacer()
                } else {
                    TextField("New Message", text: self.$newMessage, onCommit: self.sendMessage)
                        .border(Color.primary, width: 1)
                    if showKeyboard {
                        Button(action: {
                            showKeyboard = false
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }) {
                            Image(systemName: "keyboard.chevron.compact.down")
                        }
                    }
                }
                if gameStateManager.showsChatSendControls {
                    Toggle(self.sendToAll ? self.SendToAll : self.SendToMyTeam, isOn: self.$sendToAll)
                        .toggleStyle(SwitchToggleStyle())
                        .fixedSize()
                }
            }
            .padding(.horizontal)

            // The map takes the full width (SSS-216). Commands sit over it:
            // Leave and More top left, planet actions along the bottom, and
            // the on-screen controller (drawn by GameController) in the
            // bottom corners.
            TacticalView(universe: self.universe, me: self.universe.players[self.universe.me], help: self.help,
                         tapMode: $tapMode)
                .clipped()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { tacticalSize = $0 }
                // The objective marker (SSS-240), clear of the objective box
                // and command bar above and the on-screen controls below.
                .overlay { ObjectiveMarkerOverlay(insets: EdgeInsets(top: 110, leading: 8, bottom: 110, trailing: 8)) }
                // The small galactic map (SSS-268) under the ship's status,
                // clear of the command bar on the left and the on-screen
                // controls and Game Center bubble at the bottom.
                .overlay(alignment: .topTrailing) {
                    VStack(alignment: .trailing, spacing: 8) {
                        ShipStatusOverlay(me: self.me)
                        MiniMapCorner(universe: self.universe, tacticalSize: tacticalSize)
                            .padding(.trailing, 12)
                    }
                    .padding(8)
                }
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 10) {
                        InGameCommandBar(tapMode: $tapMode)
                        TutorialPromptOverlay()
                        // Last message, under the prompt, in the top left
                        // corner: the bottom corners hold the on-screen
                        // controls (SSS-216).
                        // It fades 6 s after it arrives (SSS-366).
                        FadingMessageLine { message, shows in
                            Text(message)
                                .font(self.regularText)
                                .lineLimit(3)
                                .frame(maxWidth: 360, alignment: .leading)
                                .opacity(shows ? 1 : 0)
                        }
                        .allowsHitTesting(false)
                    }
                    .padding(12)
                }
                .overlay(alignment: .top) {
                    TargetPromptBanner(tapMode: $tapMode)
                        .padding(.top, 72)
                }
                // Above the map's message line.
                .overlay(alignment: .bottom) {
                    PlanetActionTray()
                        .padding(.bottom, 64)
                }
                // A controller connecting mid-game says so for 3 s
                // (SSS-366), above the planet actions.
                .overlay(alignment: .bottom) {
                    ControllerToastView()
                        .padding(.bottom, 130)
                }
                // The on-screen sticks and buttons in the bottom corners.
                .overlay(alignment: .bottom) {
                    if showsOnScreenController {
                        OnScreenControlsView(me: self.me)
                    }
                }
                // Hold RT on a game controller (SSS-21); the on-screen
                // controller has no triggers, so it never opens from there.
                .overlay { RadialMenuView() }
                // Refit at the home planet (SSS-288).
                .overlay { RefitPickerView() }
        }
        .onAppear(perform: updateOnScreenController)
        .onDisappear { OnScreenControllerHost.shared.update(show: false) }
        .onChange(of: controllerManager.isPhysicalControllerConnected) { _ in updateOnScreenController() }
        .onChange(of: hSizeClass) { _ in updateOnScreenController() }
    }// var body

    /// The on-screen controller shows while this game view is up and no
    /// real controller is connected. In a window too narrow to play the
    /// narrow-window notice covers the game, so it hides then too.
    private var showsOnScreenController: Bool {
        OnScreenController.shows(inGame: hSizeClass != .compact,
                                 physicalControllerConnected: controllerManager.isPhysicalControllerConnected)
    }

    private func updateOnScreenController() {
        OnScreenControllerHost.shared.update(show: showsOnScreenController)
    }
    func sendMessage() {
        debugPrint("sending message \(newMessage)")
        self.sendMessage(message: newMessage, sendToAll: self.sendToAll)
    }
    func sendMessage(message: String, sendToAll: Bool) {
        if message == "" {
            return
        }
        if sendToAll {
            let data = MakePacket.cpMessage(message: message, team: .independent, individual: 0)
            self.connectionManager.send(content: data)
            self.newMessage = ""
        } else {
            let data = MakePacket.cpMessage(message: message, team: self.universe.players[self.universe.me].team, individual: 0)
            self.connectionManager.send(content: data)
            self.newMessage = ""
        }
    }

}

/*struct TacticalHudView_Previews: PreviewProvider {
    static var previews: some View {
        TacticalHudView(universe: Universe(), help: Help())
    }
}*/
