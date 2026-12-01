//
//  RenderTypes.swift
//  Parallax
//
//  Shared data types between Swift and Metal shaders.
//  Layout must match exactly between the two languages.
//

import simd

/// Per-instance data for textured sprite rendering (planets, players, shields, glyphs).
struct SpriteInstance {
    var position: SIMD2<Float>    // screen-space center (pixels)
    var size: SIMD2<Float>        // screen-space size (pixels)
    var uvOrigin: SIMD2<Float>    // atlas UV origin (0-1)
    var uvSize: SIMD2<Float>      // atlas UV size (0-1)
    var rotation: Float           // radians (applied around center)
    var opacity: Float
    var tintR: Float
    var tintG: Float
    var tintB: Float
    var tintA: Float
    // Total: 56 bytes, stride: 56, alignment: 8
}

/// Per-instance data for procedural shape rendering (torpedoes, detonations, plasmas, explosions).
/// Shape types: 0=filled circle, 1=ring, 2=diamond (filled rotated square)
struct ShapeInstance {
    var position: SIMD2<Float>    // screen-space center (pixels)
    var size: SIMD2<Float>        // screen-space size (pixels)
    var colorR: Float
    var colorG: Float
    var colorB: Float
    var colorA: Float
    var shapeType: Float          // 0=filled circle, 1=ring, 2=diamond, 3=triangle (down)
    var ringWidth: Float          // ring line width (normalized 0-1, for shapeType=1)
    var rotation: Float           // radians (for diamond rotation)
    var padding: Float            // pad to 48 bytes
    // Total: 48 bytes, stride: 48, alignment: 8
}

/// Per-instance data for line rendering (lasers, tractors).
struct LineInstance {
    var startPos: SIMD2<Float>    // screen-space start (pixels)
    var endPos: SIMD2<Float>      // screen-space end (pixels)
    var colorR: Float
    var colorG: Float
    var colorB: Float
    var colorA: Float
    var width: Float              // line width in pixels
    var padding: Float            // pad to 40 bytes
    // Total: 40 bytes, stride: 40, alignment: 8
}

/// Per-frame uniforms passed to shaders.
struct Uniforms {
    var viewportSize: SIMD2<Float>
}

/// Vertex for the unit quad.
struct SpriteVertex {
    var position: SIMD2<Float>    // centered: -0.5 to 0.5
    var texCoord: SIMD2<Float>    // 0 to 1
}
