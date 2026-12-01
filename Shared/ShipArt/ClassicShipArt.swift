//
//  ClassicShipArt.swift
//  Parallax
//
//  The optional Classic ship art: the MacTrek sprites (Federation, Roman,
//  Independent) by Chris and Judith Lukassen, under the Artistic License,
//  and the Gytha sprites (Kazari, Orion) by Pascal Gagnon, under CC BY 2.0
//  France. Both are credited in CreditsView.swift. The pictures live in
//  Shared/ClassicShips.xcassets, unchanged from the classic client.
//

import CoreGraphics
import Foundation
import NetrekProtocol
#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ClassicShipArt: ShipArtProvider {
    /// The asset-catalog image for each atlas key. Federation and
    /// Independent share MacTrek's outline fleet; the Battlecruiser flies
    /// the Cruiser picture through its key.
    static let imageNames: [String: String] = {
        var names: [String: String] = [:]
        let prefixes = [
            "fed": "mactrek-outlinefleet", "ind": "mactrek-outlinefleet",
            "rom": "mactrek-redfleet", "kaz": "kli", "ori": "ori"
        ]
        for (team, prefix) in prefixes {
            for code in ShipArtKey.classCodes {
                names[ShipArtKey.name(teamCode: team, classCode: code)] = "\(prefix)-\(code)"
            }
        }
        return names
    }()

    func sprites() -> [(key: String, image: CGImage?)] {
        ShipArtKey.all.map { key in
            (key: key, image: Self.imageNames[key].flatMap { Self.loadCGImage(named: $0) })
        }
    }

    /// The classic sprites all turn with their heading, the Starbase too.
    func rotatesWithHeading(_ ship: ShipType) -> Bool {
        true
    }

    private static func loadCGImage(named name: String) -> CGImage? {
        #if os(macOS)
        guard let nsImage = NSImage(named: name) else { return nil }
        var rect = NSRect(x: 0, y: 0, width: nsImage.size.width, height: nsImage.size.height)
        return nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #else
        return UIImage(named: name)?.cgImage
        #endif
    }
}
