//
//  BadgeViews.swift
//  Parallax
//
//  Badges and stars inside the app (SSS-252). BadgeImage draws one of the Game Center badges from the asset
//  catalog; GoldStars draws the Perfectionist badge's gold stars as vectors.
//  Menus and the results screen only: nothing here is drawn during a game.
//

import SwiftUI
import SinglePlayerAPI

/// A five-pointed star with softly rounded joins.
struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.04)
        let outer = min(rect.width, rect.height) / 2
        let inner = outer * 0.46
        var path = Path()
        for i in 0..<10 {
            let radius = i.isMultiple(of: 2) ? outer : inner
            let angle = -Double.pi / 2 + Double(i) * .pi / 5
            let point = CGPoint(x: centre.x + CGFloat(cos(angle)) * radius,
                                y: centre.y + CGFloat(sin(angle)) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// One gold star, styled like the Perfectionist badge's: a light-to-deep gold
/// gradient with a soft glow. An empty star is a dim outline.
struct GoldStar: View {
    var filled = true
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            if filled {
                StarShape()
                    .fill(LinearGradient(colors: [BrandColors.goldHighlight, BrandColors.gold, BrandColors.goldDeep],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(StarShape().stroke(BrandColors.goldHighlight.opacity(0.7), lineWidth: size / 24))
                    .shadow(color: BrandColors.gold.opacity(0.6), radius: size / 4)
            } else {
                StarShape()
                    .stroke(BrandColors.gold.opacity(0.35), lineWidth: size / 14)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Three stars, `count` of them gold.
struct GoldStars: View {
    let count: Int
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: size / 6) {
            ForEach(1...3, id: \.self) { GoldStar(filled: $0 <= count, size: size) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) of 3 stars")
    }
}

/// A Game Center badge. Locked shows it grey and dim. With `shine`, a short
/// gold sweep crosses it once when it appears (skipped under Reduce Motion).
struct BadgeImage: View {
    let badge: MissionBadge
    var size: CGFloat = 44
    var locked = false
    var shine = false
    /// Rows that already say what the badge is hide it from VoiceOver.
    var decorative = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep: CGFloat = -1

    var body: some View {
        Image(badge.assetName)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .clipShape(Circle())
            .saturation(locked ? 0 : 1)
            .opacity(locked ? 0.35 : 1)
            .overlay { if shine && !reduceMotion { shineBand } }
            .overlay { if shine { Circle().strokeBorder(BrandColors.gold.opacity(0.8), lineWidth: max(1, size / 60)) } }
            .shadow(color: shine ? BrandColors.gold.opacity(0.6) : .clear, radius: size / 8)
            .frame(width: size, height: size)
            .accessibilityHidden(decorative)
            .accessibilityLabel("Badge: \(badge.title)")
            .onAppear {
                guard shine, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).delay(0.3)) { sweep = 1.5 }
            }
    }

    /// A soft diagonal gold-white band, clipped to the badge's circle.
    private var shineBand: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            LinearGradient(colors: [.clear, BrandColors.goldHighlight.opacity(0.75), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: width * 0.45, height: width * 1.6)
                .rotationEffect(.degrees(25))
                .offset(x: width * sweep - width * 0.1, y: -width * 0.3)
                .blendMode(.plusLighter)
        }
        .clipShape(Circle())
        .allowsHitTesting(false)
    }
}
