//
//  ShipsGuideView.swift
//  Parallax
//
//  The Ships page (SSS-271): all six classes on ship cards, in the order
//  the missions hand them over. A team picker shows each team's own family
//  of ships (SSS-254), starting on the player's team, and a Parallax /
//  Classic picker switches the ship art, the same setting as in Settings.
//  It opens from How To Play on every platform, and on the Mac and Apple TV
//  from the Play menu too; Back returns to whichever opened it.
//  On Apple TV each card takes focus, so the Siri Remote scrolls the page,
//  and moving focus nudges the starfield as the Play menu does.
//

import SwiftUI
import NetrekProtocol

struct ShipsGuideView: View {
    @EnvironmentObject var gameStateManager: GameStateManager
    @FocusState private var focusedCard: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ShipArtSet.storageKey)
    private var shipArt = ShipArtSet.defaultSet
    /// The team picked on this page; nil until the player picks one.
    @State private var pickedTeam: Team?

    /// The teams with ships of their own. Ogg flies as Independent.
    static let teams: [Team] = [.federation, .roman, .kazari, .orion, .independent]

    #if os(tvOS)
    private let columns = [GridItem(.adaptive(minimum: 760), spacing: 40, alignment: .top)]
    #else
    private let columns = [GridItem(.adaptive(minimum: 320), spacing: 16, alignment: .top)]
    #endif

    var body: some View {
        VStack(spacing: 16) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pickers
                    Text("Each mission step hands you a new class. The bars compare the six: the best ship at each fills its bar.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: columnSpacing) {
                        ForEach(Array(ShipClassStats.classes.enumerated()), id: \.element) { index, ship in
                            card(ship, index: index)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(cardInset)
            }
        }
        .padding()
        #if os(tvOS)
        .onExitCommand(perform: back)
        .onChange(of: focusedCard) { _, index in
            guard let index else { return }
            StarfieldNudge.shared.move(to: Starfield.nudgeTarget(focusedIndex: index,
                                                                 count: ShipClassStats.classes.count))
        }
        .onDisappear { StarfieldNudge.shared.move(to: .zero) }
        #endif
    }

    #if os(tvOS)
    private let columnSpacing: CGFloat = 40
    private let cardInset: CGFloat = 20   // room for the focus glow
    #else
    private let columnSpacing: CGFloat = 16
    private let cardInset: CGFloat = 0
    #endif

    /// The team on show: the one picked here, or the player's own team.
    private var team: Team {
        if let pickedTeam { return pickedTeam }
        let team = gameStateManager.preferredTeam
        return team == .ogg ? .independent : team
    }

    /// The team picker, then the art picker. They sit side by side where
    /// there's room, and stack in a narrow window.
    private var pickers: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 24) {
                teamPicker
                artPicker
            }
            VStack(alignment: .leading, spacing: 12) {
                teamPicker
                artPicker
            }
        }
    }

    private var teamPicker: some View {
        Picker("Team", selection: Binding(get: { team }, set: { pickedTeam = $0 })) {
            ForEach(Self.teams, id: \.self) { Text($0.description).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityLabel("Team")
    }

    #if os(macOS)
    private static let artNote = "Also in Preferences. Changes the ships in the game too."
    #else
    private static let artNote = "Also in Settings. Changes the ships in the game too."
    #endif

    private var artPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker("Ship art", selection: $shipArt) {
                ForEach(ShipArtSet.allCases) { Text($0.shortTitle).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("Ship art")
            Text(Self.artNote)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func card(_ ship: ShipType, index: Int) -> some View {
        #if os(tvOS)
        ShipClassCard(ship: ship, team: team, isFocused: focusedCard == index)
            .focusable()
            .focused($focusedCard, equals: index)
            .scaleEffect(focusedCard == index ? CockpitCardMetrics.focusScale : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: focusedCard)
        #else
        ShipClassCard(ship: ship, team: team)
        #endif
    }

    private var header: some View {
        HStack {
            #if !os(tvOS)
            Button(action: back) {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                    Text("Back")
                }
            }
            .buttonStyle(.plain)
            #endif
            Spacer()
            Text("Ships")
                .font(.largeTitle)
                .fontWeight(.bold)
            Spacer()
            #if !os(tvOS)
            Text("Back").opacity(0)
            #endif
        }
    }

    private func back() {
        gameStateManager.gameScreen = gameStateManager.guideReturnScreen
    }
}
