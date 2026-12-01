//
//  ParticleSystem.swift
//  Parallax
//
//  Ring-buffer particle emitter for explosions, detonations, and engine
//  trails. Particles are CPU-updated per frame and rendered as filled
//  circles via the shape pipeline.
//

import Foundation
import simd

class ParticleSystem {

    struct Particle {
        var positionX: Float = 0    // screen-space or world-space depending on isWorldSpace
        var positionY: Float = 0
        var velocityX: Float = 0    // in same space as position
        var velocityY: Float = 0
        var colorR: Float = 1
        var colorG: Float = 1
        var colorB: Float = 1
        var size: Float = 3         // screen pixels
        var lifetime: Float = 0     // total lifetime in seconds
        var age: Float = 0          // current age in seconds
        var alive: Bool = false
        var isWorldSpace: Bool = false  // true = game coordinates, converted to screen during render
    }

    private var particles: [Particle]
    private let capacity: Int
    private var nextIndex: Int = 0

    // Trails live up to 1.6 s at 2 particles a frame per moving ship, so the
    // ring buffer holds every moving ship's trail in a full game. Only the
    // on-screen ones are drawn (see update), which keeps the renderer's
    // 6144-shape limit for the trails you can see.
    init(capacity: Int = 8192) {
        self.capacity = capacity
        self.particles = [Particle](repeating: Particle(), count: capacity)
    }

    // MARK: - Emitter

    /// Emits particles in a radial burst pattern (screen space).
    func emitBurst(at position: SIMD2<Float>, count: Int,
                   color: SIMD3<Float>, colorVariance: Float = 0.1,
                   speed: Float, speedVariance: Float = 0.3,
                   size: Float, sizeVariance: Float = 0.3,
                   lifetime: Float, lifetimeVariance: Float = 0.2,
                   seed: UInt64 = 0) {
        var rng = SplitMix64(seed: seed &+ UInt64(nextIndex))

        for _ in 0..<count {
            let angle = rng.nextFloat() * 2 * Float.pi
            let speedMul = 1.0 + (rng.nextFloat() - 0.5) * 2 * speedVariance
            let v = speed * speedMul

            let sizeMul = 1.0 + (rng.nextFloat() - 0.5) * 2 * sizeVariance
            let lifeMul = 1.0 + (rng.nextFloat() - 0.5) * 2 * lifetimeVariance

            let colorShift = (rng.nextFloat() - 0.5) * 2 * colorVariance

            var p = Particle()
            p.positionX = position.x
            p.positionY = position.y
            p.velocityX = cos(angle) * v
            p.velocityY = sin(angle) * v
            p.colorR = min(1, max(0, color.x + colorShift))
            p.colorG = min(1, max(0, color.y + colorShift * 0.5))
            p.colorB = min(1, max(0, color.z + colorShift * 0.3))
            p.size = size * sizeMul
            p.lifetime = lifetime * lifeMul
            p.age = 0
            p.alive = true
            p.isWorldSpace = false

            particles[nextIndex % capacity] = p
            nextIndex += 1
        }
    }

    /// Emits engine trail particles in world space (game coordinates).
    ///
    /// A contrail: each particle lands almost on the ship's rear point,
    /// barely drifts, stays small and lives long enough that the line
    /// strings out behind the ship instead of puffing around it.
    func emitTrail(at worldPosition: SIMD2<Float>, color: SIMD3<Float>, count: Int = 2) {
        var rng = SplitMix64(seed: UInt64(nextIndex) &* 7)

        for _ in 0..<count {
            let angle = rng.nextFloat() * 2 * Float.pi
            let speed: Float = rng.nextFloat() * 0.8  // a slight spread, no visible drift

            var p = Particle()
            p.positionX = worldPosition.x + (rng.nextFloat() - 0.5) * 1.5
            p.positionY = worldPosition.y + (rng.nextFloat() - 0.5) * 1.5
            p.velocityX = cos(angle) * speed
            p.velocityY = sin(angle) * speed
            p.colorR = color.x
            p.colorG = color.y
            p.colorB = color.z
            p.size = 2.0 + rng.nextFloat() * 1.0
            p.lifetime = 1.2 + rng.nextFloat() * 0.4
            p.age = 0
            p.alive = true
            p.isWorldSpace = true

            particles[nextIndex % capacity] = p
            nextIndex += 1
        }
    }

    // MARK: - Update

    /// Camera info needed to convert world-space particles to screen space.
    struct CameraInfo {
        var cameraX: Float
        var cameraY: Float
        var viewW: Float
        var viewH: Float
        var visualWidth: Float
        var visualHeight: Float
    }

