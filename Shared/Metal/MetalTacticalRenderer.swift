//
//  MetalTacticalRenderer.swift
//  Parallax
//
//  Core Metal renderer for the tactical game view.
//  Manages pipeline states, texture atlas, and per-frame instanced rendering
//  of planets, players, shields, text labels, weapons, and VFX.
//

import Foundation
import MetalKit
import NetrekProtocol

class MetalTacticalRenderer: NSObject, MTKViewDelegate {

    let device: MTLDevice
    let commandQueue: MTLCommandQueue

    var viewportSize: SIMD2<Float> = .zero
    /// Drawable pixels per point (2 on Retina), so minimum sizes can be set in points.
    var pixelsPerPoint: Float = 1

    /// Smallest torpedo and plasma, in points. Weapons scale with the zoom
    /// like everything else, but a small Mac tactical pane made torpedoes
    /// about 2 points wide, too small to see or dodge (SSS-266).
    static let minimumTorpedoPoints: Float = 6
    static let minimumPlasmaPoints: Float = 10

    // Game state references (read-only, main thread)
    weak var universe: Universe?
    var meIndex: Int = 0

    // Rendering resources
    private var spritePipeline: MTLRenderPipelineState?
    private var shapePipeline: MTLRenderPipelineState?
    private var linePipeline: MTLRenderPipelineState?
    private var atlas: TextureAtlas?
    /// The ship art set the atlas holds, and its rules.
    private var shipArt: ShipArtSet = ShipArtSet.defaultSet
    private var shipArtProvider: ShipArtProvider = ShipArtSet.defaultSet.provider
    private var quadVertexBuffer: MTLBuffer?
    private var quadIndexBuffer: MTLBuffer?

    // Instance buffers (rebuilt every frame)
    private let maxSpriteInstances = 512
    private let maxShapeInstances = 6144
    private let maxLineInstances = 128
    private var spriteInstanceBuffer: MTLBuffer?
    private var shapeInstanceBuffer: MTLBuffer?
    private var lineInstanceBuffer: MTLBuffer?

    // Background
    private var starField: StarField?

    // Particles
    private var particleSystem: ParticleSystem?
    private var lastFrameTime: Date?
    private var emittedTorpedoDetonations: Set<Int> = []
    private var emittedPlasmaDetonations: Set<Int> = []
    private var emittedPlayerExplosions: Set<Int> = []

    // Post-processing
    private var bloomPass: BloomPass?

    init?(device: MTLDevice) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.commandQueue = queue
        super.init()

