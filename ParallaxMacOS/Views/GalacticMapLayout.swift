//
//  GalacticMapLayout.swift
//  Parallax
//
//  Where the Mac galactic map draws planets, ships and their names
//  (SSS-313). Each planet has a small marker, each ship a dot, always at
//  their true position. A name sits beside its marker or dot: the right
//  first, then the other sides and the corners. A name never moves further
//  than `maxLabelDistance`, because clicks and keys on the map aim at the
//  pointer: a name far from its planet would send the click to empty space.
//  When no spot nearby is clear, the name takes the nearby spot that covers
//  least rather than moving further away.
//

import CoreGraphics

enum GalacticMapLayout {
    /// A name or ship letter to place: the point it belongs to and its size.
    struct Label: Equatable {
        let anchor: CGPoint
        let size: CGSize
    }

    static let markerRadius: CGFloat = 4
    static let shipDotRadius: CGFloat = 2.5
    static let gap: CGFloat = 3
    /// The furthest a name's nearest edge may be from its point: about one
    /// label height.
    static let maxLabelDistance: CGFloat = 20

    static func markerRect(at point: CGPoint) -> CGRect {
        square(around: point, radius: markerRadius)
    }

    static func shipDotRect(at point: CGPoint) -> CGRect {
        square(around: point, radius: shipDotRadius)
    }

    /// One rectangle per planet name, in the order given. Names avoid every
    /// marker and every name placed before them, and stay inside `bounds`.
    static func placePlanetLabels(_ labels: [Label], in bounds: CGRect) -> [CGRect] {
        place(labels, radius: markerRadius, taken: labels.map { markerRect(at: $0.anchor) }, in: bounds)
    }

    /// One rectangle per ship letter, in slot order, so a ship's letter only
    /// depends on ships before it. Letters avoid `occupied` (planet names and
    /// markers), every ship dot and each other, and stay inside `bounds`.
    static func placeShipLabels(_ labels: [Label], avoiding occupied: [CGRect], in bounds: CGRect) -> [CGRect] {
        place(labels, radius: shipDotRadius, taken: occupied + labels.map { shipDotRect(at: $0.anchor) }, in: bounds)
    }

    /// Planets don't move, so their names are laid out once per map size
    /// (and again only if a name changes, such as turning bold).
    final class PlanetLabelCache {
        private(set) var layouts = 0
        private var labels: [Label] = []
        private var bounds: CGRect = .null
        private var rects: [CGRect] = []

        func rects(for labels: [Label], in bounds: CGRect) -> [CGRect] {
            if bounds == self.bounds, labels == self.labels { return rects }
            rects = placePlanetLabels(labels, in: bounds)
            self.labels = labels
            self.bounds = bounds
            layouts += 1
            return rects
        }
    }

    // MARK: - Placing

    private static func place(_ labels: [Label], radius: CGFloat, taken initial: [CGRect],
                              in bounds: CGRect) -> [CGRect] {
        var taken = initial
        var placed: [CGRect] = []
        placed.reserveCapacity(labels.count)
        for label in labels {
            let rect = choose(from: spots(for: label, radius: radius), anchor: label.anchor,
                              own: square(around: label.anchor, radius: radius), taken: taken, in: bounds)
            placed.append(rect)
            taken.append(rect)
        }
        return placed
    }

    /// The eight spots beside a marker of `radius`, best first.
    private static func spots(for label: Label, radius: CGFloat) -> [CGRect] {
        let anchor = label.anchor, size = label.size
        let reach = radius + gap
        let right = anchor.x + reach, left = anchor.x - reach - size.width
        let above = anchor.y - reach - size.height, below = anchor.y + reach
        let middleX = anchor.x - size.width / 2, middleY = anchor.y - size.height / 2
        let origins = [
            CGPoint(x: right, y: middleY), CGPoint(x: left, y: middleY),
            CGPoint(x: middleX, y: above), CGPoint(x: middleX, y: below),
            CGPoint(x: anchor.x + radius, y: above), CGPoint(x: anchor.x + radius, y: below),
            CGPoint(x: anchor.x - radius - size.width, y: above), CGPoint(x: anchor.x - radius - size.width, y: below)
        ]
        return origins.map { CGRect(origin: $0, size: size) }
    }

    /// The first spot that is inside the map and clear. Otherwise the spot,
    /// moved inside the map, that covers least, as long as it stays off its
    /// own marker and within `maxLabelDistance`.
    private static func choose(from spots: [CGRect], anchor: CGPoint, own: CGRect,
                               taken: [CGRect], in bounds: CGRect) -> CGRect {
        func isClear(_ spot: CGRect) -> Bool {
            bounds.contains(spot) && !taken.contains { overlap(spot, $0) > 0 }
        }
        if let clear = spots.first(where: isClear) {
            return clear
        }
        var best: CGRect?
        var bestCover = CGFloat.infinity
        for spot in spots {
            let inside = moved(spot, into: bounds)
            guard overlap(inside, own) == 0, distance(from: anchor, to: inside) <= maxLabelDistance else { continue }
            let cover = taken.reduce(0) { $0 + overlap(inside, $1) }
            if cover < bestCover {
                best = inside
                bestCover = cover
            }
        }
        return best ?? spots[0]
    }

    // MARK: - Geometry

    private static func square(around point: CGPoint, radius: CGFloat) -> CGRect {
        CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let shared = a.intersection(b)
        return shared.isNull ? 0 : shared.width * shared.height
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }

    private static func moved(_ rect: CGRect, into bounds: CGRect) -> CGRect {
        var result = rect
        result.origin.x = min(max(rect.minX, bounds.minX), bounds.maxX - rect.width)
        result.origin.y = min(max(rect.minY, bounds.minY), bounds.maxY - rect.height)
        return result
    }
}
