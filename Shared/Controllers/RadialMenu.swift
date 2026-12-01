//
//  RadialMenu.swift
//  Parallax
//
//  The Right Trigger quick menu's rules, on every platform (SSS-21).
//  Kept free of UI and of
//  GameController so they can be tested:
//
//  - RadialMenuCommand: the eight wedges, where they sit and how big they are,
//  - RadialMenuSelector: which wedge a stick picks, with a centre that
//    cancels and some give at the edges,
//  - RightTriggerMenu: a tap of RT fires plasma, a hold opens the menu,
//  - BeamTargeting: which ship a tractor or pressor takes.
//

import CoreGraphics
import Foundation
import NetrekProtocol

/// The quick menu's commands, clockwise from straight up. The four used
/// in a fight sit on the straight directions and are twice the size of the
/// four used once a game, on the diagonals.
enum RadialMenuCommand: String, CaseIterable {
    case tractorOn
    case dockingPermission
    case pressorOn
    case practiceRobot
    case lockStarbasePlanet
    case refit
    case tractorPressorOff
    case coup

    /// The wedge's word.
    var title: String {
        switch self {
        case .tractorOn: return "Tractor"
        case .pressorOn: return "Pressor"
        case .lockStarbasePlanet: return "Lock"
        case .tractorPressorOff: return "Beams Off"
        case .dockingPermission: return "Docking"
        case .practiceRobot: return "Practice"
        case .refit: return "Refit"
        case .coup: return "Coup"
        }
    }

    /// The wedge's icon, the same ones the iPad's More menu uses.
    var systemImage: String {
        switch self {
        case .tractorOn: return "arrow.down.right.and.arrow.up.left"
        case .pressorOn: return "arrow.up.left.and.arrow.down.right"
        case .lockStarbasePlanet: return "scope"
        case .tractorPressorOff: return "xmark.circle"
        case .dockingPermission: return "dock.arrow.down.rectangle"
        case .practiceRobot: return "person.badge.plus"
        case .refit: return "wrench.adjustable"
        case .coup: return "flag"
        }
    }

    /// The classic command it sends.
    var gameCommand: Command {
        switch self {
        case .tractorOn: return .tractorOn
        case .pressorOn: return .pressorOn
        case .lockStarbasePlanet: return .lockStarbasePlanet
        case .tractorPressorOff: return .tractorPressorOff
        case .dockingPermission: return .dockingPermission
        case .practiceRobot: return .practiceRobot
        case .refit: return .refit
        case .coup: return .coup
        }
    }

    /// Whether it acts on a ship or planet, chosen by the aim.
    var needsTarget: Bool {
        switch self {
        case .tractorOn, .pressorOn, .lockStarbasePlanet: return true
        default: return false
        }
    }

    private var isStraight: Bool {
        switch self {
        case .tractorOn, .pressorOn, .lockStarbasePlanet, .tractorPressorOff: return true
        default: return false
        }
    }

    /// The middle of the wedge, in degrees clockwise from straight up.
    var direction: Double {
        Double(Self.allCases.firstIndex(of: self) ?? 0) * 45
    }

    /// How wide the wedge is, in degrees.
    var span: Double { isStraight ? 60 : 30 }

    /// Where to push the stick, for the hints: "up", "down and left".
    var directionName: String {
        switch self {
        case .tractorOn: return "up"
        case .dockingPermission: return "up and right"
        case .pressorOn: return "right"
        case .practiceRobot: return "down and right"
        case .lockStarbasePlanet: return "down"
        case .refit: return "down and left"
        case .tractorPressorOff: return "left"
        case .coup: return "up and left"
        }
    }

    /// Whether `degrees` (clockwise from up) falls in the wedge, widened by
    /// `tolerance` on each side. The start edge belongs to the wedge, the
    /// end edge to the next one.
    func contains(degrees: Double, tolerance: Double) -> Bool {
        var off = (degrees - direction).truncatingRemainder(dividingBy: 360)
        if off < -180 { off += 360 }
        if off >= 180 { off -= 360 }
        let half = span / 2 + tolerance
        return off >= -half && off < half
    }