        setupPipelines()
        setupQuadBuffers()
        loadShipArt(ShipArtSet.current)
        self.starField = StarField()
        self.particleSystem = ParticleSystem()
    }

    // MARK: - Setup

    private func setupPipelines() {
        guard let library = device.makeDefaultLibrary() else {
            debugPrint("MetalTacticalRenderer: Failed to create shader library")
            return
        }

        // Sprite pipeline (textured quads with alpha blending)
        do {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "sprite_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "sprite_fragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            spritePipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            debugPrint("MetalTacticalRenderer: Failed to create sprite pipeline: \(error)")
        }

        // Shape pipeline (procedural shapes with alpha blending)
        do {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "shape_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "shape_fragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            shapePipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            debugPrint("MetalTacticalRenderer: Failed to create shape pipeline: \(error)")
        }

        // Line pipeline (lasers, tractors with alpha blending)
        do {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "line_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "line_fragment")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.colorAttachments[0].isBlendingEnabled = true
            descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
            descriptor.colorAttachments[0].sourceAlphaBlendFactor = .sourceAlpha
            descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
            linePipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            debugPrint("MetalTacticalRenderer: Failed to create line pipeline: \(error)")
        }

        // Bloom post-processing
        bloomPass = BloomPass(device: device, library: library)
    }

    private func setupQuadBuffers() {
        // Unit quad centered at origin: (-0.5, -0.5) to (0.5, 0.5)
        let vertices: [SpriteVertex] = [
            SpriteVertex(position: SIMD2(-0.5, -0.5), texCoord: SIMD2(0, 0)),  // top-left
            SpriteVertex(position: SIMD2( 0.5, -0.5), texCoord: SIMD2(1, 0)),  // top-right
            SpriteVertex(position: SIMD2(-0.5,  0.5), texCoord: SIMD2(0, 1)),  // bottom-left
            SpriteVertex(position: SIMD2( 0.5,  0.5), texCoord: SIMD2(1, 1)),  // bottom-right
        ]
        quadVertexBuffer = device.makeBuffer(bytes: vertices, length: MemoryLayout<SpriteVertex>.stride * 4)

        let indices: [UInt16] = [0, 1, 2, 2, 1, 3]
        quadIndexBuffer = device.makeBuffer(bytes: indices, length: MemoryLayout<UInt16>.stride * 6)

        spriteInstanceBuffer = device.makeBuffer(length: MemoryLayout<SpriteInstance>.stride * maxSpriteInstances)
        shapeInstanceBuffer = device.makeBuffer(length: MemoryLayout<ShapeInstance>.stride * maxShapeInstances)
        lineInstanceBuffer = device.makeBuffer(length: MemoryLayout<LineInstance>.stride * maxLineInstances)
    }

    // MARK: - MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        viewportSize = SIMD2<Float>(Float(size.width), Float(size.height))
        bloomPass?.updateTextures(width: Int(size.width), height: Int(size.height))
    }

    /// Builds the atlas with the given ship art.
    private func loadShipArt(_ set: ShipArtSet) {
        shipArt = set
        shipArtProvider = set.provider
        atlas = TextureAtlas(device: device, shipArt: shipArtProvider)
    }

    func draw(in view: MTKView) {
        // A change in Settings shows at once, even mid-game. Rebuilding
        // the atlas takes a few milliseconds and happens only on a change.
        let chosenArt = ShipArtSet.current
        if chosenArt != shipArt {
            loadShipArt(chosenArt)
        }

        guard let spritePipeline = spritePipeline,
              let shapePipeline = shapePipeline,
              let linePipeline = linePipeline,
              let atlas = atlas,
              let drawable = view.currentDrawable,
              let renderPassDescriptor = view.currentRenderPassDescriptor,
              let commandBuffer = commandQueue.makeCommandBuffer(),
              let universe = universe
        else { return }

        if view.bounds.width > 0 {
            pixelsPerPoint = Float(view.drawableSize.width / view.bounds.width)
        }

        let me = universe.players[meIndex]
        let now = Date()

        // Compute interpolated camera position
        let (cameraX, cameraY) = interpolatedPosition(
            currentX: me.positionX, currentY: me.positionY,
            prevX: me.prevPositionX, prevY: me.prevPositionY,
            updateTime: me.updateTime, lastUpdateTime: me.lastUpdateTime,
            now: now
        )

        // Screen shake from nearby explosions
        var shakeX: Float = 0
        var shakeY: Float = 0
        for player in universe.explodingPlayers {
            let dx = abs(Float(player.positionX) - cameraX)
            let dy = abs(Float(player.positionY) - cameraY)
            let dist = sqrt(dx * dx + dy * dy)
            let maxShakeDist: Float = 800
            guard dist < maxShakeDist else { continue }

            let t = vfxProgress(since: player.explodeTime, now: now, duration: 0.8)
            let intensity = (1.0 - dist / maxShakeDist) * (1.0 - t) * 6.0

            let freq = Float(now.timeIntervalSinceReferenceDate) * 30
            shakeX += intensity * sin(freq * 1.3)
            shakeY += intensity * cos(freq * 1.7)
        }

        let adjustedCameraX = cameraX - shakeX
        let adjustedCameraY = cameraY - shakeY

        // Viewport metrics
        let visualWidth = Float(universe.visualWidth)
        let viewW = viewportSize.x
        let viewH = viewportSize.y
        let visualHeight = visualWidth * (viewH / viewW)

        // Build instance arrays
        var spriteInstances: [SpriteInstance] = []
        spriteInstances.reserveCapacity(256)
        var shapeInstances: [ShapeInstance] = []
        shapeInstances.reserveCapacity(512)
        var lineInstances: [LineInstance] = []
        lineInstances.reserveCapacity(64)

        // --- Star Field (rendered first, behind everything) ---
        let time = Float(now.timeIntervalSinceReferenceDate)
        if let starField = starField {
            let starInstances = starField.buildInstances(
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                time: time
            )
            shapeInstances.append(contentsOf: starInstances)
        }

        let myTeam = me.team

        // --- Planets ---
        for planet in universe.visiblePlanets {
            let screenPos = screenPosition(
                entityX: Float(planet.positionX), entityY: Float(planet.positionY),
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let planetSize = Float(NetrekMath.planetDiameter) * viewW / visualWidth
            let imageName = planet.imageName(myTeam: myTeam)
            guard let entry = atlas.entry(for: imageName) else { continue }

            let teamColor = teamColorF(planet.owner)
            let tintColor = (planet.seen[myTeam] ?? false) ? teamColor : SIMD4<Float>(0.5, 0.5, 0.5, 1)

            spriteInstances.append(SpriteInstance(
                position: screenPos,
                size: SIMD2<Float>(planetSize, planetSize),
                uvOrigin: entry.uvOrigin,
                uvSize: entry.uvSize,
                rotation: 0,
                opacity: 1.0,
                tintR: tintColor.x, tintG: tintColor.y, tintB: tintColor.z, tintA: tintColor.w
            ))

            // Planet name label
            appendText(planet.name, at: SIMD2<Float>(screenPos.x, screenPos.y + planetSize / 2 + 10),
                       color: tintColor, scale: 1.0, atlas: atlas, into: &spriteInstances)
        }

        // --- Players ---
        for player in universe.visiblePlayers {
            let (interpX, interpY) = interpolatedPosition(
                currentX: player.positionX, currentY: player.positionY,
                prevX: player.prevPositionX, prevY: player.prevPositionY,
                updateTime: player.updateTime, lastUpdateTime: player.lastUpdateTime,
                now: now
            )
            let screenPos = screenPosition(
                entityX: interpX, entityY: interpY,
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let playerSize = Float(NetrekMath.playerSize) * viewW / visualWidth
            guard let entry = atlas.entry(for: player.imageName) else { continue }

            let opacity: Float = player.cloak ? 0.3 : 1.0
            // The Parallax Starbase is round and stays upright (SSS-254).
            let turns = shipArtProvider.rotatesWithHeading(player.ship ?? .cruiser)
            let rotation: Float = turns ? Float(-player.direction) : 0

            spriteInstances.append(SpriteInstance(
                position: screenPos,
                size: SIMD2<Float>(playerSize, playerSize),
                uvOrigin: entry.uvOrigin,
                uvSize: entry.uvSize,
                rotation: rotation,
                opacity: opacity,
                tintR: 1, tintG: 1, tintB: 1, tintA: 1
            ))

            // Shields
            if player.shieldsUp {
                if let shieldEntry = atlas.entry(for: "_shield_ring") {
                    let shieldOpacity = max(0.2, Float(player.shieldStrength) / 100.0)
                    let shieldSize = playerSize + 6
                    spriteInstances.append(SpriteInstance(
                        position: screenPos,
                        size: SIMD2<Float>(shieldSize, shieldSize),
                        uvOrigin: shieldEntry.uvOrigin,
                        uvSize: shieldEntry.uvSize,
                        rotation: 0,
                        opacity: shieldOpacity,
                        tintR: 0, tintG: 1, tintB: 0, tintA: 1
                    ))
                }
            }

            // Player letter label
            let letter = NetrekMath.playerLetter(playerId: player.playerId)
            let teamColor = teamColorF(player.team)
            appendText(letter, at: SIMD2<Float>(screenPos.x, screenPos.y + playerSize / 2 + 10),
                       color: teamColor, scale: 1.0, atlas: atlas, into: &spriteInstances)
        }

        // --- Det circle and lock marker (SSS-356) ---
        appendTacticalMarks(me: me, at: SIMD2<Float>(cameraX, cameraY), now: now,
                            view: MarkView(cameraX: adjustedCameraX, cameraY: adjustedCameraY, viewW: viewW, viewH: viewH,
                                           visualWidth: visualWidth, visualHeight: visualHeight),
                            into: &shapeInstances)

        // --- Torpedoes ---
        let torpSize = Self.weaponSize(worldSize: NetrekMath.torpedoSize, viewW: viewW, visualWidth: visualWidth,
                                       minimumPoints: Self.minimumTorpedoPoints, pixelsPerPoint: pixelsPerPoint)
        for torpedo in universe.visibleTorpedoes {
            let (interpX, interpY) = interpolatedPosition(
                currentX: torpedo.positionX, currentY: torpedo.positionY,
                prevX: torpedo.prevPositionX, prevY: torpedo.prevPositionY,
                updateTime: torpedo.updateTime, lastUpdateTime: torpedo.lastUpdateTime,
                now: now
            )
            let screenPos = screenPosition(
                entityX: interpX, entityY: interpY,
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let color = torpedoColorF(torpedo)

            // Outer diamond (rotated square)
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(torpSize, torpSize),
                colorR: color.x, colorG: color.y, colorB: color.z, colorA: 0.6,
                shapeType: 2,  // diamond
                ringWidth: 0,
                rotation: Float.pi / 4,  // 45 degrees
                padding: 0
            ))

            // Bright white core
            let coreSize = torpSize * 0.4
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(coreSize, coreSize),
                colorR: 1, colorG: 1, colorB: 1, colorA: 0.9,
                shapeType: 0,  // filled circle
                ringWidth: 0,
                rotation: 0,
                padding: 0
            ))
        }

        // --- Torpedo Detonations ---
        for torpedo in universe.explodingTorpedoes {
            let screenPos = screenPosition(
                entityX: Float(torpedo.positionX), entityY: Float(torpedo.positionY),
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let t = vfxProgress(since: torpedo.explodeTime, now: now, duration: 0.4)
            let eased = easeOut(t)
            let fade = (1.0 - t) * 0.8

            // Expanding orange ring
            let ringSize = 50.0 * eased
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(ringSize, ringSize),
                colorR: 1.0, colorG: 0.65, colorB: 0.0, colorA: fade,
                shapeType: 1,  // ring
                ringWidth: 0.08,
                rotation: 0,
                padding: 0
            ))

            // Inner yellow flash
            let innerSize = ringSize * 0.6
            let innerFade = (1.0 - t) * 0.6
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(innerSize, innerSize),
                colorR: 1.0, colorG: 1.0, colorB: 0.0, colorA: innerFade,
                shapeType: 0,  // filled circle
                ringWidth: 0,
                rotation: 0,
                padding: 0
            ))
        }

        // --- Plasmas ---
        let plasmaBaseSize = Self.weaponSize(worldSize: NetrekMath.plasmaSize, viewW: viewW, visualWidth: visualWidth,
                                             minimumPoints: Self.minimumPlasmaPoints, pixelsPerPoint: pixelsPerPoint)
        for plasma in universe.visiblePlasmas {
            guard plasma.status == 1 else { continue }  // only active, not exploding

            let (interpX, interpY) = interpolatedPosition(
                currentX: plasma.positionX, currentY: plasma.positionY,
                prevX: plasma.prevPositionX, prevY: plasma.prevPositionY,
                updateTime: plasma.updateTime, lastUpdateTime: plasma.lastUpdateTime,
                now: now
            )
            let screenPos = screenPosition(
                entityX: interpX, entityY: interpY,
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let color = plasmaColorF(plasma)

            // Pulsing outer glow
            let pulse = vfxPulse(now: now, period: 0.6)
            let glowSize = plasmaBaseSize * (1.3 + 0.2 * pulse)
            let glowOpacity: Float = 0.2 + 0.2 * pulse

            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(glowSize, glowSize),
                colorR: color.x, colorG: color.y, colorB: color.z, colorA: glowOpacity,
                shapeType: 0,  // filled circle
                ringWidth: 0,
                rotation: 0,
                padding: 0
            ))

            // Solid core
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(plasmaBaseSize, plasmaBaseSize),
                colorR: color.x, colorG: color.y, colorB: color.z, colorA: 0.8,
                shapeType: 0,  // filled circle
                ringWidth: 0,
                rotation: 0,
                padding: 0
            ))
        }

        // --- Plasma Detonations ---
        for plasma in universe.explodingPlasmas {
            let screenPos = screenPosition(
                entityX: Float(plasma.positionX), entityY: Float(plasma.positionY),
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let t = vfxProgress(since: plasma.explodeTime, now: now, duration: 0.5)
            let eased = easeOut(t)
            let fade = 1.0 - t

            // Outer expanding red ring
            let outerSize = 70.0 * eased
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(outerSize, outerSize),
                colorR: 1.0, colorG: 0.0, colorB: 0.0, colorA: fade * 0.7,
                shapeType: 1,  // ring
                ringWidth: 0.06,
                rotation: 0,
                padding: 0
            ))

            // Middle orange fill
            let midSize = 50.0 * eased
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(midSize, midSize),
                colorR: 1.0, colorG: 0.65, colorB: 0.0, colorA: fade * 0.5,
                shapeType: 0,  // filled circle
                ringWidth: 0,
                rotation: 0,
                padding: 0
            ))

            // Inner white flash (fades 2x faster)
            let innerFade = max(1.0 - t * 2, 0)
            if innerFade > 0 {
                let innerSize = 20.0 * eased
                shapeInstances.append(ShapeInstance(
                    position: screenPos,
                    size: SIMD2<Float>(innerSize, innerSize),
                    colorR: 1.0, colorG: 1.0, colorB: 1.0, colorA: innerFade * 0.8,
                    shapeType: 0,  // filled circle
                    ringWidth: 0,
                    rotation: 0,
                    padding: 0
                ))
            }
        }

        // --- Player Explosions ---
        for player in universe.explodingPlayers {
            let screenPos = screenPosition(
                entityX: Float(player.positionX), entityY: Float(player.positionY),
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let t = vfxProgress(since: player.explodeTime, now: now, duration: 0.8)

            // Ring 1 (inner, yellow) — immediate start
            let t1 = min(t / 0.5, 1.0)
            let r1 = 40.0 * easeOut(t1)
            shapeInstances.append(ShapeInstance(
                position: screenPos,
                size: SIMD2<Float>(r1, r1),
                colorR: 1.0, colorG: 1.0, colorB: 0.0, colorA: (1.0 - t1) * 0.9,
                shapeType: 1,  // ring
                ringWidth: 0.08,
                rotation: 0,
                padding: 0
            ))

            // Ring 2 (middle, orange) — delayed start
            let t2raw = max(t - 0.125, 0)
            let t2 = min(t2raw / 0.6, 1.0)
            if t2 > 0 {
                let r2 = 70.0 * easeOut(t2)
                shapeInstances.append(ShapeInstance(
                    position: screenPos,
                    size: SIMD2<Float>(r2, r2),
                    colorR: 1.0, colorG: 0.65, colorB: 0.0, colorA: (1.0 - t2) * 0.7,
                    shapeType: 1,  // ring
                    ringWidth: 0.06,
                    rotation: 0,
                    padding: 0
                ))
            }

            // Ring 3 (outer, red) — more delayed
            let t3raw = max(t - 0.25, 0)
            let t3 = min(t3raw / 0.7, 1.0)
            if t3 > 0 {
                let r3 = 100.0 * easeOut(t3)
                shapeInstances.append(ShapeInstance(
                    position: screenPos,
                    size: SIMD2<Float>(r3, r3),
                    colorR: 1.0, colorG: 0.0, colorB: 0.0, colorA: (1.0 - t3) * 0.5,
                    shapeType: 1,  // ring
                    ringWidth: 0.05,
                    rotation: 0,
                    padding: 0
                ))
            }

            // Central white flash (shrinks and fades)
            let flashSize = 20.0 * max(1.0 - t * 1.5, 0)
            if flashSize > 0 {
                let flashFade = max(1.0 - t * 2, 0) * 0.9
                shapeInstances.append(ShapeInstance(
                    position: screenPos,
                    size: SIMD2<Float>(flashSize, flashSize),
                    colorR: 1.0, colorG: 1.0, colorB: 1.0, colorA: flashFade,
                    shapeType: 0,  // filled circle
                    ringWidth: 0,
                    rotation: 0,
                    padding: 0
                ))
            }
        }

        // --- Lasers ---
        for laser in universe.visibleLasers {
            let elapsed = Float(now.timeIntervalSince(laser.fireTime))
            let fade = max(1.0 - elapsed / 0.5, 0)
            guard fade > 0 else { continue }

            let sourcePos = screenPosition(
                entityX: Float(laser.positionX), entityY: Float(laser.positionY),
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )
            let targetPos = screenPosition(
                entityX: Float(laser.targetPositionX), entityY: Float(laser.targetPositionY),
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            // Get team color from firing player
            let beamColor: SIMD4<Float>
            if laser.laserId >= 0 && laser.laserId < universe.players.count {
                beamColor = teamColorF(universe.players[laser.laserId].team)
            } else {
                beamColor = SIMD4<Float>(1, 0, 0, 1)
            }

            // Outer glow
            lineInstances.append(LineInstance(
                startPos: sourcePos,
                endPos: targetPos,
                colorR: beamColor.x, colorG: beamColor.y, colorB: beamColor.z, colorA: fade * 0.3,
                width: 5,
                padding: 0
            ))

            // Core beam
            lineInstances.append(LineInstance(
                startPos: sourcePos,
                endPos: targetPos,
                colorR: beamColor.x, colorG: beamColor.y, colorB: beamColor.z, colorA: fade * 0.7,
                width: 2,
                padding: 0
            ))

            // Bright center (fades faster)
            let centerFade = max(1.0 - elapsed / 0.3, 0)
            if centerFade > 0 {
                lineInstances.append(LineInstance(
                    startPos: sourcePos,
                    endPos: targetPos,
                    colorR: 1, colorG: 1, colorB: 1, colorA: centerFade * 0.9,
                    width: 1,
                    padding: 0
                ))
            }
        }

        // --- Tractor Beams ---
        for target in universe.visibleTractors {
            let (meX, meY) = interpolatedPosition(
                currentX: me.positionX, currentY: me.positionY,
                prevX: me.prevPositionX, prevY: me.prevPositionY,
                updateTime: me.updateTime, lastUpdateTime: me.lastUpdateTime,
                now: now
            )
            let sourcePos = screenPosition(
                entityX: meX, entityY: meY,
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            let (targetX, targetY) = interpolatedPosition(
                currentX: target.positionX, currentY: target.positionY,
                prevX: target.prevPositionX, prevY: target.prevPositionY,
                updateTime: target.updateTime, lastUpdateTime: target.lastUpdateTime,
                now: now
            )
            let targetPos = screenPosition(
                entityX: targetX, entityY: targetY,
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )

            // Green for tractor, blue for pressor
            let tractorColor: SIMD4<Float> = me.pressor
                ? SIMD4<Float>(0.3, 0.3, 1.0, 1.0)
                : SIMD4<Float>(0.0, 1.0, 0.0, 1.0)

            lineInstances.append(LineInstance(
                startPos: sourcePos,
                endPos: targetPos,
                colorR: tractorColor.x, colorG: tractorColor.y, colorB: tractorColor.z, colorA: 0.5,
                width: 2,
                padding: 0
            ))
        }

        // --- Particle Emission ---
        if let ps = particleSystem {
            // Emit particles for new torpedo detonations
            var currentTorpDets = Set<Int>()
            for torpedo in universe.explodingTorpedoes {
                currentTorpDets.insert(torpedo.torpedoId)
                if !emittedTorpedoDetonations.contains(torpedo.torpedoId) {
                    let screenPos = screenPosition(
                        entityX: Float(torpedo.positionX), entityY: Float(torpedo.positionY),
                        cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                        viewW: viewW, viewH: viewH,
                        visualWidth: visualWidth, visualHeight: visualHeight
                    )
                    ps.emitTorpedoDetonation(at: screenPos, seed: UInt64(torpedo.torpedoId))
                }
            }
            emittedTorpedoDetonations = currentTorpDets

            // Emit particles for new plasma detonations
            var currentPlasmaDets = Set<Int>()
            for plasma in universe.explodingPlasmas {
                currentPlasmaDets.insert(plasma.plasmaId)
                if !emittedPlasmaDetonations.contains(plasma.plasmaId) {
                    let screenPos = screenPosition(
                        entityX: Float(plasma.positionX), entityY: Float(plasma.positionY),
                        cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                        viewW: viewW, viewH: viewH,
                        visualWidth: visualWidth, visualHeight: visualHeight
                    )
                    ps.emitPlasmaDetonation(at: screenPos, seed: UInt64(plasma.plasmaId))
                }
            }
            emittedPlasmaDetonations = currentPlasmaDets

            // Emit particles for new player explosions
            var currentExplosions = Set<Int>()
            for player in universe.explodingPlayers {
                currentExplosions.insert(player.playerId)
                if !emittedPlayerExplosions.contains(player.playerId) {
                    let screenPos = screenPosition(
                        entityX: Float(player.positionX), entityY: Float(player.positionY),
                        cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                        viewW: viewW, viewH: viewH,
                        visualWidth: visualWidth, visualHeight: visualHeight
                    )
                    ps.emitPlayerExplosion(at: screenPos, seed: UInt64(player.playerId))
                }
            }
            emittedPlayerExplosions = currentExplosions

            // Engine trails for moving players
            for player in universe.visiblePlayers {
                let dx = player.positionX - player.prevPositionX
                let dy = player.positionY - player.prevPositionY
                let speed = abs(dx) + abs(dy)
                guard speed > 5 else { continue }

                // Emit behind the ship in world space (opposite of travel direction)
                let (interpX, interpY) = interpolatedPosition(
                    currentX: player.positionX, currentY: player.positionY,
                    prevX: player.prevPositionX, prevY: player.prevPositionY,
                    updateTime: player.updateTime, lastUpdateTime: player.lastUpdateTime,
                    now: now
                )

                // Offset trail origin to rear of ship in game coordinates
                let dist = sqrt(Float(dx * dx + dy * dy))
                let shipOffset = Float(NetrekMath.playerSize) * 0.3
                let rearX = interpX - Float(dx) / dist * shipOffset
                let rearY = interpY - Float(dy) / dist * shipOffset

                let tc = teamColorF(player.team)
                ps.emitTrail(at: SIMD2<Float>(rearX, rearY), color: SIMD3<Float>(tc.x, tc.y, tc.z))
            }

            // Update particles and add to shape instances
            let dt = lastFrameTime.map { Float(now.timeIntervalSince($0)) } ?? (1.0 / 60.0)
            let camera = ParticleSystem.CameraInfo(
                cameraX: adjustedCameraX, cameraY: adjustedCameraY,
                viewW: viewW, viewH: viewH,
                visualWidth: visualWidth, visualHeight: visualHeight
            )
            let particleInstances = ps.update(deltaTime: min(dt, 0.05), camera: camera)
            shapeInstances.append(contentsOf: particleInstances)
        }
        lastFrameTime = now

        // Clamp to max instances
        if spriteInstances.count > maxSpriteInstances {
            spriteInstances = Array(spriteInstances.prefix(maxSpriteInstances))
        }
        if shapeInstances.count > maxShapeInstances {
            shapeInstances = Array(shapeInstances.prefix(maxShapeInstances))
        }
        if lineInstances.count > maxLineInstances {
            lineInstances = Array(lineInstances.prefix(maxLineInstances))
        }

        // Update instance buffers
        if let buf = spriteInstanceBuffer, !spriteInstances.isEmpty {
            memcpy(buf.contents(), &spriteInstances, MemoryLayout<SpriteInstance>.stride * spriteInstances.count)
        }
        if let buf = shapeInstanceBuffer, !shapeInstances.isEmpty {
            memcpy(buf.contents(), &shapeInstances, MemoryLayout<ShapeInstance>.stride * shapeInstances.count)
        }
        if let buf = lineInstanceBuffer, !lineInstances.isEmpty {
            memcpy(buf.contents(), &lineInstances, MemoryLayout<LineInstance>.stride * lineInstances.count)
        }

        // Choose render target: offscreen texture for bloom, or drawable directly
        let useBloom = bloomPass?.sceneTexture != nil
        let sceneRPD: MTLRenderPassDescriptor
        if useBloom, let bloomRPD = bloomPass?.sceneRenderPassDescriptor() {
            sceneRPD = bloomRPD
        } else {
            sceneRPD = renderPassDescriptor
        }

        // Encode scene render commands
        guard let renderEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: sceneRPD) else { return }

        var uniforms = Uniforms(viewportSize: viewportSize)

        // Draw sprites (planets, players, shields, text)
        if !spriteInstances.isEmpty {
            renderEncoder.setRenderPipelineState(spritePipeline)
            renderEncoder.setVertexBuffer(quadVertexBuffer, offset: 0, index: 0)
            renderEncoder.setVertexBuffer(spriteInstanceBuffer, offset: 0, index: 1)
            renderEncoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 2)
            renderEncoder.setFragmentTexture(atlas.texture, index: 0)
            renderEncoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: 6,
                indexType: .uint16,
                indexBuffer: quadIndexBuffer!,
                indexBufferOffset: 0,
                instanceCount: spriteInstances.count
            )
        }

        // Draw shapes (torpedoes, detonations, plasmas, explosions)
        if !shapeInstances.isEmpty {
            renderEncoder.setRenderPipelineState(shapePipeline)
            renderEncoder.setVertexBuffer(quadVertexBuffer, offset: 0, index: 0)
            renderEncoder.setVertexBuffer(shapeInstanceBuffer, offset: 0, index: 1)
            renderEncoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 2)
            renderEncoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: 6,
                indexType: .uint16,
                indexBuffer: quadIndexBuffer!,
                indexBufferOffset: 0,
                instanceCount: shapeInstances.count
            )
        }

        // Draw lines (lasers, tractors)
        if !lineInstances.isEmpty {
            renderEncoder.setRenderPipelineState(linePipeline)
            renderEncoder.setVertexBuffer(quadVertexBuffer, offset: 0, index: 0)
            renderEncoder.setVertexBuffer(lineInstanceBuffer, offset: 0, index: 1)
            renderEncoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 2)
            renderEncoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: 6,
                indexType: .uint16,
                indexBuffer: quadIndexBuffer!,
                indexBufferOffset: 0,
                instanceCount: lineInstances.count
            )
        }

        renderEncoder.endEncoding()

        // Post-processing: bloom composite to drawable
        if useBloom {
            bloomPass?.execute(commandBuffer: commandBuffer, drawableTexture: drawable.texture)
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: - Tactical marks (SSS-356)

    /// The det circle round your ship after a detonate, and the triangle
    /// over what you are locked onto (COW's detCircle and showLock).
    /// The camera and zoom the marks are drawn with.
    private struct MarkView {
        let cameraX: Float, cameraY: Float, viewW: Float, viewH: Float, visualWidth: Float, visualHeight: Float
    }

    private func appendTacticalMarks(me: Player, at mePosition: SIMD2<Float>, now: Date, view: MarkView,
                                     into shapes: inout [ShapeInstance]) {
        guard let universe else { return }
        let meX = mePosition.x, meY = mePosition.y
        let cameraX = view.cameraX, cameraY = view.cameraY, viewW = view.viewW, viewH = view.viewH
        let visualWidth = view.visualWidth, visualHeight = view.visualHeight
        let marks = TacticalMarks.shared

        let detOpacity = DetCircle.opacity(lastDetonate: marks.lastDetonate, now: now)
        if detOpacity > 0, me.slotStatus == .alive {
            let centre = screenPosition(entityX: meX, entityY: meY, cameraX: cameraX, cameraY: cameraY,
                                        viewW: viewW, viewH: viewH, visualWidth: visualWidth, visualHeight: visualHeight)
            let diameter = DetCircle.diameter(viewWidth: viewW, visualWidth: visualWidth)
            if diameter > 0 {
                shapes.append(ShapeInstance(
                    position: centre,
                    size: SIMD2<Float>(diameter, diameter),
                    colorR: 1, colorG: 0.2, colorB: 0.2, colorA: 0.8 * detOpacity,
                    shapeType: 1,  // ring
                    ringWidth: DetCircle.lineWidthPoints * pixelsPerPoint / diameter,
                    rotation: 0,
                    padding: 0
                ))
            }
        }

        guard LockMarker.isSwitchedOn(), me.slotStatus != .observe,
              let target = LockMarker.target(requested: marks.lockTarget,
                                             playerLock: me.playerLock, planetLock: me.planetLock)
        else { return }
        let targetX: Float, targetY: Float, targetSize: Float
        switch target {
        case .planet(let id):
            guard let planet = universe.planets[safe: id] else { return }
            targetX = Float(planet.positionX)
            targetY = Float(planet.positionY)
            targetSize = Float(NetrekMath.planetDiameter) * viewW / visualWidth
        case .player(let id):
            // COW gives no marker on a cloaked ship.
            guard let player = universe.players[safe: id], !player.cloak, player.slotStatus == .alive else { return }
            (targetX, targetY) = interpolatedPosition(
                currentX: player.positionX, currentY: player.positionY,
                prevX: player.prevPositionX, prevY: player.prevPositionY,
                updateTime: player.updateTime, lastUpdateTime: player.lastUpdateTime,
                now: now
            )
            targetSize = Float(NetrekMath.playerSize) * viewW / visualWidth
        }
        let centre = screenPosition(entityX: targetX, entityY: targetY, cameraX: cameraX, cameraY: cameraY,
                                    viewW: viewW, viewH: viewH, visualWidth: visualWidth, visualHeight: visualHeight)
        let spot = LockMarker.place(targetCentre: centre, targetSize: targetSize, pixelsPerPoint: pixelsPerPoint)
        shapes.append(ShapeInstance(
            position: spot.centre,
            size: SIMD2<Float>(spot.size, spot.size),
            colorR: 1, colorG: 1, colorB: 1, colorA: 0.9,
            shapeType: 3,  // triangle, pointing down
            ringWidth: 0,
            rotation: 0,
            padding: 0
        ))
    }

    // MARK: - Coordinate Transform

    /// Convert game coordinates to screen pixels (matching TacticalCanvasView logic).
    private func screenPosition(entityX: Float, entityY: Float,
                                cameraX: Float, cameraY: Float,
                                viewW: Float, viewH: Float,
                                visualWidth: Float, visualHeight: Float) -> SIMD2<Float> {
        let deltaX = entityX - cameraX
        let deltaY = entityY - cameraY

        let screenX = viewW / 2 + (deltaX * viewW / visualWidth)
        let screenY = viewH / 2 - (deltaY * viewH / visualHeight)

        return SIMD2<Float>(screenX, screenY)
    }

    // MARK: - Interpolation

    private func interpolatedPosition(
        currentX: Int, currentY: Int,
        prevX: Int, prevY: Int,
        updateTime: Date, lastUpdateTime: Date,
        now: Date
    ) -> (Float, Float) {
        let tickDuration = updateTime.timeIntervalSince(lastUpdateTime)

        guard tickDuration > 0.02 && tickDuration < 0.2 else {
            return (Float(currentX), Float(currentY))
        }

        let dx = abs(currentX - prevX)
        let dy = abs(currentY - prevY)
        if dx > 150 || dy > 150 {
            return (Float(currentX), Float(currentY))
        }

        let elapsed = now.timeIntervalSince(updateTime)
        let t = elapsed / tickDuration

        guard t > 0 else {
            return (Float(currentX), Float(currentY))
        }

        let velocityX = Float(currentX - prevX)
        let velocityY = Float(currentY - prevY)
        let clampedT = min(Float(t), 1.5)
        let x = Float(currentX) + velocityX * clampedT
        let y = Float(currentY) + velocityY * clampedT
        return (x, y)
    }

    // MARK: - VFX Math

    /// A weapon's size in drawable pixels: its world size at the current zoom,
    /// but never smaller than `minimumPoints`.
    static func weaponSize(worldSize: Int, viewW: Float, visualWidth: Float,
                           minimumPoints: Float, pixelsPerPoint: Float) -> Float {
        max(Float(worldSize) * viewW / visualWidth, minimumPoints * pixelsPerPoint)
    }

    private func vfxProgress(since startTime: Date?, now: Date, duration: TimeInterval) -> Float {
        guard let start = startTime else { return 0 }
        let elapsed = now.timeIntervalSince(start)
        return Float(min(max(elapsed / duration, 0), 1))
    }

    private func easeOut(_ t: Float) -> Float {
        return 1 - (1 - t) * (1 - t)
    }

    private func vfxPulse(now: Date, period: TimeInterval) -> Float {
        let phase = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        return Float(0.5 + 0.5 * sin(phase * 2 * .pi))
    }

    // MARK: - Weapon Colors

    private func torpedoColorF(_ torpedo: Torpedo) -> SIMD4<Float> {
        // Red = enemy, Green = friendly (matches SwiftUI Color.red/green)
        if let myTeam = universe?.players[meIndex].team,
           torpedo.war[myTeam] == true {
            return SIMD4<Float>(1.0, 0.0, 0.0, 1.0)  // enemy
        }
        return SIMD4<Float>(0.0, 1.0, 0.0, 1.0)  // friendly
    }

    private func plasmaColorF(_ plasma: Plasma) -> SIMD4<Float> {
        if let myTeam = universe?.players[meIndex].team,
           plasma.war[myTeam] == true {
            return SIMD4<Float>(1.0, 0.0, 0.0, 1.0)  // enemy
        }
        return SIMD4<Float>(0.0, 1.0, 0.0, 1.0)  // friendly
    }

    // MARK: - Text Rendering

    private func appendText(_ text: String, at position: SIMD2<Float>,
                            color: SIMD4<Float>, scale: Float,
                            atlas: TextureAtlas, into instances: inout [SpriteInstance]) {
        let gW = atlas.glyphWidth * scale
        let gH = atlas.glyphHeight * scale
        let totalWidth = gW * Float(text.count)
        var x = position.x - totalWidth / 2 + gW / 2

        for char in text.lowercased() {
            let key = "_glyph_\(char)"
            if let entry = atlas.entry(for: key) {
                instances.append(SpriteInstance(
                    position: SIMD2<Float>(x, position.y),
                    size: SIMD2<Float>(gW, gH),
                    uvOrigin: entry.uvOrigin,
                    uvSize: entry.uvSize,
                    rotation: 0,
                    opacity: 1.0,
                    tintR: color.x, tintG: color.y, tintB: color.z, tintA: color.w
                ))
            }
            x += gW
        }
    }

    // MARK: - Team Colors

    private func teamColorF(_ team: Team) -> SIMD4<Float> {
        switch team {
        case .independent: return SIMD4<Float>(0.5, 0.5, 0.5, 1)
        case .federation:  return SIMD4<Float>(1.0, 1.0, 0.0, 1)
        case .roman:       return SIMD4<Float>(1.0, 0.0, 0.0, 1)
        case .kazari:      return SIMD4<Float>(0.0, 1.0, 0.0, 1)
        case .orion:       return SIMD4<Float>(0.3, 0.3, 1.0, 1)
        case .ogg:         return SIMD4<Float>(0.5, 0.5, 0.5, 1)
        }
    }
}
