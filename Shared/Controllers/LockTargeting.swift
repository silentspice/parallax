//
//  LockTargeting.swift
//  Parallax
//
//  Which planet or starbase a controller's Lock means (SSS-211). The old
//  rule projected a point 5,000 units along the aim and took whatever was
//  nearest that point, so on tvOS, where the left stick is picking the Lock
//  wedge, it aimed down-left unless the right stick was held at the same
//  time, and even then a planet off to one side could beat the one in line.
//
//  Now the target is the one most nearly in the aim's direction, however
//  far away it is. With no aim, the ship's heading stands in for it. Kept
//  free of the universe and the controller so it can be tested.
//

import CoreGraphics
import Foundation
import NetrekProtocol

enum LockTarget: Equatable {
    case planet(Int)
    case player(Int)
}

struct LockCandidate: Equatable {
    let target: LockTarget
    let x: Double
    let y: Double
}

enum LockTargeting {
    /// Targets this close to the ship are passed over while another is
    /// available: the planet being orbited sits at any angle from the aim.
    /// Client units, a little past the engine's orbit distance of 800.
    static let tooCloseToAim = 100.0

    /// Targets within this angle of the best one count as equally in line;
    /// the nearer of them wins, so a planet just behind another in the same
    /// direction isn't picked over it.
    static let sameLine = 0.15 // radians, about 9 degrees

    /// The target most nearly along `aim` from the ship at (`x`, `y`), in
    /// the client's coordinates (Y up). `aim` need not be normalized.
    static func choose(fromX x: Double, y: Double, aim: CGVector,
                       among candidates: [LockCandidate]) -> LockTarget? {
        let aimAngle = atan2(Double(aim.dy), Double(aim.dx))
        guard aim.dx != 0 || aim.dy != 0 else { return nearest(toX: x, y: y, among: candidates) }

        let measured = candidates.map { candidate -> (LockCandidate, angle: Double, distance: Double) in
            let dx = candidate.x - x, dy = candidate.y - y
            var off = abs(atan2(dy, dx) - aimAngle)
            if off > .pi { off = 2 * .pi - off }
            return (candidate, off, (dx * dx + dy * dy).squareRoot())
        }
        let apart = measured.filter { $0.distance > tooCloseToAim }
        let pool = apart.isEmpty ? measured : apart
        guard let best = pool.map(\.angle).min() else { return nil }
        return pool
            .filter { $0.angle <= best + sameLine }
            .min { $0.distance < $1.distance }?.0.target
    }

    static func nearest(toX x: Double, y: Double, among candidates: [LockCandidate]) -> LockTarget? {
        candidates.min {
            hypot($0.x - x, $0.y - y) < hypot($1.x - x, $1.y - y)
        }?.target
    }

    /// The direction a ship heading `radians` points, as Player.direction
    /// stores it (0 is east, counterclockwise, Y up).
    static func heading(_ radians: Double) -> CGVector {
        CGVector(dx: cos(radians), dy: sin(radians))
    }
}

extension LockTargeting {
    /// Every planet, and every starbase but the player's own, as the
    /// client's universe has them now.
    static func candidates(in universe: Universe = .universe) -> [LockCandidate] {
        let planets = universe.planets.map {
            LockCandidate(target: .planet($0.planetId), x: Double($0.positionX), y: Double($0.positionY))
        }
        let starbases = universe.players
            .filter { $0.ship == .starbase && !$0.me && $0.slotStatus == .alive }
            .map { LockCandidate(target: .player($0.playerId), x: Double($0.positionX), y: Double($0.positionY)) }
        return planets + starbases
    }
}
