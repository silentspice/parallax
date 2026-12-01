//
//  MissionResultsView.swift
//  Parallax
//
//  Post-mission results screen with stats and star rating. The results
//  scroll when they don't fit (a badge and the tutorial note make them
//  tall on the Mac's sheet), and the buttons stay in view below them.
//
//  After the last Intermediate mission the next one is paid. Without the
//  unlock, Next gives way to a button that opens the offer (SSS-329).
//

import SwiftUI

struct MissionResultsView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var catalog: MissionCatalog

    /// The unlock offer is open over the results.
    @State private var offerSource: UnlockOfferSource?
    @FocusState private var unlockFocused: Bool

    /// The run was won and the next mission needs the unlock.
    private var offersUnlock: Bool {
        catalog.lastMissionCompleted && catalog.nextMissionNeedsPurchase
    }

    var body: some View {
        VStack(spacing: 16) {
            // Centred when everything fits, scrolling when it doesn't.
            ViewThatFits(in: .vertical) {
                VStack {
                    Spacer(minLength: 0)
                    results
                    Spacer(minLength: 0)
                }
                ScrollView {
                    results
                        .frame(maxWidth: .infinity)
                }
            }
            buttons
        }
        .padding()
        // The whole screen, so the iPad's starfield behind it does too
        // (SSS-370).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(tvOS)
        .onExitCommand {
            guard offerSource == nil else { return }
            catalog.returnToMissionSelect()
        }
        #endif
        .unlockOffer($offerSource) { unlockFocused = true }
    }

    private var results: some View {
        VStack(spacing: 24) {
            // Result header
            if catalog.lastMissionCompleted {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.green)
                Text("Mission Complete!")
                    .font(.largeTitle)
                    .fontWeight(.bold)
            } else {
                Image(systemName: "xmark.seal.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.red)
                Text("Mission Failed")
                    .font(.largeTitle)
                    .fontWeight(.bold)
            }

            if let mission = catalog.activeMission {
                Text(mission.title)
                    .font(.title2)
                    .foregroundColor(.secondary)
            }

            Divider()
                .frame(maxWidth: 300)

            // Stats
            VStack(spacing: 12) {
                StatRow(label: "Time", value: formatTime(catalog.lastCompletionTime))
                StatRow(label: "Deaths", value: "\(catalog.lastDeathCount)")

                if catalog.lastMissionCompleted, catalog.activeMission != nil {
                    // Score the run we just finished, not the historical best.
                    let stars = ClientMissionProgress.stars(forDeaths: catalog.lastDeathCount)
                    HStack {
                        Text("Rating")
                            .foregroundColor(.secondary)
                            .fixedSize()
                        Spacer()
                        GoldStars(count: stars, size: 24)
                    }
                    .frame(maxWidth: 300)
                }
            }

            // Badges earned for the first time on this run (SSS-252)
            if catalog.lastMissionCompleted, !catalog.lastEarnedBadges.isEmpty {
                VStack(spacing: 8) {
                    HStack(spacing: 20) {
                        ForEach(catalog.lastEarnedBadges) { badge in
                            VStack(spacing: 6) {
                                BadgeImage(badge: badge, size: 96, shine: true)
                                Text(badge.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(BrandColors.gold)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .contain)
            }

            // Debriefing
            if catalog.lastMissionCompleted, let mission = catalog.activeMission {
                Text(mission.debriefing)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .padding(.top, 8)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if catalog.lastMissionCompleted && catalog.isLastTutorialMission {
                Text("That's the tutorial done. Carry on up the missions, or try a live game.")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if offersUnlock, let lead = catalog.unlockResultsLead {
                Text(lead)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 20) {
            if !catalog.lastMissionCompleted {
                Button("Retry") {
                    catalog.retryMission()
                }
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                #else
                .needsGameController()   // the Siri Remote can't fly (SSS-239)
                #endif
            } else if let next = catalog.nextMission {
                Button("Next: \(next.title)") {
                    catalog.goToNextMission()
                }
                #if !os(tvOS)
                .buttonStyle(.borderedProminent)
                #endif
            } else if offersUnlock {
                Button(UnlockCopy.resultsButton) { offerSource = .endOfIntermediate }
                    .focused($unlockFocused)
                    #if !os(tvOS)
                    .buttonStyle(.borderedProminent)
                    #endif
            }

            if catalog.lastMissionCompleted && catalog.isLastTutorialMission {
                Button("Play Online") {
                    catalog.leave(to: .playOnline)
                }
                #if !os(tvOS)
                .buttonStyle(.bordered)
                #endif
            }

            Button("Back to Missions") {
                catalog.returnToMissionSelect()
            }
            #if !os(tvOS)
            .buttonStyle(.bordered)
            #endif
        }
        .padding(.bottom)
    }

    private func formatTime(_ interval: TimeInterval) -> String {
        let minutes = Int(interval) / 60
        let seconds = Int(interval) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

struct StatRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
        }
        .frame(maxWidth: 300)
    }
}
