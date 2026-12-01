//
//  MetalTacticalView.swift
//  Parallax
//
//  SwiftUI wrapper for the Metal tactical renderer.
//  Uses NSViewRepresentable on macOS, UIViewRepresentable on iOS/tvOS.
//

import SwiftUI
import MetalKit
import NetrekProtocol

#if os(macOS)

struct MetalTacticalView: NSViewRepresentable {
    @ObservedObject var universe: Universe
    var me: Player

    func makeCoordinator() -> MetalTacticalRenderer {
        guard let device = MTLCreateSystemDefaultDevice(),
              let renderer = MetalTacticalRenderer(device: device) else {
            fatalError("Metal is not supported on this device")
        }
        renderer.universe = universe
        renderer.meIndex = me.playerId
        return renderer
    }

    func makeNSView(context: Context) -> MTKView {
        let mtkView = MTKView()
        mtkView.device = context.coordinator.device
        mtkView.delegate = context.coordinator
        mtkView.preferredFramesPerSecond = 60
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        mtkView.framebufferOnly = false
        return mtkView
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.meIndex = me.playerId
    }
}

#else

struct MetalTacticalView: UIViewRepresentable {
    @ObservedObject var universe: Universe
    var me: Player

    func makeCoordinator() -> MetalTacticalRenderer {
        guard let device = MTLCreateSystemDefaultDevice(),
              let renderer = MetalTacticalRenderer(device: device) else {
            fatalError("Metal is not supported on this device")
        }
        renderer.universe = universe
        renderer.meIndex = me.playerId
        return renderer
    }

    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView()
        mtkView.device = context.coordinator.device
        mtkView.delegate = context.coordinator
        mtkView.preferredFramesPerSecond = 60
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        mtkView.framebufferOnly = false
        return mtkView
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.meIndex = me.playerId
    }
}

#endif
