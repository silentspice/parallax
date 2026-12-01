//
//  TextureAtlas.swift
//  Parallax
//
//  Packs ship sprites, planet images, a shield ring, and text glyphs
//  into a single MTLTexture for instanced rendering. The ships come from
//  the chosen ship art set (ShipArt.swift), under keys that are the same
//  in every set, and are packed once, here, so a frame costs the same
//  whichever set is on.
//

import Foundation
import MetalKit
import CoreGraphics
import CoreText
#if os(macOS)
import AppKit
#else
import UIKit
#endif

class TextureAtlas {

    struct Entry {
        let uvOrigin: SIMD2<Float>
        let uvSize: SIMD2<Float>
        let pixelSize: SIMD2<Float>
    }

    let texture: MTLTexture
    private var entries: [String: Entry] = [:]

    // Glyph metrics for text rendering
    private(set) var glyphWidth: Float = 0
    private(set) var glyphHeight: Float = 0

    static let atlasSize = 2048
    private static let cellSize = 256

    init?(device: MTLDevice, shipArt: ShipArtProvider) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: Self.atlasSize,
            height: Self.atlasSize,
            mipmapped: false
        )
        descriptor.usage = [.shaderRead]
        #if os(macOS)
        descriptor.storageMode = .managed
        #else
        descriptor.storageMode = .shared
        #endif
        guard let tex = device.makeTexture(descriptor: descriptor) else { return nil }
        self.texture = tex

        // Clear atlas to transparent black
        let clearSize = Self.atlasSize * Self.atlasSize * 4
        let clearData = [UInt8](repeating: 0, count: clearSize)
        let fullRegion = MTLRegion(
            origin: MTLOrigin(x: 0, y: 0, z: 0),
            size: MTLSize(width: Self.atlasSize, height: Self.atlasSize, depth: 1)
        )
        tex.replace(region: fullRegion, mipmapLevel: 0, withBytes: clearData, bytesPerRow: Self.atlasSize * 4)

        // Pack game images
        var index = 0
        let cols = Self.atlasSize / Self.cellSize

        let ships = shipArt.sprites().map { (name: $0.key, image: $0.image) }
        let planets = Self.planetImageNames.map { (name: $0, image: Self.loadCGImage(named: $0)) }

        for (name, image) in ships + planets {
            guard let cgImage = image else {
                debugPrint("TextureAtlas: failed to load image '\(name)'")
                continue
            }
            let col = index % cols
            let row = index / cols
            let cellX = col * Self.cellSize
            let cellY = row * Self.cellSize

            let w = cgImage.width
            let h = cgImage.height
            // Center image in cell
            let offsetX = cellX + (Self.cellSize - w) / 2
            let offsetY = cellY + (Self.cellSize - h) / 2

            blitImage(cgImage, to: tex, atX: offsetX, atY: offsetY)

            let atlasF = Float(Self.atlasSize)
            entries[name] = Entry(
                uvOrigin: SIMD2<Float>(Float(offsetX) / atlasF, Float(offsetY) / atlasF),
                uvSize: SIMD2<Float>(Float(w) / atlasF, Float(h) / atlasF),
                pixelSize: SIMD2<Float>(Float(w), Float(h))
            )
            index += 1
        }

        // Add shield ring
        addShieldRing(to: tex, index: index, cols: cols)
        index += 1

        // Add text glyphs
        addGlyphs(to: tex, startIndex: index, cols: cols)
    }

    func entry(for name: String) -> Entry? {
        return entries[name]
    }

    // MARK: - Image Names

    /// The planet images from the asset catalog. The ships come from the
    /// ship art set.
    private static let planetImageNames = [
        "planet-empty", "planet-army", "planet-fuel", "planet-fuel-army",
        "planet-repair", "planet-repair-army", "planet-repair-fuel", "planet-repair-fuel-army",
        "planet-unknown"
    ]

    // MARK: - Image Loading

    private static func loadCGImage(named name: String) -> CGImage? {
        #if os(macOS)
        guard let nsImage = NSImage(named: name) else { return nil }
        var rect = NSRect(x: 0, y: 0, width: nsImage.size.width, height: nsImage.size.height)
        return nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        #else
        guard let uiImage = UIImage(named: name) else { return nil }
        return uiImage.cgImage
        #endif
    }

    // MARK: - Blitting

    private func blitImage(_ cgImage: CGImage, to texture: MTLTexture, atX x: Int, atY y: Int) {
        let w = cgImage.width
        let h = cgImage.height
        let bytesPerRow = w * 4

        var pixelData = [UInt8](repeating: 0, count: bytesPerRow * h)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        // BGRA layout for .bgra8Unorm
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let ctx = CGContext(
            data: &pixelData,
            width: w, height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return }

        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))

        let region = MTLRegion(
            origin: MTLOrigin(x: x, y: y, z: 0),
            size: MTLSize(width: w, height: h, depth: 1)
        )
        texture.replace(region: region, mipmapLevel: 0, withBytes: pixelData, bytesPerRow: bytesPerRow)
    }

    // MARK: - Shield Ring

    private func addShieldRing(to texture: MTLTexture, index: Int, cols: Int) {
        let size = 64
        let col = index % cols
        let row = index / cols
        let cellX = col * Self.cellSize + (Self.cellSize - size) / 2
        let cellY = row * Self.cellSize + (Self.cellSize - size) / 2

        let bytesPerRow = size * 4
        var pixelData = [UInt8](repeating: 0, count: bytesPerRow * size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        guard let ctx = CGContext(
            data: &pixelData,
            width: size, height: size,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return }

        // Draw white circle ring (tinted by instance tintColor at render time)
        let center = CGFloat(size) / 2
        let radius = center - 3
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.setLineWidth(2.5)
        ctx.addEllipse(in: CGRect(x: center - radius, y: center - radius, width: radius * 2, height: radius * 2))
        ctx.strokePath()

        let region = MTLRegion(
            origin: MTLOrigin(x: cellX, y: cellY, z: 0),
            size: MTLSize(width: size, height: size, depth: 1)
        )
        texture.replace(region: region, mipmapLevel: 0, withBytes: pixelData, bytesPerRow: bytesPerRow)

        let atlasF = Float(Self.atlasSize)
        entries["_shield_ring"] = Entry(
            uvOrigin: SIMD2<Float>(Float(cellX) / atlasF, Float(cellY) / atlasF),
            uvSize: SIMD2<Float>(Float(size) / atlasF, Float(size) / atlasF),
            pixelSize: SIMD2<Float>(Float(size), Float(size))
        )
    }

    // MARK: - Glyph Atlas

    private static let glyphChars = "0123456789abcdefghijklmnopqrstuvwxyz?ABCDEFGHIJKLMNOPQRSTUVWXYZ .-"

    private func addGlyphs(to texture: MTLTexture, startIndex: Int, cols: Int) {
        let gW = 20   // glyph cell width
        let gH = 32   // glyph cell height
        glyphWidth = Float(gW)
        glyphHeight = Float(gH)

        let glyphCols = 12
        let chars = Array(Self.glyphChars)

        // Render all glyphs into a single bitmap, then blit
        let bitmapW = glyphCols * gW  // 240
        let bitmapH = ((chars.count + glyphCols - 1) / glyphCols) * gH  // rows * gH
        let bytesPerRow = bitmapW * 4
        var pixelData = [UInt8](repeating: 0, count: bytesPerRow * bitmapH)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        guard let ctx = CGContext(
            data: &pixelData,
            width: bitmapW, height: bitmapH,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return }

        // CGBitmapContext uses lower-left origin, same as CoreText — no flip needed.
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 22, nil)

        for (i, char) in chars.enumerated() {
            let col = i % glyphCols
            let row = i / glyphCols
            let x = CGFloat(col * gW)
            let y = CGFloat(row * gH)

            let str = String(char) as CFString
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorFromContextAttributeName: true
            ]
            let attrStr = CFAttributedStringCreate(nil, str, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(attrStr)
            let bounds = CTLineGetBoundsWithOptions(line, [])

            // Center glyph in cell
            let drawX = x + (CGFloat(gW) - bounds.width) / 2 - bounds.origin.x
            let drawY = y + (CGFloat(gH) - bounds.height) / 2 - bounds.origin.y + 1

            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.textPosition = CGPoint(x: drawX, y: drawY)
            CTLineDraw(line, ctx)
        }

        // Place glyph bitmap in atlas
        let atlasCol = startIndex % cols
        let atlasRow = startIndex / cols
        let atlasX = atlasCol * Self.cellSize
        let atlasY = atlasRow * Self.cellSize

        let region = MTLRegion(
            origin: MTLOrigin(x: atlasX, y: atlasY, z: 0),
            size: MTLSize(width: bitmapW, height: bitmapH, depth: 1)
        )
        texture.replace(region: region, mipmapLevel: 0, withBytes: pixelData, bytesPerRow: bytesPerRow)

        // Store per-character entries
        // The CoreText Y-flip reverses row order in the pixel buffer:
        // row 0 chars end up at the bottom, last row at the top.
        let atlasF = Float(Self.atlasSize)
        let totalRows = (chars.count + glyphCols - 1) / glyphCols
        for (i, char) in chars.enumerated() {
            let col = i % glyphCols
            let row = i / glyphCols
            let flippedRow = totalRows - 1 - row
            let gx = Float(atlasX + col * gW)
            let gy = Float(atlasY + flippedRow * gH)

            entries["_glyph_\(char)"] = Entry(
                uvOrigin: SIMD2<Float>(gx / atlasF, gy / atlasF),
                uvSize: SIMD2<Float>(Float(gW) / atlasF, Float(gH) / atlasF),
                pixelSize: SIMD2<Float>(Float(gW), Float(gH))
            )
        }
    }
}
