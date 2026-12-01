//
//  MiniMap.swift
//  Parallax
//
//  The small galactic map in a top corner of the iPad and Apple TV game
//  screen (SSS-268): where the action is, at a glance. Planets are the Mac
//  galactic map's markers in their owner's colour, ships its dots, your own
//  ship ringed in white, and a faint outline shows the patch the tactical
//  map shows. No names: at this size they would be too small to read.
//
//  It refreshes with the game (20 Hz), so it is cheap: the planets sit in
//  their own layer that redraws only when an owner changes, and the ships
//  are a few dozen dots in one Canvas. Nothing is laid out with text.
//
//  On iPad a tap hides it and a map button brings it back; on Apple TV it
//  never takes focus. Both have a switch in Settings, on by default.
//

import SwiftUI
import NetrekProtocol

enum MiniMapSetting {
    static let storageKey = "showMiniMap"
    static let shownByDefault = true

    static let title = "Show the Small Map"
    static let detail = "A small map of the whole galaxy in the top corner of the game: "
        + "planets in their owner's colour, ships as dots and yours ringed in white."
    #if os(iOS)
    static let iPadDetail = "Tap the small map to hide it, and the map button to bring it back."
    #endif
    static let showLabel = "Show the small map"
    static let hideHint = "Hides the small map. The map button brings it back."
}

/// What the small map draws, in points on a square of `side`. Pure, so
/// tests can check it.
enum MiniMapContent {
    struct PlanetInput {
        let x: Int
        let y: Int
        let owner: Team
        let seen: Bool
    }

    struct ShipInput {
        let slot: Int
        let x: Int
        let y: Int
        let team: Team
        let status: SlotStatus
        let cloaked: Bool
    }

    struct PlanetMark: Equatable {
        let rect: CGRect
        let team: Team
        let seen: Bool
    }

    struct ShipMark: Equatable {
        let slot: Int
        let rect: CGRect
        let team: Team
        let cloaked: Bool
        let isMe: Bool
    }

    static func planets(_ planets: [PlanetInput], side: CGFloat) -> [PlanetMark] {
        let size = CGSize(width: side, height: side)
        return planets.map { planet in
            let point = MapInfoCard.galacticPoint(x: planet.x, y: planet.y, viewSize: size)
            return PlanetMark(rect: GalacticMapLayout.markerRect(at: point), team: planet.owner, seen: planet.seen)
        }
    }

    /// Ships in play, in slot order, with yours last so nothing covers it.
    static func ships(_ ships: [ShipInput], me: Int, side: CGFloat) -> [ShipMark] {
        let size = CGSize(width: side, height: side)
        let marks = ships
            .filter { MapInfoCard.shipIsInPlay(status: $0.status, x: $0.x, y: $0.y) }
            .sorted { $0.slot < $1.slot }
            .map { ship in
                ShipMark(slot: ship.slot,
                         rect: GalacticMapLayout.shipDotRect(at: MapInfoCard.galacticPoint(x: ship.x, y: ship.y,
                                                                                            viewSize: size)),
                         team: ship.team, cloaked: ship.cloaked, isMe: ship.slot == me)
            }
        return marks.filter { !$0.isMe } + marks.filter(\.isMe)
    }

    /// The patch of space the tactical map shows: `visualWidth` game units
    /// across a view of `viewSize`, centred on your ship.
    static func viewPatch(myX: Int, myY: Int, visualWidth: CGFloat, viewSize: CGSize, side: CGFloat) -> CGRect {
        guard viewSize.width > 0, viewSize.height > 0, visualWidth > 0 else { return .zero }
        let perUnit = side / CGFloat(NetrekMath.galacticSize)
        let width = visualWidth * perUnit
        let height = visualWidth * viewSize.height / viewSize.width * perUnit
        let centre = MapInfoCard.galacticPoint(x: myX, y: myY, viewSize: CGSize(width: side, height: side))
        return CGRect(x: centre.x - width / 2, y: centre.y - height / 2, width: width, height: height)
    }
}

// MARK: - Drawing

/// The small map itself. `tacticalSize` is the tactical map's size, for
/// the outline of what it shows.
struct MiniMapView: View {
    @ObservedObject private var serverUpdate = Universe.universe.serverUpdate
    let universe: Universe
    let side: CGFloat
    let tacticalSize: CGSize

    /// Opaque, so edge labels and anything else on the tactical map never
    /// show through the small map.
    static let backgroundOpacity: Double = 1

    /// Keeps the markers off the rounded edge.
    private static let inset: CGFloat = 6

