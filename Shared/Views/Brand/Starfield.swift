//
//  Starfield.swift
//  Parallax
//
//  The menus' layered starfield (SSS-249), as data: seeded star layers that
//  drift left at different speeds, near ones faster, and the focus nudge
//  that shifts them on Apple TV. StarfieldBackground draws it. Everything
//  here is pure, tested in StarfieldTests.
//

import CoreGraphics
import Foundation

/// SplitMix64: a small, fast generator that gives the same numbers for the
/// same seed on every device and every launch.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// One star, placed in its layer's square tile.
struct Star: Equatable {
    /// Position in the tile, 0..<1 on each axis.
    var x: Double
    var y: Double
    /// In points.
    var radius: Double
    /// Opacity, 0...1.
    var brightness: Double
    /// A few stars are tinted cyan rather than white.
    var isCyan: Bool
}

/// A layer of stars. The layer is one square tile repeated across the
/// screen, so star density is the same on a TV and in a Mac window. Each
/// layer has its own tile size, so the repeats never line up.
struct StarLayer: Equatable {
    /// The tile's side, in points.
    let tileSize: Double
    /// Leftward drift, in points per second.
    let speed: Double
    /// 0 is the far layer, 1 the near one. Scales the focus nudge.
    let depth: Double
    let stars: [Star]

    /// How far the layer has drifted at `time` seconds, wrapped to one tile.
    func drift(at time: TimeInterval) -> Double {
        let distance = (speed * time).truncatingRemainder(dividingBy: tileSize)
        return distance < 0 ? distance + tileSize : distance
    }
}

enum Starfield {
    /// The same sky every launch.
    static let seed: UInt64 = 0x0053_5353_0249

    /// Far to near. The far layer also carries the radar grid.
    static let layers: [StarLayer] = makeLayers(seed: seed)

    /// The radar grid's spacing, in points. It drifts with the far layer.
    static let gridSpacing: Double = 160

    /// The near layer's drift. At 16 points a second a star takes a minute
    /// to cross even a 1024 point wide iPad, and two on a TV.
    static let nearSpeed: Double = 16

    /// How far, in points, one step of Apple TV focus nudges the near layer.
    static let nudgeStep: CGFloat = 6

    /// When the starfield's clock started; drift is measured from here, so a
    /// launch always opens on the same sky.
    static let epoch = Date()

    static func makeLayers(seed: UInt64) -> [StarLayer] {
        var rng = SeededGenerator(seed: seed)
        // (tile, speed, depth, count, radius range, brightness range, cyan share)
        let specs: [(Double, Double, Double, Int, ClosedRange<Double>, ClosedRange<Double>, Double)] = [
            (700, nearSpeed * 0.2, 0.0, 110, 0.5...0.9, 0.20...0.45, 0.15),
            (900, nearSpeed * 0.5, 0.5, 45, 0.8...1.3, 0.35...0.65, 0.25),
            (1100, nearSpeed, 1.0, 16, 1.2...2.0, 0.60...0.95, 0.30),
        ]
        return specs.map { tile, speed, depth, count, radius, brightness, cyanShare in
            let stars = (0..<count).map { _ in
                Star(
                    x: Double.random(in: 0..<1, using: &rng),
                    y: Double.random(in: 0..<1, using: &rng),
                    radius: Double.random(in: radius, using: &rng),
                    brightness: Double.random(in: brightness, using: &rng),
                    isCyan: Double.random(in: 0..<1, using: &rng) < cyanShare
                )
            }
            return StarLayer(tileSize: tile, speed: speed, depth: depth, stars: stars)
        }
    }

    /// The nudge for a focused row on the Play menu: rows below the middle
    /// push the layers down, rows above push them up, so each focus move
    /// nudges the sky in the direction of the move.
    static func nudgeTarget(focusedIndex: Int, count: Int) -> CGSize {
        let middle = CGFloat(max(count - 1, 0)) / 2
        return CGSize(width: 0, height: (CGFloat(focusedIndex) - middle) * nudgeStep)
    }
}

/// An eased move of the starfield from one nudge offset to another.
struct FocusNudge: Equatable {
    var from: CGSize = .zero
    var to: CGSize = .zero
    /// Seconds since Starfield.epoch when the move began.
    var start: TimeInterval = 0

    static let duration: TimeInterval = 0.6

    /// The offset at `time`, easing out from `from` to `to`.
    func offset(at time: TimeInterval) -> CGSize {
        let progress = min(max((time - start) / Self.duration, 0), 1)
        let eased = CGFloat(1 - pow(1 - progress, 3))
        return CGSize(width: from.width + (to.width - from.width) * eased,
                      height: from.height + (to.height - from.height) * eased)
    }

    /// A new move toward `target` that starts from wherever this one is at `time`.
    func retargeted(to target: CGSize, at time: TimeInterval) -> FocusNudge {
        FocusNudge(from: offset(at: time), to: target, start: time)
    }
}

/// The Play menu sets the nudge; the starfield behind it reads it.
final class StarfieldNudge: ObservableObject {
    static let shared = StarfieldNudge()

    @Published private(set) var nudge = FocusNudge()

    func move(to target: CGSize) {
        guard target != nudge.to else { return }
        nudge = nudge.retargeted(to: target, at: Date().timeIntervalSince(Starfield.epoch))
    }
}