    /// The wedge at `degrees` clockwise from up.
    static func at(degrees: Double) -> RadialMenuCommand {
        allCases.first { $0.contains(degrees: degrees, tolerance: 0) } ?? .tractorOn
    }
}

/// Which wedge the stick picks while the menu is open.
struct RadialMenuSelector {
    /// A wedge lights once the stick is pushed this far.
    static let pickAt: Float = 0.5
    /// It stays lit down to this; nearer the centre nothing is picked.
    static let cancelBelow: Float = 0.3
    /// A lit wedge holds this many degrees past its edge, so a thumb
    /// resting on a boundary doesn't flicker between two.
    static let edgeTolerance = 8.0

    private(set) var selection: RadialMenuCommand?

    /// A stick already pushed when the menu opened was aiming; it picks
    /// nothing until it comes back to the centre once.
    private var waitsForCentre: Bool

    init(stickX: Float = 0, stickY: Float = 0) {
        waitsForCentre = Self.travel(stickX, stickY) >= Self.cancelBelow
    }

    static func travel(_ x: Float, _ y: Float) -> Float {
        (x * x + y * y).squareRoot()
    }

    /// The stick's direction in degrees clockwise from up (y is up).
    static func degrees(x: Float, y: Float) -> Double {
        var degrees = atan2(Double(x), Double(y)) * 180 / .pi
        if degrees < 0 { degrees += 360 }
        return degrees
    }

    /// The stick moved. Returns true when a new wedge lit, for the rumble.
    @discardableResult
    mutating func update(x: Float, y: Float) -> Bool {
        let travel = Self.travel(x, y)
        guard travel >= Self.cancelBelow else {
            selection = nil
            waitsForCentre = false
            return false
        }
        guard !waitsForCentre else { return false }
        let degrees = Self.degrees(x: x, y: y)
        if let current = selection, current.contains(degrees: degrees, tolerance: Self.edgeTolerance) {
            return false
        }
        // Easing off between the two thresholds keeps what is lit but
        // doesn't light anything new.
        guard travel >= Self.pickAt || selection != nil else { return false }
        let next = RadialMenuCommand.at(degrees: degrees)
        guard next != selection else { return false }
        selection = next
        return true
    }
}

/// The Right Trigger: a tap fires plasma when it comes up, a hold opens the
/// quick menu and letting go runs what is lit. The same on every platform.
struct RightTriggerMenu {
    /// Pressed past this; let go under the lower one. The gap stops a
    /// trigger resting half way from chattering.
    static let pressAbove: Float = 0.5
    static let releaseBelow: Float = 0.3
    /// Held this long, it is a hold: the menu opens and plasma won't fire.
    static let holdToOpen: TimeInterval = 0.25

    enum Event: Equatable {
        case firePlasma
        case opened
        case run(RadialMenuCommand)
        case cancelled
    }

    private var pressedAt: Date?
    private(set) var isOpen = false
    private var selector = RadialMenuSelector()

    /// The lit wedge while the menu is open.
    var selection: RadialMenuCommand? { isOpen ? selector.selection : nil }

    /// Whether the trigger is down, as a tap or a hold.
    var isHeld: Bool { pressedAt != nil }

    /// The trigger moved to `value` (0 to 1).
    mutating func trigger(_ value: Float, at now: Date) -> Event? {
        if value > Self.pressAbove, pressedAt == nil {
            pressedAt = now
            return nil
        }
        guard value < Self.releaseBelow, pressedAt != nil else { return nil }
        defer { reset() }
        guard isOpen else { return .firePlasma }
        return selector.selection.map(Event.run) ?? .cancelled
    }

    /// Called often (the 20 Hz input timer); opens the menu once the
    /// trigger has been held long enough. The stick where it is then
    /// decides whether it is aiming (pushed) or free to pick.
    mutating func tick(at now: Date, stickX: Float = 0, stickY: Float = 0) -> Event? {
        guard let pressedAt, !isOpen, now.timeIntervalSince(pressedAt) >= Self.holdToOpen else { return nil }
        isOpen = true
        selector = RadialMenuSelector(stickX: stickX, stickY: stickY)
        return .opened
    }