    var body: some View {
        let inner = side - 2 * Self.inset
        let meSlot = universe.me
        let me = universe.players[safe: meSlot]
        let myTeam = me?.team ?? .independent
        let planetInputs: [MiniMapContent.PlanetInput] = universe.planets.prefix(universe.maxPlanets).map {
            .init(x: $0.positionX, y: $0.positionY, owner: $0.owner, seen: $0.isSeen(by: myTeam))
        }
        let shipInputs: [MiniMapContent.ShipInput] = universe.players.prefix(universe.maxPlayers).map {
            .init(slot: $0.playerId, x: $0.positionX, y: $0.positionY, team: $0.team, status: $0.slotStatus, cloaked: $0.cloak)
        }
        let planets = MiniMapContent.planets(planetInputs, side: inner)
        let ships = MiniMapContent.ships(shipInputs, me: meSlot, side: inner)
        let patch = viewPatch(me: me, side: inner)

        ZStack {
            MiniMapPlanetLayer(marks: planets)
                .equatable()
            Canvas { context, _ in
                if !patch.isEmpty {
                    context.stroke(Path(patch), with: .color(.white.opacity(0.3)), lineWidth: 1)
                }
                for ship in ships {
                    let color = ship.cloaked ? Color.gray : NetrekMath.color(team: ship.team)
                    context.fill(Path(ellipseIn: ship.rect), with: .color(color))
                    if ship.isMe {
                        let ring = Path(ellipseIn: ship.rect.insetBy(dx: -2.5, dy: -2.5))
                        context.stroke(ring, with: .color(.white), lineWidth: 1.5)
                    }
                }
            }
        }
        .frame(width: inner, height: inner)
        .padding(Self.inset)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(Self.backgroundOpacity)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

extension MiniMapView {
    fileprivate func viewPatch(me: Player?, side: CGFloat) -> CGRect {
        guard let me else { return .zero }
        let visualWidth = universe.visualWidth
        return MiniMapContent.viewPatch(myX: me.positionX, myY: me.positionY, visualWidth: visualWidth,
                                        viewSize: tacticalSize, side: side)
    }
}

/// The planets, redrawn only when a marker changes (an owner, or what your
/// team has seen), not with every game update.
private struct MiniMapPlanetLayer: View, Equatable {
    let marks: [MiniMapContent.PlanetMark]

    var body: some View {
        Canvas { context, _ in
            for mark in marks {
                let circle = Path(ellipseIn: mark.rect)
                if mark.seen {
                    context.fill(circle, with: .color(NetrekMath.color(team: mark.team).opacity(0.85)))
                } else {
                    context.stroke(circle, with: .color(.gray), lineWidth: 1)
                }
            }
        }
    }
}

// MARK: - Setting

/// The switch in Settings on iPad and Apple TV.
struct MiniMapSettingView: View {
    @AppStorage(MiniMapSetting.storageKey) private var showsMap = MiniMapSetting.shownByDefault

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(MiniMapSetting.title, isOn: $showsMap)
                #if !os(tvOS)
                .tint(BrandColors.cyan)
                #endif
            Text(detail)
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var detail: String {
        #if os(iOS)
        MiniMapSetting.detail + " " + MiniMapSetting.iPadDetail
        #else
        MiniMapSetting.detail
        #endif
    }
}

// MARK: - Placing it

#if os(iOS)
/// The iPad's corner: the small map, or once it is tapped away, a map
/// button that brings it back.
struct MiniMapCorner: View {
    @AppStorage(MiniMapSetting.storageKey) private var showsMap = MiniMapSetting.shownByDefault
    let universe: Universe
    let tacticalSize: CGSize

    /// A fifth of the map's shorter side, so on a smaller iPad it stays
    /// clear of the on-screen controls below it.
    static func side(for tacticalSize: CGSize) -> CGFloat {
        min(max(min(tacticalSize.width, tacticalSize.height) / 5, 120), 200)
    }

    var body: some View {
        if showsMap {
            MiniMapView(universe: universe, side: Self.side(for: tacticalSize), tacticalSize: tacticalSize)
                .contentShape(Rectangle())
                .onTapGesture { showsMap = false }
                .accessibilityElement()
                .accessibilityLabel("Small map")
                .accessibilityHint(MiniMapSetting.hideHint)
                .accessibilityAddTraits(.isButton)
        } else {
            Button { showsMap = true } label: {
                Image(systemName: "map")
                    .font(.title3)
                    .padding(10)
                    .background(Circle().fill(Color.black.opacity(0.6)))
            }
            .accessibilityLabel(MiniMapSetting.showLabel)
        }
    }
}
#endif

#if os(tvOS)
/// Apple TV's small map: drawing only, so it never takes focus from the
/// game, and hidden with the switch in Settings.
struct MiniMapTV: View {
    @AppStorage(MiniMapSetting.storageKey) private var showsMap = MiniMapSetting.shownByDefault
    let universe: Universe
    let tacticalSize: CGSize

    static let side: CGFloat = 260

    var body: some View {
        if showsMap {
            MiniMapView(universe: universe, side: Self.side, tacticalSize: tacticalSize)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
#endif
