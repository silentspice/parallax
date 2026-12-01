//
//  BloomPass.swift
//  Parallax
//
//  Post-processing bloom effect: brightness threshold, Gaussian blur,
//  additive composite. Makes bright entities (torpedo cores, lasers,
//  explosions) emit visible halos.
//

import Foundation
import MetalKit

class BloomPass {

    private let device: MTLDevice

    // Pipeline states
    private var thresholdPipeline: MTLRenderPipelineState?
    private var blurHPipeline: MTLRenderPipelineState?
    private var blurVPipeline: MTLRenderPipelineState?
    private var compositePipeline: MTLRenderPipelineState?

    // Offscreen textures
    private(set) var sceneTexture: MTLTexture?      // full-res scene render target
    private var brightTexture: MTLTexture?            // half-res brightness extract
    private var blurPingTexture: MTLTexture?          // half-res blur ping
    private var blurPongTexture: MTLTexture?          // half-res blur pong

    // Fullscreen quad
    private var quadVertexBuffer: MTLBuffer?
    private var quadIndexBuffer: MTLBuffer?

    // Current dimensions
    private var fullWidth: Int = 0
    private var fullHeight: Int = 0

    /// Bloom intensity multiplier (0 = no bloom, 1 = normal, >1 = stronger)
    var intensity: Float = 0.6

    /// Brightness threshold for bloom extraction (0-1)
    var threshold: Float = 0.65

    init?(device: MTLDevice, library: MTLLibrary) {
        self.device = device
        setupQuad()
        setupPipelines(library: library)
    }

    // MARK: - Setup

    private func setupQuad() {
        // Fullscreen quad: position + texCoord
        struct Vertex {
            var position: SIMD2<Float>
            var texCoord: SIMD2<Float>
        }
        let vertices: [Vertex] = [
            Vertex(position: SIMD2(-1, -1), texCoord: SIMD2(0, 1)),  // bottom-left
            Vertex(position: SIMD2( 1, -1), texCoord: SIMD2(1, 1)),  // bottom-right
            Vertex(position: SIMD2(-1,  1), texCoord: SIMD2(0, 0)),  // top-left
            Vertex(position: SIMD2( 1,  1), texCoord: SIMD2(1, 0)),  // top-right
        ]
        quadVertexBuffer = device.makeBuffer(bytes: vertices, length: MemoryLayout<Vertex>.stride * 4)
        let indices: [UInt16] = [0, 1, 2, 2, 1, 3]
        quadIndexBuffer = device.makeBuffer(bytes: indices, length: MemoryLayout<UInt16>.stride * 6)
    }

    private func setupPipelines(library: MTLLibrary) {
        // Threshold pass
        thresholdPipeline = makeFullscreenPipeline(
            library: library,
            vertexName: "bloom_vertex",
            fragmentName: "bloom_threshold_fragment",
            pixelFormat: .bgra8Unorm
        )

        // Horizontal blur
        blurHPipeline = makeFullscreenPipeline(
            library: library,
            vertexName: "bloom_vertex",
            fragmentName: "bloom_blur_h_fragment",
            pixelFormat: .bgra8Unorm
        )

        // Vertical blur
        blurVPipeline = makeFullscreenPipeline(
            library: library,
            vertexName: "bloom_vertex",
            fragmentName: "bloom_blur_v_fragment",
            pixelFormat: .bgra8Unorm
        )

        // Composite pass
        compositePipeline = makeFullscreenPipeline(
            library: library,
            vertexName: "bloom_vertex",
            fragmentName: "bloom_composite_fragment",
            pixelFormat: .bgra8Unorm,
            blendEnabled: false  // we write final color directly
        )
    }

    private func makeFullscreenPipeline(library: MTLLibrary, vertexName: String, fragmentName: String,
                                         pixelFormat: MTLPixelFormat, blendEnabled: Bool = true) -> MTLRenderPipelineState? {
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: vertexName)
        desc.fragmentFunction = library.makeFunction(name: fragmentName)
        desc.colorAttachments[0].pixelFormat = pixelFormat

        if blendEnabled {
            desc.colorAttachments[0].isBlendingEnabled = true
            desc.colorAttachments[0].sourceRGBBlendFactor = .one
            desc.colorAttachments[0].destinationRGBBlendFactor = .zero
            desc.colorAttachments[0].sourceAlphaBlendFactor = .one
            desc.colorAttachments[0].destinationAlphaBlendFactor = .zero
        }

