//
//  StarField.swift
//  Parallax
//
//  3-layer parallax scrolling star background. Each layer scrolls at a
//  different rate relative to the camera, creating depth. Stars wrap
//  seamlessly and the near layer twinkles.
//

import Foundation
import simd

class StarField {

    struct Star {
        var baseX: Float      // position in a repeating tile (0..tileSize)
        var baseY: Float
        var size: Float       // pixel diameter
        var brightness: Float // base brightness 0-1
        var seed: Float       // unique seed for twinkle phase
    }

    struct Layer {
        let stars: [Star]
        let scrollFactor: Float   // 0 = fixed, 1 = moves with camera
        let tileSize: Float       // size of the repeating tile
    }

    let layers: [Layer]

    init() {
        // Tile size large enough to cover any viewport with seamless wrapping
        let tileSize: Float = 2000

        // Layer 0 (distant): many dim small stars
        let layer0 = StarField.generateLayer(
            count: 200,
            tileSize: tileSize,
            scrollFactor: 0.1,
            sizeRange: 1.0...2.0,
            brightnessRange: 0.2...0.4,
            seed: 42
        )

        // Layer 1 (middle): medium stars
        let layer1 = StarField.generateLayer(
            count: 100,
            tileSize: tileSize,
            scrollFactor: 0.3,
            sizeRange: 2.0...3.0,
            brightnessRange: 0.4...0.7,
            seed: 137
        )

        // Layer 2 (near): fewer bright stars with twinkle
        let layer2 = StarField.generateLayer(
            count: 50,
            tileSize: tileSize,
            scrollFactor: 0.6,
            sizeRange: 3.0...5.0,
            brightnessRange: 0.7...1.0,
            seed: 271
        )

        layers = [layer0, layer1, layer2]
    }

    /// Generates shape instances for all visible stars given current camera and viewport.
    func buildInstances(cameraX: Float, cameraY: Float,
                        viewW: Float, viewH: Float,
                        time: Float) -> [ShapeInstance] {
        var instances: [ShapeInstance] = []
        instances.reserveCapacity(350)

        for (layerIndex, layer) in layers.enumerated() {
            let tile = layer.tileSize

            // Camera offset scaled by parallax factor
            let offsetX = cameraX * layer.scrollFactor
            let offsetY = cameraY * layer.scrollFactor

            for star in layer.stars {
                // Compute screen position with wrapping
                var sx = star.baseX - offsetX.truncatingRemainder(dividingBy: tile)
                var sy = star.baseY - offsetY.truncatingRemainder(dividingBy: tile)

                // Wrap into tile
                if sx < 0 { sx += tile }
                if sy < 0 { sy += tile }
                if sx >= tile { sx -= tile }
                if sy >= tile { sy -= tile }

                // Map tile position to screen (tile covers the viewport)
                let screenX = sx.truncatingRemainder(dividingBy: tile) * viewW / tile
                let screenY = sy.truncatingRemainder(dividingBy: tile) * viewH / tile

                // Skip stars outside viewport (with margin for size)
                guard screenX >= -10 && screenX <= viewW + 10 &&
                      screenY >= -10 && screenY <= viewH + 10 else { continue }

                // Twinkle for near layer
                var brightness = star.brightness
                if layerIndex == 2 {
                    let twinkle = 0.5 + 0.5 * sin(time * 3.0 + star.seed * 6.28)
                    brightness *= (0.6 + 0.4 * twinkle)
                }

                instances.append(ShapeInstance(
                    position: SIMD2<Float>(screenX, screenY),
                    size: SIMD2<Float>(star.size, star.size),
                    colorR: 0.8, colorG: 0.85, colorB: 1.0, colorA: brightness,
                    shapeType: 0,  // filled circle
                    ringWidth: 0,
                    rotation: 0,
                    padding: 0
                ))
            }
        }

        return instances
    }

    // MARK: - Generation

    private static func generateLayer(count: Int, tileSize: Float, scrollFactor: Float,
                                       sizeRange: ClosedRange<Float>, brightnessRange: ClosedRange<Float>,
                                       seed: UInt64) -> Layer {
        var rng = SplitMix64(seed: seed)
        var stars: [Star] = []
        stars.reserveCapacity(count)

        for _ in 0..<count {
            let x = Float(rng.nextFloat()) * tileSize
            let y = Float(rng.nextFloat()) * tileSize
            let size = sizeRange.lowerBound + Float(rng.nextFloat()) * (sizeRange.upperBound - sizeRange.lowerBound)
            let brightness = brightnessRange.lowerBound + Float(rng.nextFloat()) * (brightnessRange.upperBound - brightnessRange.lowerBound)
            let starSeed = Float(rng.nextFloat())

            stars.append(Star(baseX: x, baseY: y, size: size, brightness: brightness, seed: starSeed))
        }

        return Layer(stars: stars, scrollFactor: scrollFactor, tileSize: tileSize)
    }
}

// MARK: - Deterministic RNG

/// Simple deterministic PRNG for reproducible star positions across sessions.
private struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        return z ^ (z >> 31)
    }

    /// Returns a Float in [0, 1)
    mutating func nextFloat() -> Float {
        return Float(next() >> 40) / Float(1 << 24)
    }
}
