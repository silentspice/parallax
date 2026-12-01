//
//  TVSettingsView.swift
//  Parallax
//
//  Apple TV's Settings screen, reached from the Play menu. The studio's
//  analytics switch comes from its sink (SSS-402); the open build has none.
//

import SwiftUI

#if os(tvOS)
/// Apple TV's Settings screen, reached from the Play menu.
struct TVSettingsView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @EnvironmentObject var catalog: MissionCatalog

    var body: some View {
        // Three cards and Back can be taller than the screen: the scroll
        // view follows focus down to Back.
        ScrollView {
            VStack(spacing: 40) {
                Text("Settings")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                // The Netrek name (SSS-286).
                PlayerNameSettingsSection(controller: connectionManager.loginInformationController)
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                ShipArtSettingView()
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                ServerViewBoxSettingView()
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                LockMarkerSettingView()   // SSS-356
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                // The small galactic map in the game (SSS-268).
                MiniMapSettingView()
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                ChatSettingsSection()
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                // Sound Volume (SSS-360).
                SoundVolumeSettingView()
                    .cockpitCard()
                    .frame(maxWidth: 1100)
                // The studio's analytics switch, from its sink; the open build has none (SSS-402).
                if let setting = catalog.provider.analyticsSettingView {
                    setting
                        .cockpitCard()   // SSS-250
                        .frame(maxWidth: 1100)
                }
                // Restore Purchases (SSS-329).
                if catalog.availability.showsUnlock {
                    UnlockSettingView()
                        .cockpitCard()
                        .frame(maxWidth: 1100)
                }
                Button("Back") { gameStateManager.gameScreen = .noServerSelected }
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
        .onExitCommand { gameStateManager.gameScreen = .noServerSelected }
    }
}
#endif
