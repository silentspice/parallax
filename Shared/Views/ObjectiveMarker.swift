//
//  ObjectiveMarker.swift
//  Parallax
//
//  Shows where the current objective's planet is on the tactical map
//  (SSS-240): a ring around it when it is on the map, and an arrow at the
//  edge, with its name and distance, when it is not. The first tutorial mission said
//  "Reach planet Rigel", and Rigel was a small label at the edge in the same
//  colour as every other planet; a new player's first minute became "where
//  is Rigel?".
//
//  One overlay serves the Mac, iPad and Apple TV maps. The placement is pure
//  math, tested in ObjectiveMarkerTests.
//

import SwiftUI
import NetrekProtocol

/// Where to draw the objective marker on a tactical map.
struct ObjectiveMarker: Equatable {
    enum Placement: Equatable {
        /// The target is on the map: a ring around it, in view points.
        case ring(center: CGPoint)
        /// The target is off the map: an arrow at the edge of the safe area,
        /// pointing along `angle` (radians on screen: 0 is right, pi/2 down).
        case edgeArrow(at: CGPoint, angle: Double)
    }

    let placement: Placement
    /// From the ship to the target, in map units.
    let distance: Int

    /// "2400 away", to the nearest hundred; "Here" once that rounds to none.
    var distanceText: String {
        let rounded = Int((Double(distance) / 100).rounded()) * 100
        return rounded == 0 ? "Here" : "\(rounded) away"
    }

    /// Place the marker for `target` on a map centred on `ship` that shows
    /// `visualWidth` map units across `viewSize`, at one scale on both axes
    /// as MetalTacticalRenderer draws it. The target counts as on the map
    /// only inside `insets`, the part of the view the HUD leaves clear, so a
    /// planet under the objective banner gets an arrow rather than a hidden
    /// ring. Nil when there is no target.
    static func place(
        ship: CGPoint,
        target: CGPoint?,
        viewSize: CGSize,
        visualWidth: CGFloat,
        insets: EdgeInsets
    ) -> ObjectiveMarker? {
        guard let target, viewSize.width > 0, viewSize.height > 0, visualWidth > 0 else { return nil }

        let dx = target.x - ship.x, dy = target.y - ship.y
        let distance = Int((dx * dx + dy * dy).squareRoot().rounded())

        // Map units to view points; the map's y grows upward, the view's down.
        // (0 - , not unary minus: -0 would turn a straight-left arrow's angle
        // from pi to -pi.)
        let scale = viewSize.width / visualWidth
        let center = CGPoint(x: viewSize.width / 2, y: viewSize.height / 2)
        let offset = CGPoint(x: dx * scale, y: 0 - dy * scale)
        let onScreen = CGPoint(x: center.x + offset.x, y: center.y + offset.y)

        let safe = CGRect(x: insets.leading,
                          y: insets.top,
                          width: max(0, viewSize.width - insets.leading - insets.trailing),
                          height: max(0, viewSize.height - insets.top - insets.bottom))
        if safe.contains(onScreen) {
            return ObjectiveMarker(placement: .ring(center: onScreen), distance: distance)
        }

        // Walk from the ship toward the target until the line leaves the
        // safe area: the first edge it crosses is where the arrow sits.
        var t = CGFloat.infinity
        if offset.x > 0 { t = min(t, (safe.maxX - center.x) / offset.x) }
        if offset.x < 0 { t = min(t, (safe.minX - center.x) / offset.x) }
        if offset.y > 0 { t = min(t, (safe.maxY - center.y) / offset.y) }
        if offset.y < 0 { t = min(t, (safe.minY - center.y) / offset.y) }
        t = max(0, t.isFinite ? t : 0)
        let edge = CGPoint(x: min(max(center.x + offset.x * t, safe.minX), safe.maxX),
                           y: min(max(center.y + offset.y * t, safe.minY), safe.maxY))
        let angle = Double(atan2(offset.y, offset.x))
        return ObjectiveMarker(placement: .edgeArrow(at: edge, angle: angle), distance: distance)
    }
}

/// Draws the objective marker over a tactical map. Attach it to the map
/// itself, so it shares the map's size. `insets` is the room the HUD around
/// the map takes (the objective banner, ship status, on-screen controls);
/// the arrow stays inside it.
struct ObjectiveMarkerOverlay: View {
    @EnvironmentObject var catalog: MissionCatalog
    var universe: Universe = .universe
    var insets = EdgeInsets()

