//
//  NarrowWindowNotice.swift
//  ParallaxiPad
//
//  Covers a game whose window became too narrow to play (SSS-219), for
//  example iPad Split View dragged narrow. A training mission pauses
//  underneath; a server game can't pause, so the notice says the ship is
//  still flying.
//

import SwiftUI

struct NarrowWindowNotice: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "rectangle.landscape.rotate")
                    .font(.largeTitle)
                Text(RoomToPlay.widenToKeepPlaying)
                    .font(.title2)
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)
                Text(gameStateManager.inTrainingMission ? RoomToPlay.missionPaused : RoomToPlay.shipStillFlying)
                    .font(.headline)
                    .foregroundColor(gameStateManager.inTrainingMission ? .secondary : .orange)
                    .multilineTextAlignment(.center)
                Button(gameStateManager.inTrainingMission ? "Exit to Missions" : "Leave Game") {
                    if gameStateManager.inTrainingMission {
                        catalog.returnToMissionSelect()
                    } else {
                        gameStateManager.disconnect()
                    }
                }
                .buttonStyle(.bordered)
                .padding(.top, 8)
            }
            .padding(32)
        }
    }
}

/// Games are drawn for landscape. While one is on screen the app turns to
/// landscape and stays there, so turning the device can't make the window
/// too narrow mid-game (SSS-219). The menus turn freely.
@MainActor
enum OrientationLock {
    static private(set) var mask: UIInterfaceOrientationMask = .all

    static func update(inGame: Bool) {
        let wanted: UIInterfaceOrientationMask = inGame ? .landscape : .all
        guard wanted != mask else { return }
        mask = wanted
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            if inGame {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
            }
        }
    }
}
