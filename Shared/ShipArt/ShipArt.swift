//
//  ShipArt.swift
//  Parallax
//
//  The one optional look setting: which ship pictures the game map draws.
//  Parallax is our own art (ShipSilhouettes.swift) and the default. Classic
//  is the MacTrek and Gytha sprites that veteran players know
//  (ClassicShipArt.swift, Shared/ClassicShips.xcassets). The set also picks
//  every ship picture outside the map (GameShipPicture). The rest of the
//  look (cards, colours, badges) is always Parallax.
//
//  The game asks for a ship by a key that is the same in every set
//  (ShipArtKey). Each set hands TextureAtlas its pictures under those keys,
//  so the renderer never needs to know which set is on.
//

import CoreGraphics
import Foundation
import NetrekProtocol

/// The ship art the game map draws. Stored per device, not synced.
enum ShipArtSet: String, CaseIterable, Identifiable {
    case parallax
    case classic

    /// The UserDefaults (and @AppStorage) key.
    static let storageKey = "shipArtSet"

    /// Everyone starts on the new art.
    static let defaultSet: ShipArtSet = .parallax

    /// The set chosen in Settings, or the default.
    static var current: ShipArtSet {
        current(in: .standard)
    }

    static func current(in defaults: UserDefaults) -> ShipArtSet {
        defaults.string(forKey: storageKey).flatMap(ShipArtSet.init(rawValue:)) ?? defaultSet
    }

    var id: String { rawValue }

    /// The name in the Settings picker.
    var title: String {
        switch self {
        case .parallax: return "Parallax"
        case .classic: return "Classic (MacTrek and Gytha)"
        }
    }

    /// The name where space is short, such as the Ships page.
    var shortTitle: String {
        switch self {
        case .parallax: return "Parallax"
        case .classic: return "Classic"
        }
    }

    /// Where the set's pictures come from. This is the one place that
    /// names the providers.
    var provider: ShipArtProvider {
        switch self {
        case .parallax: return ParallaxShipArt()
        case .classic: return ClassicShipArt()
        }
    }
}

/// One set of ship pictures for the texture atlas.
protocol ShipArtProvider {
    /// Every picture in the set, under its ShipArtKey. A nil image is a
    /// picture that failed to load or draw.
    func sprites() -> [(key: String, image: CGImage?)]

    /// Whether this ship turns with its heading on the map.
    func rotatesWithHeading(_ ship: ShipType) -> Bool
}

/// The atlas key for a team's ship, the same in every art set. Ogg flies
/// as Independent and the Battlecruiser as a Cruiser, as they always have
/// in this client, so there are 5 teams times 6 classes.
enum ShipArtKey {
    /// Team codes, one per drawn team colour.
    static let teamCodes = ["fed", "rom", "kaz", "ori", "ind"]

    /// Class codes, after the classic two-letter class names.
    static let classCodes = ["sc", "dd", "ca", "bb", "as", "sb"]

    static func teamCode(_ team: Team) -> String {
        switch team {
        case .federation: return "fed"
        case .roman: return "rom"
        case .kazari: return "kaz"
        case .orion: return "ori"
        case .independent, .ogg: return "ind"
        }
    }

    static func classCode(_ ship: ShipType) -> String {
        switch ship {
        case .scout: return "sc"
        case .destroyer: return "dd"
        case .cruiser, .battlecruiser: return "ca"
        case .battleship: return "bb"
        case .assault: return "as"
        case .starbase: return "sb"
        }
    }

    static func name(team: Team, ship: ShipType) -> String {
        name(teamCode: teamCode(team), classCode: classCode(ship))
    }

    static func name(teamCode: String, classCode: String) -> String {
        "ship-\(teamCode)-\(classCode)"
    }

    /// Every key the atlas must hold.
    static var all: [String] {
        teamCodes.flatMap { team in classCodes.map { name(teamCode: team, classCode: $0) } }
    }
}
