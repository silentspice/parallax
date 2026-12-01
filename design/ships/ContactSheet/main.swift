//
//  main.swift
//  ContactSheet
//
//  Draws every ship class in every team colour, at in-game size and at 4x,
//  from the app's own silhouette code (Shared/Views/Brand/ShipSilhouettes.swift).
//  Build and run it with design/ships/render_contact_sheet.sh.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let output = arguments.count > 1 ? arguments[1] : "ships-contact-sheet.png"
/// The in-game sizes: a ship on a small Mac window, and on a Retina one.
let gameSizes = [32, 64]
let zoom = 4
let gap = 16
let heading = CGFloat.pi / 6   // each small ship is also shown turned 30 degrees

let columns = ShipSilhouette.allCases
let rows = ShipTint.allCases
let large = gameSizes[0] * zoom
let cellWidth = large + gap + gameSizes.reduce(0, +) + gap * gameSizes.count
let cellHeight = large + gap
let width = gap + columns.count * (cellWidth + gap)
let height = gap * 2 + rows.count * (cellHeight + gap)

let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
guard let sheet = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
    fatalError("no context")
}
// The tactical map's backdrop is black with stars; the menus are navy.
sheet.setFillColor(CGColor(srgbRed: 0.02, green: 0.04, blue: 0.09, alpha: 1))
sheet.fill(CGRect(x: 0, y: 0, width: width, height: height))

/// Draws the sprite the way the GPU does: the 160-pixel texture, scaled
/// with plain linear filtering and no mipmaps.
func drawSprite(_ image: CGImage, at origin: CGPoint, side: Int, rotation: CGFloat) {
    sheet.saveGState()
    sheet.interpolationQuality = .low
    sheet.translateBy(x: origin.x + CGFloat(side) / 2, y: origin.y + CGFloat(side) / 2)
    sheet.rotate(by: rotation)
    sheet.draw(image, in: CGRect(x: -side / 2, y: -side / 2, width: side, height: side))
    sheet.restoreGState()
}

for (row, tint) in rows.enumerated() {
    for (column, silhouette) in columns.enumerated() {
        guard let image = ShipSprite.image(silhouette, tint: tint) else { continue }
        let left = gap + column * (cellWidth + gap)
        let bottom = height - gap - (row + 1) * (cellHeight + gap)
        // 4x the small in-game size, drawn as vectors so the shape is clear.
        sheet.saveGState()
        sheet.translateBy(x: CGFloat(left), y: CGFloat(bottom))
        ShipSprite.draw(silhouette, tint: tint, in: sheet, side: CGFloat(large))
        sheet.restoreGState()
        var x = left + large + gap
        for side in gameSizes {
            // Upright at the top of the cell, turned underneath.
            drawSprite(image, at: CGPoint(x: x, y: bottom + large - side), side: side, rotation: 0)
            let turn = silhouette.rotatesWithHeading ? heading : 0
            drawSprite(image, at: CGPoint(x: x, y: bottom + large - 2 * side - gap / 2), side: side, rotation: turn)
            x += side + gap
        }
    }
}

guard let result = sheet.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL,
                                                        UTType.png.identifier as CFString, 1, nil) else {
    fatalError("cannot write \(output)")
}
CGImageDestinationAddImage(destination, result, nil)
CGImageDestinationFinalize(destination)
print("wrote \(output) (\(width) x \(height))")
