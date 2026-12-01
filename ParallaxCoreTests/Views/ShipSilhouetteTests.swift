//
//  ShipSilhouetteTests.swift
//  ParallaxCoreTests
//
//  The ship art (SSS-254) has to keep what Netrek players read in a fight:
//  a family of six ships per team, the stripe along the heading, an upright
//  Starbase, size growing with class, and the classic team colours.
//

import NetrekProtocol
import XCTest
import CoreGraphics
@testable import Parallax

final class ShipSilhouetteTests: XCTestCase {

    // MARK: - Classes

    func testEveryClass_HasItsOwnShape_ExceptTheBattlecruiser() {
        XCTAssertEqual(ShipSilhouette(.scout), .scout)
        XCTAssertEqual(ShipSilhouette(.destroyer), .destroyer)
        XCTAssertEqual(ShipSilhouette(.cruiser), .cruiser)
        XCTAssertEqual(ShipSilhouette(.battleship), .battleship)
        XCTAssertEqual(ShipSilhouette(.assault), .assault)
        XCTAssertEqual(ShipSilhouette(.starbase), .starbase)
        XCTAssertEqual(ShipSilhouette(.battlecruiser), .cruiser, "The Battlecruiser flies the Cruiser's shape")
        XCTAssertEqual(Set(ShipType.allCases.map(ShipSilhouette.init)).count, 6)
    }

    func testHulls_AreAllDifferent_AcrossEveryTeamAndClass() {
        let hulls = ShipTint.allCases.flatMap { tint in
            ShipSilhouette.allCases.map { $0.unitPath(.hull, tint: tint) }
        }
        XCTAssertEqual(hulls.count, 30)
        for (index, hull) in hulls.enumerated() {
            for other in hulls[(index + 1)...] {
                XCTAssertNotEqual(hull, other)
            }
        }
    }

    func testSize_GrowsWithClass() {
        let order: [ShipSilhouette] = [.scout, .destroyer, .cruiser, .assault, .battleship, .starbase]
        let scales = order.map(\.classScale)
        XCTAssertEqual(scales, scales.sorted())
        XCTAssertEqual(Set(scales).count, scales.count, "No two classes share a size")
        XCTAssertEqual(scales.last, 1.0)
        XCTAssertGreaterThan(scales.first ?? 0, 0.6, "A Scout must stay big enough to see")
    }

    func testOnlyTheStarbase_StaysUpright() {
        for silhouette in ShipSilhouette.allCases {
            XCTAssertEqual(silhouette.rotatesWithHeading, silhouette != .starbase)
        }
    }

    // MARK: - Geometry

    /// Every team and class, for the geometry checks.
    private var everyShip: [(tint: ShipTint, silhouette: ShipSilhouette)] {
        ShipTint.allCases.flatMap { tint in ShipSilhouette.allCases.map { (tint, $0) } }
    }

    func testEveryLayer_FitsTheUnitSquare() {
        let unit = CGRect(x: -1.01, y: -1.01, width: 2.02, height: 2.02)
        for (tint, silhouette) in everyShip {
            for layer in ShipLayer.allCases {
                let box = silhouette.unitPath(layer, tint: tint).boundingBoxOfPath
                XCTAssertFalse(box.isEmpty, "\(tint) \(silhouette) \(layer) is empty")
                XCTAssertTrue(unit.contains(box), "\(tint) \(silhouette) \(layer) spills out: \(box)")
            }
        }
    }

    func testEveryShip_FillsTheSquareAndIsCentred() {
        for (tint, silhouette) in everyShip {
            let box = silhouette.unitPath(.hull, tint: tint).boundingBoxOfPath
            XCTAssertEqual(max(box.width, box.height), 2, accuracy: 0.03, "\(tint) \(silhouette) is drawn at full size")
            XCTAssertEqual(box.midX, 0, accuracy: 0.03, "\(tint) \(silhouette) is centred along its length")
            XCTAssertEqual(box.midY, 0, accuracy: 0.01, "\(tint) \(silhouette) is symmetric about its heading")
        }
    }

    func testStripe_ShowsTheHeading() {
        // The light stripe runs along the heading line, so a ship's
        // direction reads even when its outline doesn't.
        for (tint, silhouette) in everyShip where silhouette.rotatesWithHeading {
            let stripe = silhouette.unitPath(.stripe, tint: tint).boundingBoxOfPath
            XCTAssertEqual(stripe.midY, 0, accuracy: 0.01, "\(tint) \(silhouette)'s stripe is on the heading line")
            XCTAssertGreaterThan(stripe.width, stripe.height, "\(tint) \(silhouette)'s stripe runs nose to tail")
        }
    }