        do {
            return try device.makeRenderPipelineState(descriptor: desc)
        } catch {
            debugPrint("BloomPass: Failed to create pipeline '\(fragmentName)': \(error)")
            return nil
        }
    }

    // MARK: - Texture Management

    /// Ensures offscreen textures match the current drawable size.
    func updateTextures(width: Int, height: Int) {
        guard width != fullWidth || height != fullHeight else { return }
        fullWidth = width
        fullHeight = height

        let halfW = max(width / 2, 1)
        let halfH = max(height / 2, 1)

        sceneTexture = makeTexture(width: width, height: height, usage: [.renderTarget, .shaderRead])
        brightTexture = makeTexture(width: halfW, height: halfH, usage: [.renderTarget, .shaderRead])
        blurPingTexture = makeTexture(width: halfW, height: halfH, usage: [.renderTarget, .shaderRead])
        blurPongTexture = makeTexture(width: halfW, height: halfH, usage: [.renderTarget, .shaderRead])
    }

    private func makeTexture(width: Int, height: Int, usage: MTLTextureUsage) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width, height: height,
            mipmapped: false
        )
        desc.usage = usage
        desc.storageMode = .private
        return device.makeTexture(descriptor: desc)
    }

    // MARK: - Render Pass Descriptors

    /// Creates a render pass descriptor for the scene texture (used by the main renderer).
    func sceneRenderPassDescriptor() -> MTLRenderPassDescriptor? {
        guard let sceneTex = sceneTexture else { return nil }
        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = sceneTex
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].storeAction = .store
        rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        return rpd
    }

    // MARK: - Bloom Execution

    /// Runs the full bloom pipeline: threshold → blur H → blur V → composite to drawable.
    func execute(commandBuffer: MTLCommandBuffer, drawableTexture: MTLTexture) {
        guard let thresholdPipeline = thresholdPipeline,
              let blurHPipeline = blurHPipeline,
              let blurVPipeline = blurVPipeline,
              let compositePipeline = compositePipeline,
              let sceneTex = sceneTexture,
              let brightTex = brightTexture,
              let pingTex = blurPingTexture,
              let pongTex = blurPongTexture,
              let quadVB = quadVertexBuffer,
              let quadIB = quadIndexBuffer
        else { return }

        var params = BloomParams(threshold: threshold, intensity: intensity)

        // Pass 1: Brightness threshold (scene → bright at half res)
        runFullscreenPass(
            commandBuffer: commandBuffer,
            pipeline: thresholdPipeline,
            inputTexture: sceneTex,
            outputTexture: brightTex,
            params: &params,
            quadVB: quadVB, quadIB: quadIB
        )

        // Pass 2: Horizontal blur (bright → ping)
        runFullscreenPass(
            commandBuffer: commandBuffer,
            pipeline: blurHPipeline,
            inputTexture: brightTex,
            outputTexture: pingTex,
            params: &params,
            quadVB: quadVB, quadIB: quadIB
        )

        // Pass 3: Vertical blur (ping → pong)
        runFullscreenPass(
            commandBuffer: commandBuffer,
            pipeline: blurVPipeline,
            inputTexture: pingTex,
            outputTexture: pongTex,
            params: &params,
            quadVB: quadVB, quadIB: quadIB
        )

        // Pass 4: Composite (scene + blurred bloom → drawable)
        do {
            let rpd = MTLRenderPassDescriptor()
            rpd.colorAttachments[0].texture = drawableTexture
            rpd.colorAttachments[0].loadAction = .dontCare
            rpd.colorAttachments[0].storeAction = .store

            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) else { return }
            encoder.setRenderPipelineState(compositePipeline)
            encoder.setVertexBuffer(quadVB, offset: 0, index: 0)
            encoder.setFragmentTexture(sceneTex, index: 0)   // original scene
            encoder.setFragmentTexture(pongTex, index: 1)    // blurred bloom
            encoder.setFragmentBytes(&params, length: MemoryLayout<BloomParams>.stride, index: 0)

            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: 6,
                indexType: .uint16,
                indexBuffer: quadIB,
                indexBufferOffset: 0
            )
            encoder.endEncoding()
        }
    }

    private func runFullscreenPass(commandBuffer: MTLCommandBuffer,
                                    pipeline: MTLRenderPipelineState,
                                    inputTexture: MTLTexture,
                                    outputTexture: MTLTexture,
                                    params: inout BloomParams,
                                    quadVB: MTLBuffer, quadIB: MTLBuffer) {
        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = outputTexture
        rpd.colorAttachments[0].loadAction = .dontCare
        rpd.colorAttachments[0].storeAction = .store

        guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: rpd) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(quadVB, offset: 0, index: 0)
        encoder.setFragmentTexture(inputTexture, index: 0)
        encoder.setFragmentBytes(&params, length: MemoryLayout<BloomParams>.stride, index: 0)

        encoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: 6,
            indexType: .uint16,
            indexBuffer: quadIB,
            indexBufferOffset: 0
        )
        encoder.endEncoding()
    }
}

// MARK: - Bloom Params (passed to shaders)

struct BloomParams {
    var threshold: Float
    var intensity: Float
}
