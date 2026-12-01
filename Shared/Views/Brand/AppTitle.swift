//
//  AppTitle.swift
//  Parallax
//
//  The Play menu's title (SSS-399). The studio's package can supply its own wordmark through
//  the single-player provider, drawn with this app's open logo ship. Without one, which is the
//  open build, the title is the app's name in plain type.
//

import SwiftUI
import SinglePlayerAPI

/// What the title shows: the studio's wordmark, or the app's name as plain text.
enum AppTitleContent {
    case studio(AnyView)
    case plain(String)

    /// The provider's wordmark if it has one; else `name`.
    @MainActor
    static func resolve(provider: any SinglePlayerProvider, name: String, still: Bool, showsTagline: Bool) -> AppTitleContent {
        if let wordmark = provider.brandWordmark(ship: .logoShip, still: still, showsTagline: showsTagline) {
            return .studio(wordmark)
        }
        return .plain(name)
    }
}

extension BrandShip {
    /// The logo ship's open outline (ParallaxShipShapes), for a wordmark to draw.
    static var logoShip: BrandShip {
        BrandShip(aspectRatio: ParallaxShip.aspectRatio, hull: AnyShape(ParallaxShipHull()), stripe: AnyShape(ParallaxShipStripe()))
    }
}

struct AppTitle: View {
    @EnvironmentObject var catalog: MissionCatalog

    /// True draws a studio wordmark's ship already in place.
    var still = false
    var showsTagline = true

    var body: some View {
        switch AppTitleContent.resolve(provider: catalog.provider, name: StudioConfig.current.displayName,
                                       still: still, showsTagline: showsTagline) {
        case .studio(let wordmark):
            wordmark
        case .plain(let name):
            Text(name)
                .font(Self.plainFont)
                .fontWeight(.bold)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
        }
    }

    #if os(tvOS)
    private static let plainFont = Font.system(size: 76)
    #elseif os(iOS)
    private static let plainFont = Font.largeTitle
    #else
    private static let plainFont = Font.system(size: 34)
    #endif
}
