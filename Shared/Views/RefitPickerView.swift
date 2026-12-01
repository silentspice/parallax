//
//  RefitPickerView.swift
//  Parallax
//
//  The ship picker that Refit opens at the home planet (SSS-288), on the
//  Apple TV, the Mac and the iPad. A row of the six classes in the team's
//  colours, the lit one's card below (the Ships page's art and bars), and
//  a line for the server's answer. It sits low on the screen so the ship
//  in orbit stays in sight. RefitController holds the state and the rules.
//

import SwiftUI
import NetrekProtocol

struct RefitPickerView: View {
    @ObservedObject var refit = RefitController.shared
    @ObservedObject var controllers = GameControllerManager.shared
    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    var body: some View {
        ZStack(alignment: .bottom) {
            if refit.isOpen {
                RefitPicker(refit: refit, controllerConnected: controllers.isControllerConnected)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: refit.isOpen)
    }
}

private enum RefitPickerMetrics {
    #if os(tvOS)
    static let tile: CGFloat = 120
    static let width: CGFloat = 1100
    static let bottomPadding: CGFloat = 60
    static let spacing: CGFloat = 12
    static let cardPadding: CGFloat = 14
    #else
    static let tile: CGFloat = 40
    static let width: CGFloat = 560
    static let bottomPadding: CGFloat = 12
    static let spacing: CGFloat = 8
    static let cardPadding: CGFloat = 10
    #endif
}

struct RefitPicker: View {
    @ObservedObject var refit: RefitController
    let controllerConnected: Bool

    #if os(tvOS)
    @FocusState private var focused: ShipType?
    #endif

    private var team: Team {
        let team = Universe.universe.players[safe: Universe.universe.me]?.team ?? .federation
        return team == .ogg ? .independent : team
    }

    private var asking: Bool {
        if case .asking = refit.phase { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: RefitPickerMetrics.spacing) {
            header

            HStack(spacing: 8) {
                ForEach(refit.cursor.ships, id: \.self) { ship in
                    tile(ship)
                }
            }
            #if os(tvOS)
            .focusSection()
            #endif

            if let ship = refit.cursor.ship {
                #if os(tvOS)
                CompactShipClassCard(ship: ship, team: team)
                #else
                // A Mac window or iPad leaves little room under the ship in
                // orbit, so the card's first line stands in for the card.
                Text(ship.roleLines.first ?? ship.name)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                #endif
            }

            statusLine
                .font(.footnote)
        }
        .cockpitCard(verticalPadding: RefitPickerMetrics.cardPadding)
        .frame(maxWidth: RefitPickerMetrics.width)
        .padding(.horizontal)
        .padding(.bottom, RefitPickerMetrics.bottomPadding)
        #if os(tvOS)
        .onAppear { focused = refit.cursor.ship }
        .onChange(of: focused) { _, ship in
            if let ship { refit.select(ship) }
        }
        // After an answer, focus stays on (or returns to) the ship picked.
        .onChange(of: refit.phase) { _, _ in
            if focused == nil { focused = refit.cursor.ship }
        }
        .onExitCommand(perform: refit.cancel)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Change Ship")
        .accessibilityAddTraits(.isModal)
    }

    /// The title, and on the Mac and iPad the two buttons beside it.
    private var header: some View {
        HStack {
            Text("Change Ship")
                .font(.headline)
                .foregroundStyle(BrandColors.white)
            #if !os(tvOS)
            Spacer()
            Button("Cancel", action: refit.cancel)
                .keyboardShortcut(.cancelAction)
            if let ship = refit.cursor.ship {
                Button("Change to \(ship.shortName)") { refit.choose() }
                    .buttonStyle(.borderedProminent)
                    .tint(BrandColors.cyan)
                    .keyboardShortcut(.defaultAction)
                    .disabled(asking)
            }
            #endif
        }
    }

    @ViewBuilder
    private func tile(_ ship: ShipType) -> some View {
        let button = Button {
            refit.choose(ship)
        } label: {
            RefitShipTile(ship: ship, team: team, lit: refit.cursor.ship == ship)
        }
        .buttonStyle(.plain)
        // Not disabled while asking: a disabled tile loses focus on Apple TV
        // and it would not come back. RefitController ignores picks then.
        .accessibilityLabel(ship.name)
        #if os(tvOS)
        button.focused($focused, equals: ship)
        #else
        button.onHover { inside in if inside { refit.select(ship) } }
        #endif
    }

    /// What to press, what the server is doing, or why it said no.
    @ViewBuilder private var statusLine: some View {
        switch refit.phase {
        case .asking(let ship):
            Text("Asking Central Command for a \(ship.name)...")
                .foregroundStyle(.secondary)
        case .refused(let reason):
            Text(reason)
                .foregroundStyle(BrandColors.gold)
                .fixedSize(horizontal: false, vertical: true)
        case .choosing, .closed:
            Text(hint)
                .foregroundStyle(.secondary)
        }
    }

    private var hint: String {
        #if os(tvOS)
        return "Select a ship to change to it. B or Menu cancels."
        #else
        if controllerConnected {
            return "Left and right to pick, A to change ship, B to cancel. It takes a few seconds."
        }
        #if os(macOS)
        // COW's refit letters (SSS-344).
        return "Click a ship, or press s, d, c, b, a or o, to change to it. It takes a few seconds."
        #else
        return "Pick a ship to change to it. It takes a few seconds."
        #endif
        #endif
    }
}

/// One class in the row: its picture in the team colour and its short name,
/// cyan-edged when lit or focused.
struct RefitShipTile: View {
    let ship: ShipType
    let team: Team
    let lit: Bool

    @Environment(\.isFocused)
    private var focused

    var body: some View {
        let on = lit || focused
        VStack(spacing: 4) {
            GameShipPicture(ship: ship, team: team)
                .frame(width: RefitPickerMetrics.tile, height: RefitPickerMetrics.tile)
            Text(ship.shortName)
                .font(.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(on ? BrandColors.white : .secondary)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(on ? BrandColors.cyan.opacity(0.18) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(BrandColors.cyan.opacity(on ? 1 : 0.25), lineWidth: on ? 2 : 1))
        .contentShape(Rectangle())
    }
}
