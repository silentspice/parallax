//
//  CockpitCard.swift
//  Parallax
//
//  The cockpit look's menu cards (SSS-250): dark navy glass with a thin cyan rim, in place of the white and
//  grey system cards. Buttons use CockpitCardButtonStyle; rows that only hold
//  controls (Skirmish choices, Settings) use .cockpitCard(). On Apple TV the
//  focused card glows cyan and grows slightly, in place of the white plate,
//  and the focus engine moves between cards as before. Menus only: nothing
//  here is drawn during a game.
//

import SwiftUI

/// Sizes shared by every card, so they line up from screen to screen.
enum CockpitCardMetrics {
    #if os(tvOS)
    static let cornerRadius: CGFloat = 20
    static let focusScale: CGFloat = 1.04
    #else
    static let cornerRadius: CGFloat = 14
    static let focusScale: CGFloat = 1
    #endif

    /// The rim's opacity: dim when locked, brighter when focused or pointed at.
    static func rimOpacity(isEnabled: Bool, isHighlighted: Bool) -> Double {
        if !isEnabled { return 0.2 }
        return isHighlighted ? 1 : 0.45
    }
}

/// The card itself: navy glass, a cyan rim, and a cyan glow when focused.
struct CockpitCardBackground: View {
    var isEnabled = true
    var isHighlighted = false
    var isFocused = false
    var isPressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: CockpitCardMetrics.cornerRadius, style: .continuous)
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(LinearGradient(colors: [BrandColors.navy.opacity(0.78), BrandColors.navyDeep.opacity(0.86)],
                                      startPoint: .top, endPoint: .bottom))
            if isPressed || isFocused {
                shape.fill(BrandColors.cyan.opacity(isPressed ? 0.16 : 0.08))
            }
            shape.strokeBorder(BrandColors.cyan.opacity(CockpitCardMetrics.rimOpacity(
                isEnabled: isEnabled, isHighlighted: isHighlighted || isFocused)),
                               lineWidth: isFocused ? 2 : 1)
        }
        .compositingGroup()
        .shadow(color: BrandColors.cyan.opacity(isFocused ? 0.6 : 0), radius: isFocused ? 18 : 0)
        .environment(\.colorScheme, .dark)
    }
}

/// A menu row as a cockpit card. The label supplies its own layout; the
/// style adds the padding, the card and the focus glow.
struct CockpitCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CockpitCardButton(configuration: configuration)
    }

    private struct CockpitCardButton: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.isFocused) private var isFocused
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(BrandColors.white)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    CockpitCardBackground(isEnabled: isEnabled, isHighlighted: isHovered,
                                          isFocused: isFocused, isPressed: configuration.isPressed)
                }
                .contentShape(RoundedRectangle(cornerRadius: CockpitCardMetrics.cornerRadius, style: .continuous))
                // Dark text colours on the navy card in any appearance.
                .environment(\.colorScheme, .dark)
                .scaleEffect(isFocused ? CockpitCardMetrics.focusScale : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isFocused)
                #if !os(tvOS)
                .onHover { isHovered = $0 }
                #endif
        }
    }
}

extension ButtonStyle where Self == CockpitCardButtonStyle {
    /// Navy glass with a cyan rim (SSS-250).
    static var cockpitCard: CockpitCardButtonStyle { CockpitCardButtonStyle() }
}

private struct CockpitCardModifier: ViewModifier {
    let verticalPadding: CGFloat
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 20)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { CockpitCardBackground(isFocused: isFocused) }
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// A card around rows that hold their own controls (pickers, toggles).
    /// Screens short of height (Skirmish on Apple TV) pass a smaller
    /// vertical padding. A card that takes focus itself (the Ships page on
    /// Apple TV) passes isFocused for the glow.
    func cockpitCard(verticalPadding: CGFloat = 14, isFocused: Bool = false) -> some View {
        modifier(CockpitCardModifier(verticalPadding: verticalPadding, isFocused: isFocused))
    }
}

// MARK: - Row icons

/// The Play menu's row icons, in cyan with a soft glow, echoing the badges:
/// the rank chevron, a radar ring, targeting brackets and a planet in orbit.
struct CockpitIcon: View {
    enum Kind {
        case chevron, radar, brackets, planet
    }

    let kind: Kind
    @ScaledMetric(relativeTo: .title2) private var size: CGFloat = 30

    var body: some View {
        let line = max(1.5, size * 0.075)
        let stroke = StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)
        ZStack {
            switch kind {
            case .chevron:
                ChevronShape().stroke(BrandColors.cyan, style: StrokeStyle(lineWidth: line * 1.6,
                                                                          lineCap: .round, lineJoin: .round))
            case .radar:
                RadarShape().stroke(BrandColors.cyan, style: stroke)
                Circle().fill(BrandColors.cyan).frame(width: line * 2, height: line * 2)
            case .brackets:
                BracketsShape().stroke(BrandColors.cyan, style: stroke)
                Circle().fill(BrandColors.cyan).frame(width: line * 2, height: line * 2)
            case .planet:
                PlanetShape().stroke(BrandColors.cyan, style: stroke)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: BrandColors.cyan.opacity(0.6), radius: size * 0.12)
        .accessibilityHidden(true)
    }
}

/// One bold rank chevron, as on Basic Training.
private struct ChevronShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: point(0.18, 0.68, in: rect))
        path.addLine(to: point(0.5, 0.34, in: rect))
        path.addLine(to: point(0.82, 0.68, in: rect))
        return path
    }
}

/// Two radar rings and a sweep line.
private struct RadarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.46
        path.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
        let inner = radius * 0.52
        path.addEllipse(in: CGRect(x: centre.x - inner, y: centre.y - inner, width: inner * 2, height: inner * 2))
        path.move(to: centre)
        path.addLine(to: CGPoint(x: centre.x + radius * 0.707, y: centre.y - radius * 0.707))
        return path
    }
}

/// Four corner brackets around a target.
private struct BracketsShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let inset: CGFloat = 0.1
        let arm: CGFloat = 0.26
        for (x, y) in [(inset, inset), (1 - inset, inset), (inset, 1 - inset), (1 - inset, 1 - inset)] {
            let dx = x < 0.5 ? arm : -arm
            let dy = y < 0.5 ? arm : -arm
            path.move(to: point(x + dx, y, in: rect))
            path.addLine(to: point(x, y, in: rect))
            path.addLine(to: point(x, y + dy, in: rect))
        }
        return path
    }
}

/// A planet with a tilted orbit line around it.
private struct PlanetShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.24
        path.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
        let orbit = CGRect(x: -rect.width * 0.48, y: -rect.height * 0.17, width: rect.width * 0.96, height: rect.height * 0.34)
        path.addPath(Path(ellipseIn: orbit),
                     transform: CGAffineTransform(rotationAngle: -.pi / 9).concatenating(
                        CGAffineTransform(translationX: centre.x, y: centre.y)))
        return path
    }
}

private func point(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
    CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
}

#Preview {
    VStack(spacing: 16) {
        Button {} label: {
            HStack(spacing: 16) {
                CockpitIcon(kind: .radar)
                Text("Missions").font(.title2).fontWeight(.semibold)
            }
        }
        .buttonStyle(.cockpitCard)
        Button {} label: { Text("Locked") }
            .buttonStyle(.cockpitCard)
            .disabled(true)
    }
    .padding()
    .background(BrandColors.navyDeep)
}
