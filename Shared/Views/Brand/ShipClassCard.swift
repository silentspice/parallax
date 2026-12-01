//
//  ShipClassCard.swift
//  Parallax
//
//  The ship card (SSS-271): a class's silhouette in the team colour, its
//  name, a few plain lines on what it is for, and bars for speed, hull,
//  shields, firepower and armies. The mission briefing shows it the first
//  time a mission hands over a new class, the Ships page shows all six, and
//  Skirmish shows a compact one for the picked ship.
//
//  The bars come from ShipClassStats, which reads the game engine, and are
//  relative: the best class fills each bar. The real number is the bar's
//  VoiceOver value and, on the Mac, its tooltip.
//

import SwiftUI
import NetrekProtocol

extension ShipType {
    /// Two or three plain lines on the class's job, checked against the
    /// engine's numbers (ShipClassStats).
    var roleLines: [String] {
        switch self {
        case .scout:
            return [
                "The fastest ship, and the easiest to destroy.",
                "Good for scouting ahead. Its two armies are enough to take a lightly held planet.",
            ]
        case .destroyer:
            return [
                "Fast and quick to turn, with a little more hull and punch than a Scout.",
                "A nimble fighter that can carry up to five armies.",
            ]
        case .cruiser:
            return [
                "The all-rounder: middle speed, a solid hull and hard-hitting torpedoes.",
                "Carries up to ten armies, so it can take planets as well as fight.",
            ]
        case .battleship:
            return [
                "Slow to turn and slow to speed up.",
                "Its weapons hit the hardest of any ship, and only the Starbase has stronger shields.",
            ]
        case .assault:
            return [
                "Slow, with weak shields and weapons, but a tough hull.",
                "Carries 3 armies for each kill, up to 20, more than any ship but the Starbase, so it is built for taking planets.",
            ]
        case .starbase:
            return [
                "A slow fortress with by far the toughest hull and shields.",
                "Teammates can dock with it to refuel and repair.",
                "A team can have only one at a time.",
            ]
        case .battlecruiser:
            return []
        }
    }
}

/// Sizes that change on Apple TV, where the card is read from the couch.
private enum ShipCardMetrics {
    #if os(tvOS)
    static let barHeight: CGFloat = 16
    static let compactBarHeight: CGFloat = 10
    static let silhouette: CGFloat = 120
    static let compactSilhouette: CGFloat = 64
    static let barMinWidth: CGFloat = 260
    #else
    static let barHeight: CGFloat = 8
    static let compactBarHeight: CGFloat = 6
    static let silhouette: CGFloat = 72
    static let compactSilhouette: CGFloat = 44
    static let barMinWidth: CGFloat = 120
    #endif
}

/// One relative bar: a cyan fill on a faint track.
struct ShipStatBar: View {
    let fraction: Double
    var height: CGFloat = ShipCardMetrics.barHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(BrandColors.cyan.opacity(0.15))
                Capsule()
                    .fill(BrandColors.cyan)
                    .frame(width: max(height, proxy.size.width * fraction))
                    .shadow(color: BrandColors.cyan.opacity(0.5), radius: height / 3)
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: fraction)
    }
}

/// A stat row, read as one element: its name, then the real number.
private struct StatAccessibility: ViewModifier {
    let stat: ShipStat
    let stats: ShipClassStats

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stat.title)
            .accessibilityValue(stats.valueText(stat))
            #if os(macOS)
            .help(stats.valueText(stat))
            #endif
    }
}

/// The five bars, labelled, in a grid so the labels line up.
struct ShipStatBars: View {
    let stats: ShipClassStats

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
            ForEach(ShipStat.allCases, id: \.self) { stat in
                GridRow {
                    Text(stat.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ShipStatBar(fraction: stats.fraction(stat))
                        .frame(minWidth: ShipCardMetrics.barMinWidth)
                }
                .modifier(StatAccessibility(stat: stat, stats: stats))
            }
        }
    }
}

/// The full card: silhouette, name, role lines and bars.
struct ShipClassCard: View {
    let ship: ShipType
    let team: Team
    /// Shows "New ship" over the name, for the briefing's first showing.
    var isNew = false
    /// Apple TV's focus glow, passed in by the focusable container.
    var isFocused = false

    @ScaledMetric(relativeTo: .title2) private var silhouetteSize: CGFloat = ShipCardMetrics.silhouette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                GameShipPicture(ship: ship, team: team)
                    .frame(width: silhouetteSize, height: silhouetteSize)
                VStack(alignment: .leading, spacing: 2) {
                    if isNew {
                        Text("NEW SHIP")
                            .font(.caption)
                            .fontWeight(.bold)
                            .foregroundStyle(BrandColors.gold)
                    }
                    Text(ship.name)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(BrandColors.white)
                }
            }
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(ship.roleLines, id: \.self) { line in
                    Text(line)
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let stats = ShipClassStats(ship) {
                ShipStatBars(stats: stats)
            }
        }
        .cockpitCard(isFocused: isFocused)
    }
}

/// The compact card for Skirmish: silhouette, the first role line, and
/// five short bars side by side.
struct CompactShipClassCard: View {
    let ship: ShipType
    let team: Team

    @ScaledMetric(relativeTo: .headline) private var silhouetteSize: CGFloat = ShipCardMetrics.compactSilhouette

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            GameShipPicture(ship: ship, team: team)
                .frame(width: silhouetteSize, height: silhouetteSize)
            VStack(alignment: .leading, spacing: 6) {
                if let line = ship.roleLines.first {
                    Text(line)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let stats = ShipClassStats(ship) {
                    HStack(spacing: 12) {
                        ForEach(ShipStat.allCases, id: \.self) { stat in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(stat.title)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                ShipStatBar(fraction: stats.fraction(stat), height: ShipCardMetrics.compactBarHeight)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(StatAccessibility(stat: stat, stats: stats))
                        }
                    }
                }
            }
        }
    }
}

/// The card on its own over a dimmed screen, for the briefing's "About this
/// ship" button. Done, Menu on Apple TV, or a tap outside closes it.
struct ShipCardOverlay: View {
    let ship: ShipType
    let team: Team
    let close: () -> Void

    @FocusState private var doneFocused: Bool

    #if os(tvOS)
    private let cardWidth: CGFloat = 1000
    #else
    private let cardWidth: CGFloat = 520
    #endif

    var body: some View {
        ZStack {
            BrandColors.navyDeep.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            ScrollView {
                VStack(spacing: 20) {
                    ShipClassCard(ship: ship, team: team)
                    Button("Done", action: close)
                        .font(.headline)
                        #if !os(tvOS)
                        .buttonStyle(.borderedProminent)
                        // On Apple TV a tint hides the label (SSS-365).
                        .tint(BrandColors.cyan)
                        #endif
                        .focused($doneFocused)
                        #if !os(tvOS)
                        .keyboardShortcut(.cancelAction)
                        #endif
                }
                .frame(maxWidth: cardWidth)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center)
        }
        .onAppear { doneFocused = true }
        #if os(tvOS)
        .focusSection()
        .onExitCommand(perform: close)
        #endif
        .accessibilityAddTraits(.isModal)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 16) {
            ShipClassCard(ship: .scout, team: .federation, isNew: true)
            ShipClassCard(ship: .starbase, team: .roman)
            CompactShipClassCard(ship: .assault, team: .orion)
                .cockpitCard()
        }
        .padding()
    }
    .background(BrandColors.navyDeep)
}
