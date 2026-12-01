//
//  MissionBriefingView.swift
//  Parallax
//
//  Pre-mission briefing with objectives and launch button. The first time a
//  mission hands over a class the player hasn't flown, a "New ship" card
//  sits above the briefing; after that an "About this ship" button opens
//  the same card (SSS-271).
//
//  A locked paid mission opens here to read only (SSS-329): Unlock stands in
//  place of Launch Mission and opens the offer. The first paid mission, bought before
//  Intermediate is finished, carries a one-line recommendation (SSS-332).
//

import SwiftUI
import NetrekProtocol
import SinglePlayerAPI

struct MissionBriefingView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    /// The header's ship icon, at the headline's size; unframed it fills the header.
    @ScaledMetric(relativeTo: .headline) private var headerShipSize: CGFloat = 28
    @EnvironmentObject var catalog: MissionCatalog
    @Environment(\.keymapController) var keymapController
    @ObservedObject private var controllers = GameControllerManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The mission's class hasn't been flown in a mission yet.
    @State private var shipIsNew = false
    /// The "About this ship" card is open.
    @State private var shipCardOpen = false
    @FocusState private var focus: BriefingFocus?
    /// The unlock offer is open over a read-only briefing.
    @State private var offerSource: UnlockOfferSource?
    private let introductions = ShipIntroductions()

    private enum BriefingFocus: Hashable {
        case newShipCard, objectives, launch
    }

    /// The tutorial's controls, named as the in-mission prompts name them
    /// (SSS-195), and the controls a mission needs (SSS-276).
    private var scheme: ControlScheme {
        ControlsGuide.scheme(platform: .current, controllerConnected: controllers.isPhysicalControllerConnected,
                             lastInputWasController: controllers.lastInputWasController)
    }

    private var keymap: [Control: Command] {
        keymapController?.keymap ?? [:]
    }

    var body: some View {
        if let mission = catalog.briefingMission {
            let isPreview = catalog.briefingIsPreview
            VStack(spacing: 20) {
                // Header
                HStack {
                    VStack(alignment: .leading) {
                        Text(mission.difficulty.rawValue.uppercased())
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundColor(mission.difficulty.color)
                        Text(mission.title)
                            .font(.largeTitle)
                            .fontWeight(.bold)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Label {
                            Text(mission.shipName)
                        } icon: {
                            // The ship class as it looks in the game (SSS-253).
                            GameShipPicture(ship: mission.shipType, team: mission.team)
                            .frame(width: headerShipSize, height: headerShipSize)
                        }
                        .font(.headline)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(NetrekMath.color(team: mission.team))
                                .frame(width: 8, height: 8)
                            Text(mission.teamName)
                        }
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        if !shipIsNew, ShipClassStats(mission.shipType) != nil {
                            aboutShipButton
                        }
                    }
                }
                .padding(.horizontal)

                Divider()

                // Briefing text
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if isPreview {
                            Label(UnlockCopy.previewNote, systemImage: "doc.text.magnifyingglass")
                                .font(.subheadline)
                                .foregroundColor(BrandColors.cyan)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if catalog.showsIntermediateHint(for: mission) {
                            Label(UnlockCopy.intermediateHint, systemImage: "lightbulb")
                                .font(.subheadline)
                                .foregroundColor(BrandColors.gold)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if shipIsNew {
                            newShipCard(mission)
                        }

                        Text("Briefing")
                            .font(.headline)

                        Text(mission.briefing)
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)

                        let controls = ControlsGuide.hints(mission.briefingControls, scheme: scheme, keymap: keymap)
                        if !controls.isEmpty {
                            Text("Controls")
                                .font(.headline)
                            ForEach(controls, id: \.self) { hint in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(hint.input)
                                        .fontWeight(.semibold)
                                    Text(hint.action)
                                        .foregroundColor(.secondary)
                                }
                                .font(.body)
                            }
                        }

                        Divider()

                        Text("Objectives")
                            .font(.headline)

                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(Array(mission.objectiveDescriptions.enumerated()), id: \.offset) { _, desc in
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "circle")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .padding(.top, 3)
                                    Text(desc)
                                        .font(.body)
                                }
                            }
                        }
                        #if os(tvOS)
                        // The Siri Remote scrolls by moving focus, so the
                        // objectives take it below the New ship card.
                        .focusable(shipIsNew)
                        .focused($focus, equals: .objectives)
                        #endif

                        if let timeLimit = mission.timeLimit {
                            Divider()
                            Label("Time Limit: \(Int(timeLimit / 60)) minutes", systemImage: "clock")
                                .font(.subheadline)
                                .foregroundColor(.orange)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                }

                Spacer()

                // Action buttons
                HStack(spacing: 20) {
                    Button("Back") {
                        catalog.endMission()
                        gameStateManager.gameScreen = .missionSelect
                    }
                    #if !os(tvOS)
                    .buttonStyle(.bordered)
                    #endif

                    if isPreview {
                        // The Siri Remote can buy, so no controller is needed here.
                        Button(UnlockCopy.previewButton) { offerSource = .briefing }
                            .focused($focus, equals: .launch)
                            #if !os(tvOS)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            #endif
                            .font(.headline)
                    } else {
                        Button("Launch Mission") {
                            introductions.markIntroduced(mission.shipType)
                            catalog.launchMission(mission)
                        }
                        .focused($focus, equals: .launch)
                        #if !os(tvOS)
                        .buttonStyle(.borderedProminent)
                        #endif
                        .font(.headline)
                        #if os(tvOS)
                        .needsGameController()   // the Siri Remote can't fly (SSS-239)
                        #endif
                    }
                }
                .padding(.bottom)
            }
            .padding(.top)
            // Behind the open card nothing takes focus or clicks.
            .disabled(shipCardOpen)
            .accessibilityHidden(shipCardOpen)
            .overlay {
                if shipCardOpen {
                    ShipCardOverlay(ship: mission.shipType, team: mission.team, close: closeShipCard)
                        .transition(.opacity)
                }
            }
            .onAppear {
                shipIsNew = ShipClassStats(mission.shipType) != nil && introductions.isNew(mission.shipType)
                if isPreview {
                    LockedMissionSeenTracker.shared.seen(missionID: mission.id, source: .briefing)
                }
            }
            .onChange(of: mission.id) { _, _ in
                shipIsNew = ShipClassStats(mission.shipType) != nil && introductions.isNew(mission.shipType)
            }
            #if os(tvOS)
            .defaultFocus($focus, .launch)
            .onExitCommand {
                guard offerSource == nil else { return }
                if shipCardOpen {
                    closeShipCard()
                    return
                }
                catalog.endMission()
                gameStateManager.gameScreen = .missionSelect
            }
            #endif
            .unlockOffer($offerSource) { focus = .launch }
        } else {
            Text("No mission selected")
                .onAppear {
                    gameStateManager.gameScreen = .missionSelect
                }
        }
    }

    /// The New ship card, in the briefing's scroll view. On Apple TV it takes
    /// focus so the Siri Remote can scroll past it.
    @ViewBuilder
    private func newShipCard(_ mission: ClientMission) -> some View {
        #if os(tvOS)
        ShipClassCard(ship: mission.shipType, team: mission.team, isNew: true, isFocused: focus == .newShipCard)
            .focusable()
            .focused($focus, equals: .newShipCard)
        #else
        ShipClassCard(ship: mission.shipType, team: mission.team, isNew: true)
        #endif
    }

    /// Opens the ship card once the class has been met.
    private var aboutShipButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { shipCardOpen = true }
        } label: {
            Label("About this ship", systemImage: "info.circle")
        }
        .font(.subheadline)
        #if !os(tvOS)
        .buttonStyle(.borderless)
        // On Apple TV a tint fills the button and hides its label (SSS-365).
        .tint(BrandColors.cyan)
        #endif
    }

    private func closeShipCard() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { shipCardOpen = false }
    }
}
