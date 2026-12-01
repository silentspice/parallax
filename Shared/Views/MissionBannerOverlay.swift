//
//  MissionBannerOverlay.swift
//  Parallax
//
//  Translucent banner shown over the game view when a mission ends,
//  giving the player a moment to absorb the result before transitioning.
//

import SwiftUI

struct MissionBannerOverlay: View {
    @EnvironmentObject var catalog: MissionCatalog

    var body: some View {
        if let text = catalog.missionBannerText {
            VStack {
                Spacer()

                VStack(spacing: 12) {
                    Image(systemName: catalog.lastMissionCompleted ? "checkmark.seal.fill" : "xmark.seal.fill")
                        .font(.system(size: 48))
                        .foregroundColor(catalog.lastMissionCompleted ? .green : .red)

                    Text(text)
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 48)
                .padding(.vertical, 28)
                .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 20))

                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
        }
    }
}

/// The current mission objective and, for a timed one, its countdown, or
/// for a counted one, the kills or armies so far (SSS-275), along the top
/// of the game view (SSS-22). For a few seconds after one is
/// done, it says so above the next (SSS-194); the last one gives way to the
/// Mission Complete banner instead.
struct MissionObjectiveOverlay: View {
    @EnvironmentObject var catalog: MissionCatalog

    var body: some View {
        if let status = catalog.objectiveStatus {
            VStack(spacing: 4) {
                if catalog.showsObjectiveCompleteNotice() {
                    Label("Objective complete", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundColor(.green)
                }
                if let step = status.stepText {
                    Text(step)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text(status.description)
                    .font(.headline)
                    .foregroundColor(.white)
                if let tally = status.tallyText {
                    // Kills or armies so far, counting up as they come (SSS-275).
                    Text(tally)
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    if let remaining = status.tallyRemainingText {
                        Text(remaining)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                if let clock = status.clockText {
                    Text(clock)
                        .font(.system(size: 28, weight: .bold, design: .monospaced))
                        .foregroundColor(status.waiting ? .orange : .white)
                }
                if catalog.showsRestartNotice() {
                    Text("Clock restarted")
                        .font(.headline)
                        .foregroundColor(.orange)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 12)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Starting a mission (SSS-308)

/// What shows while a mission or Skirmish starts, in place of the online
/// connection and team select screens: the dark of space and one quiet word.
/// Those screens each had a way back, so this one does too: Menu on the
/// Apple TV leaves at once, and a Leave Mission button appears if the launch
/// takes more than a few seconds. The pause menu draws over it, so a pause
/// asked for on the way in is never hidden.
struct MissionLaunchingView: View {
    @EnvironmentObject var gameStateManager: GameStateManager

    /// How long a launch runs before Leave Mission shows. A normal launch
    /// takes about a second, so the button never flashes past.
    static let leaveDelay: Duration = .seconds(3)

    @State private var showsLeave = false
    #if os(tvOS)
    @FocusState private var leaveFocused: Bool
    #endif

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 32) {
                Text("Launching")
                    .font(.title3)
                    .foregroundColor(.secondary)
                    .accessibilityLabel("Launching the mission")
                if showsLeave {
                    leaveButton
                }
            }
        }
        .overlay { if gameStateManager.isPaused { PauseOverlayView() } }
        .task {
            try? await Task.sleep(for: Self.leaveDelay)
            showsLeave = true
        }
        #if os(tvOS)
        .onExitCommand { leave() }
        #endif
    }

    @ViewBuilder
    private var leaveButton: some View {
        #if os(tvOS)
        Button("Leave Mission", action: leave)
            .focused($leaveFocused)
            .onAppear { leaveFocused = true }
        #else
        Button("Leave Mission", action: leave)
            .buttonStyle(.bordered)
        #endif
    }

    private func leave() {
        if gameStateManager.isPaused { gameStateManager.closePauseMenu() }
        gameStateManager.disconnect()
    }
}

// MARK: - Why the ship died (SSS-310)

/// The reason for the last death online, as one line on the ship selection
/// screen. Nothing before the first death, and nothing in missions.
struct LastDeathLine: View {
    @EnvironmentObject var gameStateManager: GameStateManager

    var body: some View {
        if let reason = gameStateManager.lastDeath {
            Label(reason, systemImage: "exclamationmark.triangle")
                .font(.title3)
                .foregroundColor(.orange)
                .accessibilityLabel("Your last ship: \(reason)")
        }
    }
}

/// The same reason over the tactical screen, through the explosion and for
/// a few seconds after: online the next ship launches by itself, so the
/// ship selection screen may only flash past. Keyed on the death count, so
/// a second death with the same sentence shows again, and the text is read
/// live, so a reason read again a moment later replaces the first read.
struct LastDeathOverlay: View {
    @EnvironmentObject var gameStateManager: GameStateManager

    /// How long the reason stays over the tactical screen.
    static let showFor: Duration = .seconds(8)

    @State private var visible = false

    var body: some View {
        VStack {
            if visible, let reason = gameStateManager.lastDeath {
                Text(reason)
                    .font(.headline)
                    .foregroundColor(.orange)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.7), in: Capsule())
                    .padding(.top, 120)
                    .transition(.opacity)
            }
            Spacer()
        }
        .allowsHitTesting(false)
        .task(id: gameStateManager.deathCount) {
            guard gameStateManager.deathCount > 0 else { return }
            withAnimation { visible = true }
            announce(gameStateManager.lastDeath)
            do {
                try await Task.sleep(for: Self.showFor)
            } catch {
                return  // a newer death took over; leave its line alone
            }
            withAnimation { visible = false }
        }
        .onChange(of: gameStateManager.lastDeath) { _, reason in
            if visible { announce(reason) }
        }
    }

    /// VoiceOver reads the reason as it appears.
    private func announce(_ reason: String?) {
        guard let reason else { return }
        AccessibilityNotification.Announcement(reason).post()
    }
}
