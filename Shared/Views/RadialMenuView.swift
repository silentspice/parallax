//
//  RadialMenuView.swift
//  Parallax
//
//  The Right Trigger quick menu over the map, on Apple TV, the Mac and the
//  iPad (SSS-21). Hold RT, push the
//  right stick toward a command, let go. The ring is sized from the space
//  it is drawn in, and its middle is left clear so the player's ship, and
//  whatever they are about to tractor or lock onto, stays in sight.
//

import SwiftUI

struct RadialMenuView: View {
    @ObservedObject var controllerManager = GameControllerManager.shared

    var body: some View {
        ZStack {
            if controllerManager.radialMenuActive {
                RadialMenuRing(selection: controllerManager.radialMenuSelection,
                               readout: controllerManager.radialMenuReadout)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: controllerManager.radialMenuActive)
        .allowsHitTesting(false)
    }
}

/// The ring itself, kept apart from the manager so previews and
/// screenshots can show any wedge lit.
struct RadialMenuRing: View {
    let selection: RadialMenuCommand?
    let readout: String

    private static let navy = BrandColors.navy
    private static let cyan = BrandColors.cyan

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            // A third of the shorter side: the TV, a Mac window of any
            // size and an iPad either way up all get the same proportions.
            let outer = min(size.width, size.height) * 0.3
            let inner = outer * 0.42
            let center = CGPoint(x: size.width / 2, y: size.height / 2)

            ZStack {
                ForEach(RadialMenuCommand.allCases, id: \.self) { command in
                    let lit = command == selection
                    let wedge = RadialWedge(command: command, innerRadius: inner, outerRadius: outer)
                    wedge
                        .fill(lit ? Self.cyan : Self.navy.opacity(0.78))
                    wedge
                        .stroke(Self.cyan.opacity(lit ? 1 : 0.45), lineWidth: max(1, outer * 0.008))
                    label(command, lit: lit, outer: outer, inner: inner)
                        .position(labelPosition(command, center: center, inner: inner, outer: outer))
                }
                .frame(width: size.width, height: size.height)

                Text(readout)
                    .font(.system(size: max(13, outer * 0.085), weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, outer * 0.08)
                    .padding(.vertical, outer * 0.035)
                    .background(Self.navy.opacity(0.92), in: Capsule())
                    .overlay(Capsule().stroke(Self.cyan.opacity(0.45), lineWidth: 1))
                    .frame(maxWidth: outer * 2.4)
                    .position(x: center.x, y: center.y + outer + outer * 0.16)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(readout)
    }

    private func label(_ command: RadialMenuCommand, lit: Bool, outer: CGFloat, inner: CGFloat) -> some View {
        // The small wedges get smaller words, so "Practice" fits its 30 degrees.
        let scale: CGFloat = command.span >= 60 ? 1 : 0.8
        return VStack(spacing: outer * 0.02) {
            Image(systemName: command.systemImage)
                .font(.system(size: max(12, outer * 0.1 * scale), weight: .semibold))
            Text(command.title)
                .font(.system(size: max(11, outer * 0.085 * scale), weight: lit ? .bold : .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundColor(lit ? Self.navy : .white)
        .frame(width: (outer - inner) * (command.span >= 60 ? 1.1 : 0.95))
    }

    private func labelPosition(_ command: RadialMenuCommand, center: CGPoint, inner: CGFloat, outer: CGFloat) -> CGPoint {
        let radius = (inner + outer) / 2 + (command.span >= 60 ? 0 : (outer - inner) * 0.06)
        let radians = CGFloat(command.direction * .pi / 180)
        return CGPoint(x: center.x + radius * sin(radians), y: center.y - radius * cos(radians))
    }
}

/// One wedge of the ring: an arc band around the centre.
struct RadialWedge: Shape {
    let command: RadialMenuCommand
    let innerRadius: CGFloat
    let outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        // Clockwise from up in the menu is SwiftUI's angle minus 90 degrees.
        let start = Angle.degrees(command.direction - command.span / 2 - 90)
        let end = Angle.degrees(command.direction + command.span / 2 - 90)
        var path = Path()
        path.addArc(center: center, radius: outerRadius, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: center, radius: innerRadius, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}

#if DEBUG
#Preview("Tractor lit") {
    RadialMenuRing(selection: .tractorOn, readout: "Release: Tractor R3 Cruiser (Hawke)")
        .background(Color.black)
}
#endif