    private static let markerColor = Color.cyan
    private static let arrowSize: CGFloat = 28

    var body: some View {
        if let planetID = catalog.objectiveStatus?.targetPlanet,
           let planet = universe.planets[safe: planetID] {
            GeometryReader { geo in
                // The map moves 20 times a second; follow it.
                TimelineView(.periodic(from: .now, by: 1.0 / 20)) { timeline in
                    if let me = universe.players[safe: universe.me],
                       let marker = ObjectiveMarker.place(
                        ship: CGPoint(x: me.positionX, y: me.positionY),
                        target: CGPoint(x: planet.positionX, y: planet.positionY),
                        viewSize: geo.size,
                        visualWidth: universe.visualWidth,
                        insets: safeInsets(geo.safeAreaInsets)) {
                        markerView(marker, name: planet.name, size: geo.size, now: timeline.date)
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func safeInsets(_ safeArea: EdgeInsets) -> EdgeInsets {
        let edge = Self.arrowSize / 2 + 4
        return EdgeInsets(top: safeArea.top + insets.top + edge,
                          leading: safeArea.leading + insets.leading + edge,
                          bottom: safeArea.bottom + insets.bottom + edge,
                          trailing: safeArea.trailing + insets.trailing + edge)
    }

    @ViewBuilder
    private func markerView(_ marker: ObjectiveMarker, name: String, size: CGSize, now: Date) -> some View {
        switch marker.placement {
        case .ring(let center):
            // Around the planet, with room to spare, breathing gently so it
            // stands out from the planets around it.
            let planetSize = CGFloat(NetrekMath.planetDiameter) * size.width / universe.visualWidth
            let pulse = 1 + 0.08 * CGFloat(sin(now.timeIntervalSinceReferenceDate * 4))
            Circle()
                .stroke(Self.markerColor, lineWidth: 3)
                .frame(width: max(planetSize * 1.8, 44) * pulse, height: max(planetSize * 1.8, 44) * pulse)
                .shadow(color: Self.markerColor.opacity(0.8), radius: 6)
                .position(center)
                .accessibilityLabel("\(name), marked")
        case let .edgeArrow(tip, angle):
            let inward = CGPoint(x: -cos(angle), y: -sin(angle))
            Image(systemName: "arrowtriangle.right.fill")
                .resizable()
                .frame(width: Self.arrowSize, height: Self.arrowSize)
                .foregroundColor(Self.markerColor)
                .shadow(color: Self.markerColor.opacity(0.8), radius: 6)
                .rotationEffect(.radians(angle))
                .position(tip)
            // Beside the arrow, toward the middle: the label's edge nearest
            // the arrow sits just past it, whatever size the text is (the
            // Apple TV's is bigger), and a centred label stays on the map.
            let anchor = CGPoint(x: tip.x + inward.x * Self.arrowSize, y: tip.y + inward.y * Self.arrowSize)
            let alignment = Self.labelAlignment(inward: inward)
            Color.clear
                .frame(width: 0, height: 0)
                .overlay(alignment: alignment) {
                    label(name: name, distance: marker.distanceText)
                        .accessibilityLabel("\(name), \(marker.distanceText)")
                }
                .position(x: alignment.horizontal == .center ? min(max(anchor.x, 90), size.width - 90) : anchor.x,
                          y: alignment.vertical == .center ? min(max(anchor.y, 40), size.height - 40) : anchor.y)
        }
    }

    /// Which edge of the label faces the arrow: a label below an arrow at
    /// the top hangs from its top edge, one left of an arrow at the right
    /// ends at its trailing edge, and so on.
    private static func labelAlignment(inward: CGPoint) -> Alignment {
        let horizontal: HorizontalAlignment = inward.x > 0.4 ? .leading : (inward.x < -0.4 ? .trailing : .center)
        let vertical: VerticalAlignment = inward.y > 0.4 ? .top : (inward.y < -0.4 ? .bottom : .center)
        return Alignment(horizontal: horizontal, vertical: vertical)
    }

    private func label(name: String, distance: String) -> some View {
        VStack(spacing: 0) {
            Text(name)
                .font(.headline)
                .foregroundColor(Self.markerColor)
            Text(distance)
                .font(.caption)
                .foregroundColor(.white)
        }
        .fixedSize()
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
    }
}

// MARK: - The server's view box (#80)

/// The square around your ship that a classic server keeps fully up to
/// date. Outside it the server sends no enemy torpedoes, plasma or lasers,
/// and other ships only every 9th update (quozl/netrek-server,
/// `ntserv/genspkt.c`: `SCALE * WINSIDE / 2` each way). The tactical map
/// shows more than that, so on public servers the rest is dimmed.
enum ServerViewBox {
    /// 10,000 Netrek units each way, in game units (a tenth of Netrek's).
    static let halfSide: CGFloat = 1000

    /// The player's switch (ServerViewBoxSettingView).
    static let storageKey = "showServerViewBox"
    static let shownByDefault = false

    /// The box in view points, centred on your ship, at the map's scale of
    /// `visualWidth` game units across the view. Nil when the view already
    /// fits inside the box, so there is nothing to dim.
    static func rect(in viewSize: CGSize, visualWidth: CGFloat) -> CGRect? {
        guard viewSize.width > 0, viewSize.height > 0, visualWidth > 0 else { return nil }
        let side = 2 * halfSide * viewSize.width / visualWidth
        let box = CGRect(x: (viewSize.width - side) / 2, y: (viewSize.height - side) / 2, width: side, height: side)
        return box.contains(CGRect(origin: .zero, size: viewSize)) ? nil : box
    }

    /// Only a public server leaves things out; Parallax's own engine, for
    /// missions and Skirmish, sends everything. And only if the player
    /// turned it on.
    static func applies(connectedHost: String?, isLocal: Bool, switchedOn: Bool = true) -> Bool {
        switchedOn && connectedHost != nil && !isLocal
    }
}

/// Dims the tactical map outside the server's view box, on public servers,
/// when the player has the switch on.
/// One overlay serves the Mac, iPad and Apple TV maps.
struct ServerViewBoxOverlay: View {
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @AppStorage(ServerViewBox.storageKey) private var showsBox = ServerViewBox.shownByDefault
    var visualWidth: CGFloat

    var body: some View {
        GeometryReader { geo in
            if ServerViewBox.applies(connectedHost: connectionManager.connectedServerHostname,
                                     isLocal: connectionManager.isLocalConnection,
                                     switchedOn: showsBox),
               let box = ServerViewBox.rect(in: geo.size, visualWidth: visualWidth) {
                Canvas { context, size in
                    var outside = Path(CGRect(origin: .zero, size: size))
                    outside.addRect(box)
                    context.fill(outside, with: .color(.black.opacity(0.35)), style: FillStyle(eoFill: true))
                    context.stroke(Path(box), with: .color(.white.opacity(0.18)), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Info pop-up (SSS-292)

/// What the info key (`i` over a planet or ship) or a controller lock last
/// asked about. Classic clients show it next to the thing on the map; the
/// chat line stays too. It goes away after a few seconds or when the next
/// one replaces it.
@MainActor
final class MapInfo: ObservableObject {
    static let shared = MapInfo()
    static let shownFor: Duration = .seconds(4)

    /// The longer card, I (SSS-356), has more to read.
    static let extendedShownFor: Duration = .seconds(8)

    @Published private(set) var target: LockTarget?
    /// The longer card, with login, rank, hours and record (COW's I).
    @Published private(set) var extended = false
    private var hideTask: Task<Void, Never>?

    func show(_ target: LockTarget) {
        show(target, extended: false)
    }

    /// COW's I: opens the longer card on a ship, or closes it if open.
    func toggleExtended(_ target: LockTarget) {
        if extended && self.target != nil {
            hide()
        } else {
            show(target, extended: true)
        }
    }

    private func show(_ target: LockTarget, extended: Bool) {
        self.target = target
        self.extended = extended
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: extended ? Self.extendedShownFor : Self.shownFor)
            guard !Task.isCancelled else { return }
            self?.target = nil
            self?.extended = false
        }
    }

    func hide() {
        hideTask?.cancel()
        target = nil
        extended = false
    }
}

/// The pop-up's two lines and where it goes. Pure, so tests can check it.
enum MapInfoCard {
    struct Text: Equatable {
        let title: String
        let detail: String
    }

    static func planetText(name: String, seenByMyTeam: Bool, owner: Team,
                           agri: Bool, fuel: Bool, repair: Bool, armies: Int) -> Text {
        guard seenByMyTeam else { return Text(title: name, detail: "No scanner information") }
        let resources = [(agri, "Agri"), (fuel, "Fuel"), (repair, "Repair")].filter(\.0).map(\.1)
        let armyText = armies == 1 ? "1 army" : "\(armies) armies"
        let parts = [owner.description] + (resources.isEmpty ? [] : [resources.joined(separator: ", ")]) + [armyText]
        return Text(title: name, detail: parts.joined(separator: " · "))
    }

    /// Nil for a cloaked ship: classic clients give no information on one.
    static func playerText(label: String, shipName: String?, kills: Double, cloaked: Bool) -> Text? {
        guard !cloaked else { return nil }
        let killText = String(format: "%.2f kills", kills)
        return Text(title: label, detail: [shipName, killText].compactMap { $0 }.joined(separator: " · "))
    }

    /// The longer card: a title and its lines.
    struct Extended: Equatable {
        let title: String
        let lines: [String]
    }

    /// One ship's record, from SP_PL_LOGIN and SP_STATS.
    struct PlayerRecord: Equatable {
        var shipName: String?
        var ship: ShipType?
        var rank: String
        var login: String
        var kills: Double
        var tournamentTicks: Int
        var totalKills: Int
        var totalLosses: Int
        var maxKills: Double
        var planets: Int
        var armies: Int
        var starbaseKills: Int
        var starbaseLosses: Int
        var starbaseMaxKills: Double
    }

    /// COW's I window (inform.c), in plain words. The totals add practice
    /// and tournament play, as COW's do; hours are tournament time (ticks
    /// are tenths of a second). Nil for a cloaked ship but your own.
    static func extendedPlayerText(label: String, record r: PlayerRecord, cloaked: Bool, isMe: Bool) -> Extended? {
        guard !cloaked || isMe else { return nil }
        func count(_ n: Int, _ one: String, _ many: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(many)" }
        var lines = [
            [r.shipName, String(format: "%.2f kills", r.kills)].compactMap { $0 }.joined(separator: " · "),
            "\(r.rank) · login \(r.login)",
            String(format: "%.2f hours played", Double(r.tournamentTicks) / 36_000),
            "\(count(r.totalKills, "kill", "kills")), \(count(r.totalLosses, "loss", "losses")), "
                + String(format: "best %.2f in one life", r.maxKills),
            "\(count(r.planets, "planet", "planets")) taken, \(count(r.armies, "army", "armies")) bombed",
        ]
        if r.ship == .starbase {
            lines.append("As a starbase: \(count(r.starbaseKills, "kill", "kills")), "
                         + "\(count(r.starbaseLosses, "loss", "losses")), " + String(format: "best %.2f", r.starbaseMaxKills))
        }
        return Extended(title: label, lines: lines)
    }

    /// Where a world point is drawn on the tactical map: centred on your
    /// ship, one scale on both axes (the inverse of `worldLocation(ofTapAt:)`).
    /// Nil when it is off the map.
    static func tacticalPoint(x: Int, y: Int, myX: Int, myY: Int, viewSize: CGSize, visualWidth: CGFloat) -> CGPoint? {
        guard viewSize.width > 0, viewSize.height > 0, visualWidth > 0 else { return nil }
        let pointsPerUnit = viewSize.width / visualWidth
        let point = CGPoint(x: viewSize.width / 2 + CGFloat(x - myX) * pointsPerUnit,
                            y: viewSize.height / 2 - CGFloat(y - myY) * pointsPerUnit)
        return CGRect(origin: .zero, size: viewSize).contains(point) ? point : nil
    }

    /// A ship in play: alive or exploding, inside the galaxy. Empty, dead
    /// and observing slots keep old or made-up positions, so the galactic
    /// map and its pop-up leave them out (SSS-313).
    static func shipIsInPlay(status: SlotStatus, x: Int, y: Int) -> Bool {
        guard status == .alive || status == .explode else { return false }
        let galaxy = 0...NetrekMath.galacticSize
        return galaxy.contains(x) && galaxy.contains(y)
    }

    /// Where a world point is drawn on the galactic map.
    static func galacticPoint(x: Int, y: Int, viewSize: CGSize) -> CGPoint {
        let galaxy = CGFloat(NetrekMath.galacticSize)
        return CGPoint(x: viewSize.width * CGFloat(x) / galaxy,
                       y: viewSize.height - viewSize.height * CGFloat(y) / galaxy)
    }

    /// The card's centre: above the point, or below it near the top edge,
    /// and kept inside the map.
    static func cardCentre(above point: CGPoint, cardSize: CGSize, in viewSize: CGSize, gap: CGFloat = 22) -> CGPoint {
        let halfW = cardSize.width / 2, halfH = cardSize.height / 2
        var y = point.y - gap - halfH
        if y - halfH < 0 { y = point.y + gap + halfH }
        let x = min(max(point.x, halfW + 4), viewSize.width - halfW - 4)
        y = min(max(y, halfH + 4), viewSize.height - halfH - 4)
        return CGPoint(x: x, y: y)
    }
}

/// The info pop-up on the tactical or galactic map.
struct MapInfoOverlay: View {
    enum Map {
        case tactical(visualWidth: CGFloat)
        case galactic
    }

    let map: Map
    @ObservedObject private var info = MapInfo.shared

    /// The short card is two lines; the longer one (I) grows with its lines.
    private func cardSize(lines: Int) -> CGSize {
        lines <= 1 ? CGSize(width: 230, height: 50) : CGSize(width: 290, height: 34 + CGFloat(lines) * 17)
    }

    var body: some View {
        GeometryReader { geo in
            if let target = info.target, let card = resolve(target),
               let point = position(x: card.x, y: card.y, in: geo.size) {
                let size = cardSize(lines: card.lines.count)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.title).font(.headline)
                    ForEach(card.lines, id: \.self) { line in
                        Text(line).font(.caption).foregroundColor(.secondary)
                    }
                }
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(width: size.width, alignment: .leading)
                .background(BrandColors.navyDeep.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(card.color.opacity(0.8), lineWidth: 1))
                .position(MapInfoCard.cardCentre(above: point, cardSize: size, in: geo.size))
            }
        }
        .allowsHitTesting(false)
    }

    private func position(x: Int, y: Int, in size: CGSize) -> CGPoint? {
        switch map {
        case .tactical(let visualWidth):
            let universe = Universe.universe
            guard let me = universe.players[safe: universe.me] else { return nil }
            return MapInfoCard.tacticalPoint(x: x, y: y, myX: me.positionX, myY: me.positionY,
                                             viewSize: size, visualWidth: visualWidth)
        case .galactic:
            return MapInfoCard.galacticPoint(x: x, y: y, viewSize: size)
        }
    }

    private struct Resolved {
        let title: String
        let lines: [String]
        let x: Int
        let y: Int
        let color: Color
    }

    private func resolve(_ target: LockTarget) -> Resolved? {
        let universe = Universe.universe
        guard let me = universe.players[safe: universe.me] else { return nil }
        switch target {
        case .planet(let id):
            guard let planet = universe.planets.first(where: { $0.planetId == id }) else { return nil }
            let seen = planet.seen[me.team] ?? false
            let text = MapInfoCard.planetText(name: planet.name, seenByMyTeam: seen, owner: planet.owner,
                                              agri: planet.agri, fuel: planet.fuel, repair: planet.repair,
                                              armies: planet.armies)
            return Resolved(title: text.title, lines: [text.detail], x: planet.positionX, y: planet.positionY,
                            color: seen ? NetrekMath.color(team: planet.owner) : .gray)
        case .player(let id):
            guard let player = universe.players[safe: id],
                  MapInfoCard.shipIsInPlay(status: player.slotStatus, x: player.positionX, y: player.positionY)
            else { return nil }
            let label = RadialMenuReadout.shipLabel(team: player.team.letter, slot: player.playerId,
                                                    shipName: nil, playerName: player.name)
            let color = NetrekMath.color(team: player.team)
            if info.extended {
                let record = MapInfoCard.PlayerRecord(
                    shipName: player.ship?.description, ship: player.ship,
                    rank: player.rank.description, login: player.login, kills: player.kills,
                    tournamentTicks: player.tournamentTicks,
                    totalKills: player.overallKills + player.tournamentKills,
                    totalLosses: player.overallLosses + player.tournamentLosses,
                    maxKills: player.maxKills,
                    planets: player.practicePlanets + player.tournamentPlanets,
                    armies: player.practiceArmies + player.tournamentArmies,
                    starbaseKills: player.starbaseKills, starbaseLosses: player.starbaseLosses,
                    starbaseMaxKills: player.sbMaxKills)
                guard let text = MapInfoCard.extendedPlayerText(label: label, record: record,
                                                                cloaked: player.cloak, isMe: player.me)
                else { return nil }
                return Resolved(title: text.title, lines: text.lines, x: player.positionX, y: player.positionY,
                                color: color)
            }
            guard let text = MapInfoCard.playerText(label: label, shipName: player.ship?.description,
                                                    kills: player.kills, cloaked: player.cloak)
            else { return nil }
            return Resolved(title: text.title, lines: [text.detail], x: player.positionX, y: player.positionY,
                            color: color)
        }
    }
}
