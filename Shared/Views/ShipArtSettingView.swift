//
//  ShipArtSettingView.swift
//  Parallax
//
//  The Ship art picker, shown in Preferences on macOS, Settings on iPad
//  and the Settings screen on Apple TV. It changes every ship picture: the
//  game map, where a game in progress switches at once, and the briefing,
//  Skirmish, ship cards and Ships guide (GameShipPicture).
//

import NetrekProtocol
import SwiftUI

struct ShipArtSettingView: View {
    @AppStorage(ShipArtSet.storageKey)
    private var shipArt = ShipArtSet.defaultSet

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Ship art")
                .font(.headline)
            Picker("Ship art", selection: $shipArt) {
                ForEach(ShipArtSet.allCases) { set in
                    Text(set.title).tag(set)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Text("How every ship looks, in the game and on the ship cards. "
                 + "Classic is the art from the MacTrek and Gytha clients.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The switch for the server's view box (#80), next to Ship art in
/// Preferences on macOS and Settings on iPad and Apple TV. Off by default:
/// the outline can distract, and veterans know where the edge is.
struct ServerViewBoxSettingView: View {
    @AppStorage(ServerViewBox.storageKey) private var showsBox = ServerViewBox.shownByDefault

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Show the Server's View Edge", isOn: $showsBox)
                #if !os(tvOS)
                .tint(BrandColors.cyan)
                #endif
            Text("On public servers, outline the area around your ship where the server sends "
                 + "enemy torpedoes, and dim the map beyond it. Missions and Skirmish show everything.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A ship picture outside the game map (briefing, Skirmish, ship cards,
/// Ships guide), drawn in the chosen ship art so it matches the map.
struct GameShipPicture: View {
    let ship: ShipType
    let team: Team

    @AppStorage(ShipArtSet.storageKey)
    private var shipArt = ShipArtSet.defaultSet

    var body: some View {
        switch shipArt {
        case .parallax:
            ShipSilhouetteView(ship: ship, team: team)
        case .classic:
            if let name = ClassicShipArt.imageNames[ShipArtKey.name(team: team, ship: ship)] {
                Image(name)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .aspectRatio(1, contentMode: .fit)
                    .accessibilityHidden(true)
            } else {
                ShipSilhouetteView(ship: ship, team: team)
            }
        }
    }
}
