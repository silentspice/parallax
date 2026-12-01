//
//  BrandColors.swift
//  Parallax
//
//  The colour tokens (SSS-251). Views take their
//  colours from here rather than from system colours. The token names are open; their values
//  come from the theme (SSS-399): the studio's package supplies its cockpit palette, and
//  without it the values are neutral greys and plain accents (BrandPalette.neutral).
//  Difficulty uses the training-ladder metals.
//

import SwiftUI
import SinglePlayerAPI

enum BrandColors {
    /// The table's values as 0xRRGGBB, for anything that needs the number
    /// (tests, and the difficulty mapping).
    enum Hex {
        static let navy: UInt32 = BrandTheme.current.navy
        static let navyDeep: UInt32 = BrandTheme.current.navyDeep
        static let cyan: UInt32 = BrandTheme.current.cyan
        static let white: UInt32 = BrandTheme.current.white
        static let gold: UInt32 = BrandTheme.current.gold
        static let goldHighlight: UInt32 = BrandTheme.current.goldHighlight
        static let goldDeep: UInt32 = BrandTheme.current.goldDeep
        static let orange: UInt32 = BrandTheme.current.orange
        static let red: UInt32 = BrandTheme.current.red
        static let bronze: UInt32 = BrandTheme.current.bronze
        static let silver: UInt32 = BrandTheme.current.silver
        static let violet: UInt32 = BrandTheme.current.violet
    }

    // MARK: - Background

    /// The background's centre.
    static let navy = Color(hex: Hex.navy)
    /// The background's corners.
    static let navyDeep = Color(hex: Hex.navyDeep)

    // MARK: - Primary

    /// Primary, interactive, rings, glows.
    static let cyan = Color(hex: Hex.cyan)
    /// Text.
    static let white = Color(hex: Hex.white)

    // MARK: - Meaning

    /// Honours: stars, earned badges, Flawless.
    static let gold = Color(hex: Hex.gold)
    /// The gold star's light edge, and its dark edge.
    static let goldHighlight = Color(hex: Hex.goldHighlight)
    static let goldDeep = Color(hex: Hex.goldDeep)
    /// Danger, torpedoes, damage.
    static let orange = Color(hex: Hex.orange)
    /// Enemy territory.
    static let red = Color(hex: Hex.red)

    // MARK: - Ladder metals (difficulty)

    /// Beginner, the Basic Training frame.
    static let bronze = Color(hex: Hex.bronze)
    /// Intermediate, the Combat Ready frame.
    static let silver = Color(hex: Hex.silver)
    /// Expert, the Expert Tactician glow. Advanced is `gold`.
    static let violet = Color(hex: Hex.violet)

    // MARK: - The logo ship

    /// The logo ship's hull.
    static let hull = Color(hex: BrandTheme.current.hull)
    /// The hull's lit nose.
    static let hullLight = Color(red: BrandTheme.current.hullLight.red, green: BrandTheme.current.hullLight.green,
                                 blue: BrandTheme.current.hullLight.blue)
    /// The logo ship's stripe.
    static let stripe = Color(hex: BrandTheme.current.stripe)
}

extension Color {
    /// A colour from a 0xRRGGBB value, as the design doc writes them.
    init(hex: UInt32) {
        let rgb = BrandRGB(hex: hex)
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
