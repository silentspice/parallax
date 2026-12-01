//
//  PlayerStatisticsView.swift
//  Parallax
//
//  Game > Player Statistics (SSS-287): the classic SP_STATS numbers for
//  everyone in an online game, in a sortable table. Rebuilt from Darrell
//  Root's Detailed Statistics sheet, which lined its columns up with spaces.
//  Shown in the cockpit look: navy glass, a cyan rim, team colours on names.
//

import SwiftUI
import NetrekProtocol

struct PlayerStatisticsView: View {
    @EnvironmentObject private var gameStateManager: GameStateManager
    @EnvironmentObject private var connectionManager: ServerConnectionManager
    // Ticks once a second, so players joining and leaving show up.
    @ObservedObject private var updateCounter = Universe.universe.seconds

    @State private var sortOrder = [KeyPathComparator(\PlayerStatsRow.name, comparator: .localizedStandard)]

    private var rows: [PlayerStatsRow] {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedPlayerStats") { return PlayerStatsRow.samples }
        #endif
        return Universe.universe.activePlayers.map(PlayerStatsRow.init(player:))
    }

    private var showsTable: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-seedPlayerStats") { return true }
        #endif
        return PlayerStatistics.showsTable(gameState: gameStateManager.gameState,
                                           inTrainingMission: gameStateManager.inTrainingMission,
                                           rowCount: rows.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(PlayerStatistics.title)
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Text(PlayerStatistics.subtitle(server: connectionManager.connectedServerHostname))
                    .font(.title3)
                    .foregroundStyle(BrandColors.cyan)
            }
            if showsTable {
                table
                Text(PlayerStatistics.legend)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                emptyState
            }
        }
        .padding(20)
        .foregroundStyle(BrandColors.white)
        .background(BrandColors.navyDeep)
        .environment(\.colorScheme, .dark)
    }

    private var emptyState: some View {
        Text(PlayerStatistics.emptyMessage)
            .font(.title3)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cockpitCard(verticalPadding: 40)
    }

    private var table: some View {
        Table(rows.sorted(using: sortOrder), sortOrder: $sortOrder) {
            nameAndRank
            liveStats
            tournamentStats
            overallStats
            starbaseStats
        }
        .font(.callout)
        .scrollContentBackground(.hidden)
        .padding(6)
        .background { CockpitCardBackground() }
        .clipShape(RoundedRectangle(cornerRadius: CockpitCardMetrics.cornerRadius, style: .continuous))
    }

    // The table takes ten columns at a time, so they come in groups.

    @TableColumnBuilder<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>>
    private var nameAndRank: some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        TableColumn(Text(PlayerStatsColumn.name.title), value: \.name, comparator: .localizedStandard) { (row: PlayerStatsRow) in
            HStack(spacing: 6) {
                Text(row.name)
                    .fontWeight(.semibold)
                    .foregroundStyle(NetrekMath.color(team: row.team))
                    .lineLimit(1)
                if row.isRobot { RobotBadge() }
            }
            .help(PlayerStatsColumn.name.help)
        }
        .width(min: 96, ideal: 100, max: 170)
        TableColumn(Text(PlayerStatsColumn.rank.title), value: \.rankValue) { (row: PlayerStatsRow) in
            Text(row.rankName).lineLimit(1).help(PlayerStatsColumn.rank.help)
        }
        .width(min: 72, ideal: 76, max: 90)
    }

    @TableColumnBuilder<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>>
    private var liveStats: some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        decimalColumn(.kills, \.kills, width: 36)
        decimalColumn(.maxKills, \.maxKills, width: 58)
    }

    @TableColumnBuilder<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>>
    private var tournamentStats: some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        intColumn(.tournamentKills, \.tournamentKills, width: 42)
        intColumn(.tournamentLosses, \.tournamentLosses, width: 54)
        intColumn(.tournamentPlanets, \.tournamentPlanets, width: 58)
        intColumn(.tournamentArmies, \.tournamentArmies, width: 58)
    }

    @TableColumnBuilder<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>>
    private var overallStats: some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        intColumn(.overallKills, \.overallKills, width: 52)
        intColumn(.overallLosses, \.overallLosses, width: 60)
        intColumn(.practicePlanets, \.practicePlanets, width: 78)
        intColumn(.practiceArmies, \.practiceArmies, width: 74)
    }

    @TableColumnBuilder<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>>
    private var starbaseStats: some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        intColumn(.starbaseKills, \.starbaseKills, width: 48)
        intColumn(.starbaseLosses, \.starbaseLosses, width: 64)
        decimalColumn(.starbaseMaxKills, \.starbaseMaxKills, width: 72)
    }

    private func intColumn(_ column: PlayerStatsColumn, _ keyPath: KeyPath<PlayerStatsRow, Int>, width: CGFloat = 60)
        -> some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        TableColumn(Text(column.title), value: keyPath) { (row: PlayerStatsRow) in
            Text(row[keyPath: keyPath], format: .number.grouping(.never))
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .help(column.help)
        }
        .width(min: width, ideal: width, max: width + 6)
    }

    private func decimalColumn(_ column: PlayerStatsColumn, _ keyPath: KeyPath<PlayerStatsRow, Double>, width: CGFloat = 60)
        -> some TableColumnContent<PlayerStatsRow, KeyPathComparator<PlayerStatsRow>> {
        TableColumn(Text(column.title), value: keyPath) { (row: PlayerStatsRow) in
            Text(row[keyPath: keyPath], format: .number.precision(.fractionLength(2)))
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .help(column.help)
        }
        .width(min: width, ideal: width, max: width + 6)
    }
}
