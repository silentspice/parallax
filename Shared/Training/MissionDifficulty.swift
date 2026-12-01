//
//  MissionDifficulty.swift
//  Parallax
//
//  Each tier's colour is its training-ladder metal (SSS-251). The tiers
//  themselves live in the SinglePlayerAPI package (SSS-334).
//

import SwiftUI
import SinglePlayerAPI

extension MissionDifficulty {
    /// The tier's ladder metal: the one place difficulty gets a colour.
    var color: Color {
        Color(hex: metalHex)
    }

    /// Bronze, silver, gold, violet, the frames of the ladder badges.
    var metalHex: UInt32 {
        switch self {
        case .beginner: return BrandColors.Hex.bronze
        case .intermediate: return BrandColors.Hex.silver
        case .advanced: return BrandColors.Hex.gold
        case .expert: return BrandColors.Hex.violet
        }
    }
}
