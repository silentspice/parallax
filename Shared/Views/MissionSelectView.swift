//
//  MissionSelectView.swift
//  Parallax
//
//  Mission selection screen showing available training missions. Each row
//  is a cockpit card (SSS-250) with its difficulty in the ladder metal
//  (SSS-251); locked rows keep the navy card with a dim rim.
//
//  The paid missions (SSS-329): until the unlock is bought, a header above
//  the first paid mission says they come with one purchase and opens the offer.
//  Their rows are not dimmed; tapping one opens its briefing to read.
//

import SwiftUI
import SinglePlayerAPI

struct MissionSelectView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog

    /// The unlock offer is open over the list.
    @State private var offerSource: UnlockOfferSource?
    /// Apple TV: the row with focus, so it can go back after the offer closes.
    @FocusState private var focusedRow: String?
    private static let headerFocusID = "unlock-header"

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                #if os(iOS)
                Button(action: { gameStateManager.gameScreen = .noServerSelected }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                }
                .buttonStyle(.plain)
                #elseif os(macOS)
                Button(action: { gameStateManager.gameScreen = .noServerSelected }) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Back")
                    }
                }
                .buttonStyle(.plain)
                #endif

                Spacer()
                Text("Missions")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Spacer()

                #if !os(tvOS)
                // Balance the back button
                Button("Close") { }.opacity(0)
                #endif
            }
            .padding()

            // Progress summary
            let completed = catalog.progress.completedMissions.count
            let total = catalog.missions.count
            if total > 0 {
                Text("\(completed)/\(total) missions complete")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 8)
            }

            // Mission list
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(catalog.missionListRows) { row in
                        switch row {
                        case .unlockHeader(let count):
                            UnlockListHeader(count: count) { offerSource = .lockedRow }
                                .focused($focusedRow, equals: Self.headerFocusID)
                        case .mission(let mission, let status):
                            MissionRowView(
                                mission: mission,
                                status: status,
                                unlockHint: catalog.unlockHint(for: mission)
                            ) {
                                // A locked paid mission opens to read only
                                // (openBriefing). Every platform opens the briefing
                                // first. On the Mac this list sits inside the game
                                // window, so it must not call dismiss(): that
                                // closes the window.
                                catalog.openBriefing(mission)
                                gameStateManager.gameScreen = .missionBriefing
                            }
                            .focused($focusedRow, equals: mission.id)
                        }
                    }
                }
                #if os(tvOS)
                // Room for the focused card's growth and glow, so the
                // scroll view doesn't cut it off (SSS-367).
                .padding(.horizontal, 40)
                .padding(.vertical, 28)
                #else
                .padding(.horizontal)
                .padding(.vertical, 8)   // room for the focused card's glow
                #endif
            }
            #if DEBUG
            // -openScreen lockedlist starts at the end of the list, where the
            // paid missions are, so their rows exist to take focus.
            .defaultScrollAnchor(UnlockDebugLaunch.listStartsAtEnd ? .bottom : .top)
            #endif

            #if os(tvOS)
            Button("Back") {
                gameStateManager.gameScreen = .noServerSelected
            }
            .padding()
            #endif
        }
        .onAppear {
            catalog.loadMissions()
            #if DEBUG
            // Screenshots: -openScreen offer opens the list with the offer up.
            if UnlockDebugLaunch.opensOfferOnList {
                UnlockDebugLaunch.opensOfferOnList = false
                offerSource = .lockedRow
            }
            // -openScreen lockedlist puts focus on the Advanced and Expert
            // header, so Apple TV scrolls to it.
            if UnlockDebugLaunch.focusesListHeader {
                UnlockDebugLaunch.focusesListHeader = false
                UnlockDebugLaunch.listStartsAtEnd = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    focusedRow = Self.headerFocusID
                }
            }
            #endif
        }
        #if os(tvOS)
        .onExitCommand {
            guard offerSource == nil else { return }
            gameStateManager.gameScreen = .noServerSelected
        }
        #endif
        .unlockOffer($offerSource) { focusedRow = Self.headerFocusID }
    }
}

struct MissionRowView: View {
    let mission: ClientMission
    let status: MissionCompletionStatus
    var unlockHint: String?
    let onSelect: () -> Void

    var body: some View {
        Button(action: {
            onSelect()
        }) {
            HStack(spacing: 16) {
                // Status icon
                statusIcon
                    .frame(width: 40)

                // The badge this mission leads to, grey until it is unlocked
                // (rows without one keep the space, so titles line up)
                if let badge = mission.badge {
                    BadgeImage(badge: badge, size: 44, locked: action != .play)
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }

                // Mission info
                VStack(alignment: .leading, spacing: 4) {
                    Text(mission.title)
                        .font(.headline)
                        .foregroundColor(BrandColors.white)
                        .opacity(isDimmed ? 0.6 : 1)

                    if isDimmed, let unlockHint {
                        Text(unlockHint)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Text(mission.difficulty.rawValue)
                        .font(.caption)
                        .foregroundColor(mission.difficulty.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(mission.difficulty.color.opacity(0.15))
                        .overlay(RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(mission.difficulty.color.opacity(0.5), lineWidth: 1))
                        .cornerRadius(4)
                        .opacity(isDimmed ? 0.7 : 1)
                }

                Spacer()

                // Ship info
                Text(mission.shipName)
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                // Stars, or the Unlock pill on a paid mission not yet bought
                if case .completed(let stars) = status {
                    GoldStars(count: stars, size: 16)
                } else if status == .purchaseLocked {
                    Text(UnlockCopy.rowPill)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(BrandColors.cyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .overlay(Capsule().strokeBorder(BrandColors.cyan.opacity(0.7), lineWidth: 1))
                }
            }
        }
        .buttonStyle(.cockpitCard)
        .disabled(action == .none)
        .accessibilityHint(action == .preview ? UnlockCopy.previewNote : "")
        .onAppear {
            if status == .purchaseLocked {
                LockedMissionSeenTracker.shared.seen(missionID: mission.id, source: .lockedRow)
            }
        }
    }

    /// What a tap does: play, read a locked paid mission's briefing, or nothing.
    private var action: MissionRowAction { MissionRowAction(status: status) }

    /// Only a mission waiting on the ladder is dimmed. A paid mission the
    /// player can buy stays bright (SSS-237's design).
    private var isDimmed: Bool { action == .none }

    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .locked:
            Image(systemName: "lock.circle")
                .font(.title2)
                .foregroundColor(.secondary)
        case .purchaseLocked:
            // No lock glyph: the row opens, to its briefing.
            Image(systemName: "doc.text.magnifyingglass")
                .font(.title3)
                .foregroundColor(BrandColors.cyan)
        case .available:
            Image(systemName: "play.circle.fill")
                .font(.title2)
                .foregroundColor(BrandColors.cyan)
        case .completed:
            Image(systemName: "checkmark.circle")
                .font(.title2)
                .foregroundColor(BrandColors.cyan)
        }
    }
}
