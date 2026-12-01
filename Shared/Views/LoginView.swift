//
//  LoginView.swift
//  Netrek2
//
//  Created by Darrell Root on 6/1/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI

/// The Mac's Login Information sheet: the Netrek name (SSS-286).
struct LoginView: View {
    @ObservedObject var loginInformationController: LoginInformationController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Login Information")
                    .font(.title2)
                    .fontWeight(.bold)
                PlayerNameSettingsSection(controller: loginInformationController)
                Text(PlayerNameText.kept)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }
}

#if os(iOS)
/// iPad and iPhone Settings screen (SSS-244): the ship art picker, the chat
/// switch (SSS-285) and the studio's cards (its analytics switch, SSS-402, and Restore Purchases, SSS-329) first,
/// then the Netrek name used by Play Online (SSS-286).
struct SettingsView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog
    @ObservedObject var loginInformationController: LoginInformationController

    init(loginInformationController: LoginInformationController) {
        self.loginInformationController = loginInformationController
    }

    var body: some View {
        NavigationStack {
            // Cockpit cards (SSS-250) in place of the grouped Form, one per
            // section, over the menus' starfield (SSS-249).
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ShipArtSettingView()
                        .cockpitCard()

                    ServerViewBoxSettingView()
                        .cockpitCard()
                    LockMarkerSettingView()   // SSS-356
                        .cockpitCard()

                    #if os(iOS)
                    // The small galactic map in the game (SSS-268).
                    MiniMapSettingView()
                        .cockpitCard()
                    #endif

                    ChatSettingsSection()
                        .cockpitCard()

                    // Sound Volume (SSS-360).
                    SoundVolumeSettingView()
                        .cockpitCard()

                    // The studio's analytics switch, from its sink; the open build has none (SSS-402).
                    if let setting = catalog.provider.analyticsSettingView {
                        setting
                            .cockpitCard()
                    }

                    // Restore Purchases (SSS-329).
                    if catalog.availability.showsUnlock {
                        UnlockSettingView()
                            .cockpitCard()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Netrek name (for Play Online)")
                            .font(.footnote)
                            .textCase(.uppercase)
                            .foregroundColor(BrandColors.cyan)
                        PlayerNameSettingsSection(controller: loginInformationController)
                            .cockpitCard()
                    }
                }
                .frame(maxWidth: 700)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .environment(\.colorScheme, .dark)
            .tint(BrandColors.cyan)
            .containerBackground(.clear, for: .navigation)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        gameStateManager.gameScreen = .noServerSelected
                    } label: {
                        Label("Back", systemImage: "chevron.left")
                    }
                }
            }
        }
    }
}
#endif

/*struct LoginView_Previews: PreviewProvider {
 static var previews: some View {
 LoginView()
 }
 }*/