    /// The picking stick moved. Returns true when a new wedge lit.
    @discardableResult
    mutating func stickMoved(x: Float, y: Float) -> Bool {
        guard isOpen else { return false }
        return selector.update(x: x, y: y)
    }

    mutating func reset() {
        pressedAt = nil
        isOpen = false
        selector = RadialMenuSelector()
    }
}

/// The line under the menu: what letting go will do.
enum RadialMenuReadout {
    /// `refitBlocked` is why Refit can't open the ship picker here, if it
    /// can't (`RefitRules.availability`).
    static func text(selection: RadialMenuCommand?, target: String?, refitBlocked: String? = nil) -> String {
        guard let selection else { return "Release to cancel" }
        if let target { return "Release: \(selection.title) \(target)" }
        switch selection {
        case .tractorOn, .pressorOn: return "Release: \(selection.title) (no ship near)"
        case .refit:
            if let refitBlocked { return "\(selection.title): \(refitBlocked)" }
            return "Release: \(selection.title) (pick a ship)"
        default: return "Release: \(selection.title)"
        }
    }

    /// "R3 Cruiser (Hawke)": team letter and slot, as Netrek players name
    /// ships, then the class and the player's name.
    static func shipLabel(team: String, slot: Int, shipName: String?, playerName: String) -> String {
        var label = team + NetrekMath.playerLetter(playerId: slot)
        if let shipName { label += " \(shipName)" }
        let name = playerName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { label += " (\(name))" }
        return label
    }
}

// MARK: - Tractor and pressor targets

struct BeamCandidate: Equatable {
    let playerID: Int
    let x: Double
    let y: Double
    let enemy: Bool
}

/// Which ship a controller's tractor or pressor takes. The old rule took
/// whoever was nearest a point 5,000 client units along the aim (half the
/// galaxy), so it nearly always chose a ship far out of range.
enum BeamTargeting {
    /// The classic tractor range (6,000 engine units times the class's
    /// factor), in client units, which are a tenth of the engine's.
    static func range(of ship: ShipType?) -> Double {
        let factor: Double
        switch ship {
        case .scout, .assault: factor = 0.7
        case .destroyer: factor = 0.9
        case .battleship: factor = 1.2
        case .starbase: factor = 1.5
        default: factor = 1.0
        }
        return factor * 600
    }

    /// Ships in range are preferred; with none, the nearest still goes, so
    /// the server can say it is out of range. With an aim, the ship most
    /// nearly along it (the nearer of any in the same line); without one,
    /// the nearest enemy, or the nearest ship.
    static func choose(fromX x: Double, y: Double, aim: CGVector?, range: Double,
                       among candidates: [BeamCandidate]) -> Int? {
        func distance(_ c: BeamCandidate) -> Double { hypot(c.x - x, c.y - y) }
        let inRange = candidates.filter { distance($0) <= range }
        let pool = inRange.isEmpty ? candidates : inRange
        guard !pool.isEmpty else { return nil }

        if let aim, aim.dx != 0 || aim.dy != 0 {
            let aimAngle = atan2(Double(aim.dy), Double(aim.dx))
            let measured = pool.map { candidate -> (BeamCandidate, angle: Double) in
                var off = abs(atan2(candidate.y - y, candidate.x - x) - aimAngle)
                if off > .pi { off = 2 * .pi - off }
                return (candidate, off)
            }
            guard let best = measured.map(\.angle).min() else { return nil }
            return measured
                .filter { $0.angle <= best + LockTargeting.sameLine }
                .min { distance($0.0) < distance($1.0) }?.0.playerID
        }
        let enemies = pool.filter(\.enemy)
        return (enemies.isEmpty ? pool : enemies).min { distance($0) < distance($1) }?.playerID
    }

    /// Every other ship alive and not cloaked, as the client's universe
    /// has them now.
    static func candidates(in universe: Universe = .universe) -> [BeamCandidate] {
        let myTeam = universe.players[safe: universe.me]?.team
        return universe.players
            .filter { !$0.me && $0.slotStatus == .alive && !$0.cloak }
            .map { BeamCandidate(playerID: $0.playerId, x: Double($0.positionX), y: Double($0.positionY),
                                 enemy: $0.team != myTeam) }
    }
}
