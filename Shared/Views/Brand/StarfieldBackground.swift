//
//  StarfieldBackground.swift
//  Parallax
//
//  The menus' background (SSS-249): a navy gradient, a faint radar grid and
//  three star layers drifting left at different speeds, the parallax the app
//  is named for. One TimelineView and one Canvas, no view per star.
//
//  It sits behind the menu screens only. Each platform's root view drops it
//  while a game is on screen, so it costs no frame time in play. With Reduce
//  Motion on it is a still picture.
//

import SwiftUI

struct StarfieldBackground: View {
    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion
    @ObservedObject private var nudge = StarfieldNudge.shared

    var body: some View {
        // 30 frames a second is plenty for stars that move a point or less a frame.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSince(Starfield.epoch)
            let offset = reduceMotion ? .zero : nudge.nudge.offset(at: time)
            Canvas(rendersAsynchronously: true) { context, size in
                Self.draw(in: &context, size: size, time: time, nudge: offset)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private static func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, nudge: CGSize) {
        let bounds = CGRect(origin: .zero, size: size)
        let cornerDistance = hypot(size.width, size.height) / 2
        context.fill(Path(bounds), with: .radialGradient(
            Gradient(colors: [BrandColors.navy, BrandColors.navyDeep]),
            center: CGPoint(x: bounds.midX, y: bounds.midY),
            startRadius: 0,
            endRadius: cornerDistance))

        for (index, layer) in Starfield.layers.enumerated() {
            let shift = CGSize(width: -layer.drift(at: time) + nudge.width * layer.depth,
                               height: nudge.height * layer.depth)
            if index == 0 {
                drawGrid(in: &context, size: size, shift: shift)
            }
            drawStars(of: layer, in: &context, size: size, shift: shift)
        }
    }

    /// Thin cyan lines on the far layer: a radar scope's grid, barely there.
    private static func drawGrid(in context: inout GraphicsContext, size: CGSize, shift: CGSize) {
        let spacing = Starfield.gridSpacing
        var grid = Path()
        var x = shift.width.truncatingRemainder(dividingBy: spacing)
        if x < 0 { x += spacing }
        while x < size.width {
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: size.height))
            x += spacing
        }
        var y = shift.height.truncatingRemainder(dividingBy: spacing)
        if y < 0 { y += spacing }
        while y < size.height {
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
            y += spacing
        }
        context.stroke(grid, with: .color(BrandColors.cyan.opacity(0.05)), lineWidth: 1)
    }

    private static func drawStars(of layer: StarLayer, in context: inout GraphicsContext, size: CGSize, shift: CGSize) {
        let tile = layer.tileSize
        // Tiles start one to the left (and above) so the drift never shows an edge.
        let firstColumn = Int((-shift.width / tile).rounded(.down))
        let firstRow = Int((-shift.height / tile).rounded(.down))
        let columns = Int((size.width / tile).rounded(.up)) + 1
        let rows = Int((size.height / tile).rounded(.up)) + 1
        for column in firstColumn..<(firstColumn + columns) {
            for row in firstRow..<(firstRow + rows) {
                let origin = CGPoint(x: Double(column) * tile + shift.width, y: Double(row) * tile + shift.height)
                for star in layer.stars {
                    let center = CGPoint(x: origin.x + star.x * tile, y: origin.y + star.y * tile)
                    let r = star.radius
                    guard center.x > -r * 4, center.x < size.width + r * 4,
                          center.y > -r * 4, center.y < size.height + r * 4 else { continue }
                    let color = star.isCyan ? BrandColors.cyan : Color.white
                    if layer.depth >= 1 {
                        // Near stars get a soft halo.
                        let halo = CGRect(x: center.x - r * 3, y: center.y - r * 3, width: r * 6, height: r * 6)
                        context.fill(Path(ellipseIn: halo), with: .color(color.opacity(star.brightness * 0.12)))
                    }
                    let dot = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: dot), with: .color(color.opacity(star.brightness)))
                }
            }
        }
    }
}

#Preview {
    StarfieldBackground()
}
