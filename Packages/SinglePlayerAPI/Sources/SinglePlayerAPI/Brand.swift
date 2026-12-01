//
//  Brand.swift
//  SinglePlayerAPI
//
//  The look that belongs to the studio's own build (SSS-399): the cockpit
//  colour values and the Parallax wordmark. The open app names the colour
//  tokens (BrandColors) and shows a plain title; the studio's package can
//  supply the real values and the wordmark through the provider. Nothing
//  here says what the studio's values are.
//

import SwiftUI

/// One colour as red, green and blue between 0 and 1.
public struct BrandRGB: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// From a 0xRRGGBB value.
    public init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

/// The colour values behind the app's tokens. The 0xRRGGBB fields are the values
/// that tests and the difficulty ladder read as numbers.
public struct BrandPalette: Equatable, Sendable {
    // Background
    public var navy: UInt32
    public var navyDeep: UInt32
    // Primary
    public var cyan: UInt32
    public var white: UInt32
    // Meaning
    public var gold: UInt32
    /// The gold star's light and dark edges, around `gold`.
    public var goldHighlight: UInt32
    public var goldDeep: UInt32
    public var orange: UInt32
    public var red: UInt32
    // Ladder metals
    public var bronze: UInt32
    public var silver: UInt32
    public var violet: UInt32
    // The logo ship
    public var hull: UInt32
    public var hullLight: BrandRGB
    public var stripe: UInt32

    public init(navy: UInt32, navyDeep: UInt32, cyan: UInt32, white: UInt32, gold: UInt32, goldHighlight: UInt32, goldDeep: UInt32, orange: UInt32, red: UInt32,
                bronze: UInt32, silver: UInt32, violet: UInt32, hull: UInt32, hullLight: BrandRGB, stripe: UInt32) {
        self.navy = navy
        self.navyDeep = navyDeep
        self.cyan = cyan
        self.white = white
        self.gold = gold
        self.goldHighlight = goldHighlight
        self.goldDeep = goldDeep
        self.orange = orange
        self.red = red
        self.bronze = bronze
        self.silver = silver
        self.violet = violet
        self.hull = hull
        self.hullLight = hullLight
        self.stripe = stripe
    }

    /// The open build's values: dark greys and plain accents, no look of its own.
    public static let neutral = BrandPalette(
        navy: 0x2B2B2E, navyDeep: 0x1A1A1C, cyan: 0x5AA9E6, white: 0xFFFFFF,
        gold: 0xE0B84A, goldHighlight: 0xF0DC9E, goldDeep: 0xB08A30, orange: 0xE08A3C, red: 0xC4524C,
        bronze: 0xA07850, silver: 0xB4B8BD, violet: 0x9A86D6,
        hull: 0x9AA0A6, hullLight: BrandRGB(red: 0.80, green: 0.82, blue: 0.84), stripe: 0xE8EAED)
}

/// The logo ship's shapes, handed to a wordmark from the open app (the outline is open; the
/// composition that uses it is the studio's). `hull` and `stripe` are drawn in the same rect.
public struct BrandShip {
    /// Width over height of the ship.
    public let aspectRatio: CGFloat
    public let hull: AnyShape
    public let stripe: AnyShape

    public init(aspectRatio: CGFloat, hull: AnyShape, stripe: AnyShape) {
        self.aspectRatio = aspectRatio
        self.hull = hull
        self.stripe = stripe
    }
}