    /// Advances all particles by deltaTime and returns shape instances for alive particles.
    func update(deltaTime: Float, camera: CameraInfo) -> [ShapeInstance] {
        var instances: [ShapeInstance] = []
        instances.reserveCapacity(512)

        for i in 0..<capacity {
            guard particles[i].alive else { continue }

            particles[i].age += deltaTime
            if particles[i].age >= particles[i].lifetime {
                particles[i].alive = false
                continue
            }

            // Advance position
            particles[i].positionX += particles[i].velocityX * deltaTime
            particles[i].positionY += particles[i].velocityY * deltaTime

            // Decelerate slightly
            particles[i].velocityX *= 0.98
            particles[i].velocityY *= 0.98

            // Fade and shrink over lifetime
            let t = particles[i].age / particles[i].lifetime
            let alpha = (1.0 - t) * (1.0 - t)  // quadratic fade
            let size = particles[i].size * (1.0 - t * 0.5)  // shrink to 50%

            // Convert position to screen space
            let screenPos: SIMD2<Float>
            if particles[i].isWorldSpace {
                let deltaX = particles[i].positionX - camera.cameraX
                let deltaY = particles[i].positionY - camera.cameraY
                screenPos = SIMD2<Float>(
                    camera.viewW / 2 + (deltaX * camera.viewW / camera.visualWidth),
                    camera.viewH / 2 - (deltaY * camera.viewH / camera.visualHeight)
                )
                // Off-screen trail particles keep ageing but aren't drawn: they
                // would only use up the renderer's shape limit (6144 a frame)
                // and cut visible trails short.
                let margin = size
                if screenPos.x < -margin || screenPos.x > camera.viewW + margin ||
                    screenPos.y < -margin || screenPos.y > camera.viewH + margin {
                    continue
                }
            } else {
                screenPos = SIMD2<Float>(particles[i].positionX, particles[i].positionY)
            }

            instances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(size, size),
                colorR: particles[i].colorR,
                colorG: particles[i].colorG,
                colorB: particles[i].colorB,
                colorA: alpha,
                shapeType: 0,  // filled circle
                ringWidth: 0,
                rotation: 0,
                padding: 0
            ))
        }

        return instances
    }

    // MARK: - Presets

    /// Torpedo detonation: 30 orange-yellow particles, fast radial burst.
    func emitTorpedoDetonation(at position: SIMD2<Float>, seed: UInt64 = 0) {
        emitBurst(at: position, count: 30,
                  color: SIMD3<Float>(1.0, 0.7, 0.2),
                  colorVariance: 0.15,
                  speed: 80, speedVariance: 0.4,
                  size: 3.0, sizeVariance: 0.4,
                  lifetime: 0.35, lifetimeVariance: 0.3,
                  seed: seed)
    }

    /// Plasma detonation: 50 red-white particles, larger burst.
    func emitPlasmaDetonation(at position: SIMD2<Float>, seed: UInt64 = 0) {
        emitBurst(at: position, count: 50,
                  color: SIMD3<Float>(1.0, 0.4, 0.2),
                  colorVariance: 0.2,
                  speed: 100, speedVariance: 0.4,
                  size: 4.0, sizeVariance: 0.4,
                  lifetime: 0.45, lifetimeVariance: 0.2,
                  seed: seed)
    }

    /// Player explosion: 120 particles in 3 color waves.
    func emitPlayerExplosion(at position: SIMD2<Float>, seed: UInt64 = 0) {
        // Wave 1: yellow core
        emitBurst(at: position, count: 40,
                  color: SIMD3<Float>(1.0, 1.0, 0.3),
                  colorVariance: 0.1,
                  speed: 60, speedVariance: 0.3,
                  size: 4.0, sizeVariance: 0.3,
                  lifetime: 0.6, lifetimeVariance: 0.2,
                  seed: seed)

        // Wave 2: orange mid
        emitBurst(at: position, count: 40,
                  color: SIMD3<Float>(1.0, 0.6, 0.1),
                  colorVariance: 0.15,
                  speed: 90, speedVariance: 0.4,
                  size: 3.5, sizeVariance: 0.3,
                  lifetime: 0.7, lifetimeVariance: 0.2,
                  seed: seed &+ 100)

        // Wave 3: red outer
        emitBurst(at: position, count: 40,
                  color: SIMD3<Float>(1.0, 0.2, 0.0),
                  colorVariance: 0.1,
                  speed: 120, speedVariance: 0.4,
                  size: 3.0, sizeVariance: 0.4,
                  lifetime: 0.75, lifetimeVariance: 0.2,
                  seed: seed &+ 200)
    }
}

// MARK: - Deterministic RNG (shared with StarField)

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

    mutating func nextFloat() -> Float {
        return Float(next() >> 40) / Float(1 << 24)
    }
}
