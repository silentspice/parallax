//
//  ShipArtSetTests.swift
//  ParallaxCoreTests
//
//  The Ship art setting: Parallax by default, and in either set every
//  team's every ship has a picture in the texture atlas under the same key.
//

import CoreGraphics
import Metal
import NetrekProtocol
import XCTest
@testable import Parallax

final class ShipArtSetTests: XCTestCase {

    // MARK: - The setting

    func testDefault_IsParallax() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ShipArtSetTests"))
        defaults.removePersistentDomain(forName: "ShipArtSetTests")
        XCTAssertEqual(ShipArtSet.defaultSet, .parallax)
        XCTAssertEqual(ShipArtSet.current(in: defaults), .parallax)
    }

    func testTheStoredChoice_IsRead() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ShipArtSetTests"))
        defer { defaults.removePersistentDomain(forName: "ShipArtSetTests") }
        defaults.set("classic", forKey: ShipArtSet.storageKey)
        XCTAssertEqual(ShipArtSet.current(in: defaults), .classic)
        defaults.set("something-else", forKey: ShipArtSet.storageKey)
        XCTAssertEqual(ShipArtSet.current(in: defaults), .parallax, "An unknown value falls back to the default")
    }

    func testThereAreTwoSets_WithTheirSettingsNames() {
        XCTAssertEqual(ShipArtSet.allCases, [.parallax, .classic])
        XCTAssertEqual(ShipArtSet.parallax.title, "Parallax")
        XCTAssertEqual(ShipArtSet.classic.title, "Classic (MacTrek and Gytha)")
    }

    // MARK: - Keys

    func testKeys_CoverEveryTeamAndShip() {
        let keys = Set(ShipArtKey.all)
        XCTAssertEqual(ShipArtKey.all.count, 30)
        XCTAssertEqual(keys.count, 30)
        for team in Team.allCases {
            for ship in ShipType.allCases {
                XCTAssertTrue(keys.contains(ShipArtKey.name(team: team, ship: ship)), "\(team) \(ship)")
            }
        }
    }

    func testPlayer_AsksForTheSetIndependentKey() {
        let player = Player(playerId: 3)
        XCTAssertTrue(ShipArtKey.all.contains(player.imageName))
    }

    // MARK: - Every set covers every key

    func testEverySet_HasAPictureForEveryKey() {
        for set in ShipArtSet.allCases {
            let sprites = set.provider.sprites()
            XCTAssertEqual(Set(sprites.map(\.key)), Set(ShipArtKey.all), "\(set)")
            for sprite in sprites {
                XCTAssertNotNil(sprite.image, "\(set) has no picture for \(sprite.key)")
            }
        }
    }

    func testClassic_UsesTheRestoredMacTrekAndGythaImages() {
        XCTAssertEqual(ClassicShipArt.imageNames[ShipArtKey.name(team: .federation, ship: .scout)],
                       "mactrek-outlinefleet-sc")
        XCTAssertEqual(ClassicShipArt.imageNames[ShipArtKey.name(team: .independent, ship: .starbase)],
                       "mactrek-outlinefleet-sb")
        XCTAssertEqual(ClassicShipArt.imageNames[ShipArtKey.name(team: .roman, ship: .assault)],
                       "mactrek-redfleet-as")
        XCTAssertEqual(ClassicShipArt.imageNames[ShipArtKey.name(team: .kazari, ship: .battlecruiser)], "kli-ca")
        XCTAssertEqual(ClassicShipArt.imageNames[ShipArtKey.name(team: .orion, ship: .battleship)], "ori-bb")
        // All 24 restored pictures are used.
        XCTAssertEqual(Set(ClassicShipArt.imageNames.values).count, 24)
    }

    func testEveryTeamAndShip_ResolvesToAnAtlasEntry_InBothSets() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice(), "Metal is needed to build the atlas")
        for set in ShipArtSet.allCases {
            let atlas = try XCTUnwrap(TextureAtlas(device: device, shipArt: set.provider))
            for team in Team.allCases {
                for ship in ShipType.allCases {
                    let key = ShipArtKey.name(team: team, ship: ship)
                    XCTAssertNotNil(atlas.entry(for: key), "\(set): \(team) \(ship) (\(key))")
                }
            }
            XCTAssertNotNil(atlas.entry(for: "planet-empty"), "\(set): planets still load")
            XCTAssertNotNil(atlas.entry(for: "_shield_ring"), "\(set): the shield ring still loads")
        }
    }

    // MARK: - Rotation

    func testStarbaseRotation_IsAPropertyOfTheSet() {
        // The Parallax Starbase is round and stays upright; the classic
        // Starbase sprites turn with their heading, as they always did.
        let parallax = ShipArtSet.parallax.provider
        let classic = ShipArtSet.classic.provider
        XCTAssertFalse(parallax.rotatesWithHeading(.starbase))
        XCTAssertTrue(classic.rotatesWithHeading(.starbase))
        for ship in ShipType.allCases where ship != .starbase {
            XCTAssertTrue(parallax.rotatesWithHeading(ship), "Parallax \(ship)")
            XCTAssertTrue(classic.rotatesWithHeading(ship), "Classic \(ship)")
        }
    }
}
