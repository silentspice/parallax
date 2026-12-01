//
//  StatisticsView.swift
//  Parallax
//
//  Created by Darrell Root on 5/9/20.
//  Copyright © 2020 Darrell Root. All rights reserved.
//

import SwiftUI
import NetrekProtocol

struct StatisticsView: View {
    var universe: Universe
    var me: Player
    @ObservedObject var updateCounter = Universe.universe.seconds
    @EnvironmentObject var gameStateManager: GameStateManager
    @State private var reportFallback: ChatReport?
    @AppStorage(PlayerListVisibility.key) private var playerListShown = true

    // In single-player play the HUD bars already show these numbers, and the
    // roster would only list you and the bots, so both are left out.
    private var singlePlayer: Bool { gameStateManager.inTrainingMission }
    
    var body: some View {
        VStack(alignment: .leading) {
            if !singlePlayer {
            HStack {
                Text("Speed \(me.speed)")
                Text("Shield \(me.shieldStrength)")
                Text("Damage \(me.damage)")
                Text("Armies \(me.armies)")
                Text("Fuel \(me.fuel)")
                Text("Etmp \(me.engineTemp / 10)")
                Text("Wtmp \(me.weaponsTemp / 10)")
            }.font(.system(.body, design: .monospaced))
            }
            HStack {
                if me.tractorFlag { Text("Tractor") }
                if me.pressor { Text("Pressor")}
                if me.enginesOverheated { Text("EngineFail")}
            }.font(.system(.body, design: .monospaced))
            // The player list (SSS-350): my team first, then the others in
            // team order, with each login. L shows and hides it.
            if !singlePlayer && playerListShown {
                playerList
            }
            Spacer()
        }.padding(10)
        .chatReportFallback($reportFallback)
    }
}

extension StatisticsView {
    private var rows: [PlayerListRow] {
        let myTeam = universe.players[safe: universe.me]?.team ?? .independent
        return PlayerListOrder.sorted(universe.activePlayers.map(PlayerListRow.init(player:)), myTeam: myTeam)
    }

    private var playerList: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 14, verticalSpacing: 2) {
            GridRow {
                ForEach(PlayerListRow.columnTitles, id: \.self) { Text($0) }
            }
            .foregroundColor(.secondary)
            ForEach(rows) { row in
                GridRow {
                    Text(row.slotLabel)
                    Text(row.shipName)
                    Text(row.rankName)
                    HStack(spacing: 4) {
                        Text(row.name).lineLimit(1)
                        if row.isRobot { RobotBadge() }
                    }
                    Text(row.kills, format: .number.precision(.fractionLength(2)))
                        .gridColumnAlignment(.trailing)
                    Text(row.login).lineLimit(1)
                }
                .foregroundColor(NetrekMath.color(team: row.team))
                .contextMenu {
                    // Mute and Report (SSS-285), for everyone but you.
                    if row.id != universe.me, let player = universe.players[safe: row.id] {
                        ChatPlayerMenuItems(player: ChatPlayer(player)) { reportFallback = $0 }
                    }
                }
            }
        }
        .font(.system(.body, design: .monospaced))
        .padding(.leading)
    }
}

/*struct StatisticsView_Previews: PreviewProvider {
    static var previews: some View {
        StatisticsView()
    }
}*/