    func testLayers_SitOnTheHull() {
        for (tint, silhouette) in everyShip {
            let hull = silhouette.unitPath(.hull, tint: tint).boundingBoxOfPath.insetBy(dx: -0.01, dy: -0.01)
            for layer in [ShipLayer.panels, .stripe] {
                let box = silhouette.unitPath(layer, tint: tint).boundingBoxOfPath
                XCTAssertTrue(hull.contains(box), "\(tint) \(silhouette) \(layer) stays on the hull")
            }
        }
    }

    func testPathData_IsRead() {
        let square = ShipSilhouette.path(from: "M0 0 L1 0 C1 0.5 1 1 1 1 L0 1 Z")
        XCTAssertEqual(square.boundingBoxOfPath, CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertTrue(square.contains(CGPoint(x: 0.5, y: 0.5)))
        XCTAssertTrue(ShipSilhouette.path(from: "").isEmpty)
    }

    // MARK: - Team colours

    func testTint_FollowsTheClassicTeamColours() {
        let fed = ShipTint(.federation).rgb
        XCTAssertTrue(fed.red > 0.9 && fed.green > 0.75 && fed.blue < 0.4, "Federation is yellow")
        let rom = ShipTint(.roman).rgb
        XCTAssertTrue(rom.red > 0.9 && rom.green < 0.4 && rom.blue < 0.4, "Roman is red")
        let kaz = ShipTint(.kazari).rgb
        XCTAssertTrue(kaz.green > 0.8 && kaz.red < 0.4 && kaz.blue < 0.5, "Kazari is green")
        let ori = ShipTint(.orion).rgb
        XCTAssertTrue(ori.green > 0.7 && ori.blue > 0.9 && ori.red < 0.4, "Orion is cyan")
        let ind = ShipTint(.independent).rgb
        XCTAssertEqual(ind.red, ind.green, accuracy: 0.06, "Independent is grey")
        XCTAssertEqual(ind.green, ind.blue, accuracy: 0.06, "Independent is grey")
        XCTAssertEqual(ShipTint(.ogg), .independent)
    }

    func testLayers_PanelsDarkerAndStripeLighterThanTheHull() {
        for tint in ShipTint.allCases {
            let brightness = { (layer: ShipLayer) -> CGFloat in
                let value = tint.rgb(for: layer)
                return value.red + value.green + value.blue
            }
            XCTAssertLessThan(brightness(.panels), brightness(.hull))
            XCTAssertGreaterThan(brightness(.stripe), brightness(.hull))
        }
    }

    // MARK: - Sprites

    func testSpriteNames_AreUniqueAndCoverEveryTeamAndShip() {
        let names = ShipSprite.all.map(\.name)
        XCTAssertEqual(names.count, 30)
        XCTAssertEqual(Set(names).count, 30)
        for team in Team.allCases {
            for ship in ShipType.allCases {
                XCTAssertTrue(names.contains(ShipArtKey.name(team: team, ship: ship)), "\(team) \(ship)")
            }
        }
        XCTAssertEqual(ShipArtKey.name(team: .orion, ship: .battlecruiser), "ship-ori-ca")
    }

    func testSprites_FitTheAtlasCells() {
        // TextureAtlas packs 256-point cells, 64 to the atlas, and holds 30
        // ships, 9 planets, the shield ring and the glyphs.
        XCTAssertLessThanOrEqual(ShipSprite.pixelSize, 256)
        XCTAssertLessThanOrEqual(ShipSprite.all.count + 9 + 2, 64)
    }

    func testPlayer_PicksTheSpriteForItsTeamAndShip() {
        let player = Player(playerId: 3)
        XCTAssertTrue(ShipSprite.all.map(\.name).contains(player.imageName))
    }

    func testRasterizedSprite_IsTintedAndPointsRight() throws {
        let image = try XCTUnwrap(ShipSprite.image(.cruiser, tint: .roman, pixels: 64))
        XCTAssertEqual(image.width, 64)
        let pixels = try rgba(image)
        let alpha = { (x: Int, y: Int) in pixels[(y * 64 + x) * 4 + 3] }
        XCTAssertEqual(alpha(0, 0), 0, "Corners stay clear")
        XCTAssertGreaterThan(alpha(32, 32), 200, "The middle is solid")
        // The nose is on the right of the middle row, the tail on the left.
        let row = (0..<64).filter { alpha($0, 32) > 128 }
        let first = try XCTUnwrap(row.first), last = try XCTUnwrap(row.last)
        XCTAssertGreaterThan(last - 32, 32 - first - 3)
        // The hull is red.
        let hull = (10 * 64 + 26) * 4   // on a wing, off the stripe
        if pixels[hull + 3] > 200 {
            XCTAssertGreaterThan(pixels[hull], pixels[hull + 1])
        }
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels
    }
}
