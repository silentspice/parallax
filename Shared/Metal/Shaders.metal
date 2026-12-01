//
//  Shaders.metal
//  Parallax
//
//  Metal shaders for tactical game rendering.
//  Sprite, shape, and line pipelines for all game entities.
//

#include <metal_stdlib>
using namespace metal;

// Must match Swift SpriteVertex layout
struct VertexIn {
    packed_float2 position;
    packed_float2 texCoord;
};

// Must match Swift SpriteInstance layout (56 bytes)
struct SpriteInstance {
    packed_float2 position;   // screen-space center (pixels)
    packed_float2 size;       // screen-space size (pixels)
    packed_float2 uvOrigin;   // atlas UV origin
    packed_float2 uvSize;     // atlas UV size
    float rotation;           // radians
    float opacity;
    float tintR;
    float tintG;
    float tintB;
    float tintA;
};

// Must match Swift ShapeInstance layout (48 bytes)
struct ShapeInstance {
    packed_float2 position;   // screen-space center (pixels)
    packed_float2 size;       // screen-space size (pixels)
    float colorR;
    float colorG;
    float colorB;
    float colorA;
    float shapeType;          // 0=filled circle, 1=ring, 2=diamond, 3=triangle
    float ringWidth;          // normalized ring thickness (for type 1)
    float rotation;           // radians
    float padding;
};

// Must match Swift LineInstance layout (40 bytes)
struct LineInstance {
    packed_float2 startPos;   // screen-space start (pixels)
    packed_float2 endPos;     // screen-space end (pixels)
    float colorR;
    float colorG;
    float colorB;
    float colorA;
    float width;              // line width in pixels
    float padding;
};

// Must match Swift Uniforms layout
struct Uniforms {
    packed_float2 viewportSize;
};

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
    float4 tintColor;
    float opacity;
};

struct ShapeVertexOut {
    float4 position [[position]];
    float2 localCoord;        // -0.5 to 0.5 within quad
    float4 color;
    float shapeType;
    float ringWidth;
};

struct LineVertexOut {
    float4 position [[position]];
    float2 localCoord;        // perpendicular distance from center line
    float4 color;
};

// MARK: - Sprite Pipeline

vertex VertexOut sprite_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant VertexIn *vertices [[buffer(0)]],
    constant SpriteInstance *instances [[buffer(1)]],
    constant Uniforms &uniforms [[buffer(2)]]
) {
    VertexIn vert = vertices[vertexID];
    SpriteInstance inst = instances[instanceID];

    float2 pos = float2(vert.position);
    float2 uv = float2(vert.texCoord);
    float2 instPos = float2(inst.position);
    float2 instSize = float2(inst.size);
    float2 instUVOrigin = float2(inst.uvOrigin);
    float2 instUVSize = float2(inst.uvSize);
    float2 viewport = float2(uniforms.viewportSize);

    // Scale unit quad (-0.5..0.5) by instance size
    float2 scaled = pos * instSize;

    // Rotate around center
    float c = cos(inst.rotation);
    float s = sin(inst.rotation);
    float2 rotated = float2(
        scaled.x * c - scaled.y * s,
        scaled.x * s + scaled.y * c
    );

    // Translate to screen position
    float2 screenPos = rotated + instPos;

    // Convert screen pixels to NDC: x: [0,w] -> [-1,1], y: [0,h] -> [1,-1]
    float2 ndc = float2(
        (screenPos.x / viewport.x) * 2.0 - 1.0,
        1.0 - (screenPos.y / viewport.y) * 2.0
    );

    VertexOut out;
    out.position = float4(ndc, 0.0, 1.0);
    out.texCoord = instUVOrigin + uv * instUVSize;
    out.tintColor = float4(inst.tintR, inst.tintG, inst.tintB, inst.tintA);
    out.opacity = inst.opacity;
    return out;
}

fragment float4 sprite_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> atlas [[texture(0)]]
) {
    constexpr sampler texSampler(mag_filter::linear, min_filter::linear);
    float4 texColor = atlas.sample(texSampler, in.texCoord);

    // Apply tint (multiply) and opacity
    float4 result = texColor * in.tintColor;
    result.a *= in.opacity;
    return result;
}

// MARK: - Shape Pipeline (procedural circles, rings, diamonds)

vertex ShapeVertexOut shape_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant VertexIn *vertices [[buffer(0)]],
    constant ShapeInstance *instances [[buffer(1)]],
    constant Uniforms &uniforms [[buffer(2)]]
) {
    VertexIn vert = vertices[vertexID];
    ShapeInstance inst = instances[instanceID];

    float2 pos = float2(vert.position);
    float2 instPos = float2(inst.position);
    float2 instSize = float2(inst.size);
    float2 viewport = float2(uniforms.viewportSize);

    // Scale and rotate
    float2 scaled = pos * instSize;
    float c = cos(inst.rotation);
    float s = sin(inst.rotation);
    float2 rotated = float2(
        scaled.x * c - scaled.y * s,
        scaled.x * s + scaled.y * c
    );

    float2 screenPos = rotated + instPos;

    float2 ndc = float2(
        (screenPos.x / viewport.x) * 2.0 - 1.0,
        1.0 - (screenPos.y / viewport.y) * 2.0
    );

    ShapeVertexOut out;
    out.position = float4(ndc, 0.0, 1.0);
    out.localCoord = pos;  // -0.5 to 0.5
    out.color = float4(inst.colorR, inst.colorG, inst.colorB, inst.colorA);
    out.shapeType = inst.shapeType;
    out.ringWidth = inst.ringWidth;
    return out;
}

fragment float4 shape_fragment(
    ShapeVertexOut in [[stage_in]]
) {
    float2 uv = in.localCoord;  // -0.5 to 0.5
    float dist = length(uv);    // distance from center (0 to ~0.707)

    int shapeType = int(in.shapeType + 0.5);

    if (shapeType == 0) {
        // Filled circle with soft edge
        float alpha = 1.0 - smoothstep(0.45, 0.5, dist);
        return float4(in.color.rgb, in.color.a * alpha);
    }
    else if (shapeType == 1) {
        // Ring (stroke circle)
        float ringRadius = 0.45;
        float halfWidth = in.ringWidth * 0.5;
        float inner = ringRadius - halfWidth;
        float outer = ringRadius + halfWidth;
        float alpha = smoothstep(inner - 0.02, inner, dist) * (1.0 - smoothstep(outer, outer + 0.02, dist));
        return float4(in.color.rgb, in.color.a * alpha);
    }
    else if (shapeType == 3) {
        // Triangle pointing down (+y is down on screen): the lock marker (SSS-356)
        float halfWidth = (0.5 - uv.y) * 0.5;
        float alpha = (1.0 - smoothstep(halfWidth - 0.03, halfWidth, abs(uv.x)))
                    * smoothstep(-0.5, -0.47, uv.y);
        return float4(in.color.rgb, in.color.a * alpha);
    }
    else {
        // Diamond (filled rotated square) — rotation handled in vertex shader
        // Use L1 (manhattan) distance for diamond shape
        float diamondDist = abs(uv.x) + abs(uv.y);
        float alpha = 1.0 - smoothstep(0.45, 0.5, diamondDist);
        return float4(in.color.rgb, in.color.a * alpha);
    }
}

// MARK: - Line Pipeline (lasers, tractors)

vertex LineVertexOut line_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant VertexIn *vertices [[buffer(0)]],
    constant LineInstance *instances [[buffer(1)]],
    constant Uniforms &uniforms [[buffer(2)]]
) {
    LineInstance inst = instances[instanceID];
    VertexIn vert = vertices[vertexID];

    float2 startPos = float2(inst.startPos);
    float2 endPos = float2(inst.endPos);
    float2 viewport = float2(uniforms.viewportSize);

    // Line direction and perpendicular
    float2 dir = endPos - startPos;
    float len = length(dir);
    float2 forward = (len > 0.001) ? dir / len : float2(1, 0);
    float2 perp = float2(-forward.y, forward.x);

    // Unit quad vertex: x = along line (0 or 1), y = across line (-0.5 or 0.5)
    float2 pos = float2(vert.position);
    float along = pos.x + 0.5;  // -0.5..0.5 -> 0..1
    float across = pos.y;       // -0.5..0.5

    float2 screenPos = startPos + forward * len * along + perp * inst.width * across;

    float2 ndc = float2(
        (screenPos.x / viewport.x) * 2.0 - 1.0,
        1.0 - (screenPos.y / viewport.y) * 2.0
    );

    LineVertexOut out;
    out.position = float4(ndc, 0.0, 1.0);
    out.localCoord = float2(along, across);
    out.color = float4(inst.colorR, inst.colorG, inst.colorB, inst.colorA);
    return out;
}

fragment float4 line_fragment(
    LineVertexOut in [[stage_in]]
) {
    // Soft edge falloff across the line width
    float dist = abs(in.localCoord.y);  // 0 at center, 0.5 at edge
    float alpha = 1.0 - smoothstep(0.3, 0.5, dist);
    return float4(in.color.rgb, in.color.a * alpha);
}

// MARK: - Bloom Post-Processing

// Fullscreen quad vertex (position + texCoord, 16 bytes each)
struct BloomVertexIn {
    packed_float2 position;
    packed_float2 texCoord;
};

struct BloomVertexOut {
    float4 position [[position]];
    float2 texCoord;
};

struct BloomParams {
    float threshold;
    float intensity;
};

vertex BloomVertexOut bloom_vertex(
    uint vertexID [[vertex_id]],
    constant BloomVertexIn *vertices [[buffer(0)]]
) {
    BloomVertexIn vert = vertices[vertexID];
    BloomVertexOut out;
    out.position = float4(float2(vert.position), 0.0, 1.0);
    out.texCoord = float2(vert.texCoord);
    return out;
}

// Brightness threshold: extract pixels above luminance threshold
fragment float4 bloom_threshold_fragment(
    BloomVertexOut in [[stage_in]],
    texture2d<float> sceneTexture [[texture(0)]],
    constant BloomParams &params [[buffer(0)]]
) {
    constexpr sampler s(mag_filter::linear, min_filter::linear);
    float4 color = sceneTexture.sample(s, in.texCoord);

    float luminance = dot(color.rgb, float3(0.2126, 0.7152, 0.0722));
    float contribution = smoothstep(params.threshold, params.threshold + 0.2, luminance);

    return float4(color.rgb * contribution, 1.0);
}

// 9-tap Gaussian blur weights: sigma ~2.5
constant float gaussWeights[5] = { 0.2270270270, 0.1945945946, 0.1216216216, 0.0540540541, 0.0162162162 };
constant float gaussOffsets[5] = { 0.0, 1.3846153846, 3.2307692308, 5.0769230769, 6.9230769231 };

// Horizontal blur pass
fragment float4 bloom_blur_h_fragment(
    BloomVertexOut in [[stage_in]],
    texture2d<float> inputTexture [[texture(0)]],
    constant BloomParams &params [[buffer(0)]]
) {
    constexpr sampler s(mag_filter::linear, min_filter::linear, address::clamp_to_edge);
    float texelSize = 1.0 / float(inputTexture.get_width());

    float4 result = inputTexture.sample(s, in.texCoord) * gaussWeights[0];
    for (int i = 1; i < 5; i++) {
        float offset = gaussOffsets[i] * texelSize;
        result += inputTexture.sample(s, in.texCoord + float2(offset, 0)) * gaussWeights[i];
        result += inputTexture.sample(s, in.texCoord - float2(offset, 0)) * gaussWeights[i];
    }
    return result;
}

// Vertical blur pass
fragment float4 bloom_blur_v_fragment(
    BloomVertexOut in [[stage_in]],
    texture2d<float> inputTexture [[texture(0)]],
    constant BloomParams &params [[buffer(0)]]
) {
    constexpr sampler s(mag_filter::linear, min_filter::linear, address::clamp_to_edge);
    float texelSize = 1.0 / float(inputTexture.get_height());

    float4 result = inputTexture.sample(s, in.texCoord) * gaussWeights[0];
    for (int i = 1; i < 5; i++) {
        float offset = gaussOffsets[i] * texelSize;
        result += inputTexture.sample(s, in.texCoord + float2(0, offset)) * gaussWeights[i];
        result += inputTexture.sample(s, in.texCoord - float2(0, offset)) * gaussWeights[i];
    }
    return result;
}

// Composite: original scene + additive bloom
fragment float4 bloom_composite_fragment(
    BloomVertexOut in [[stage_in]],
    texture2d<float> sceneTexture [[texture(0)]],
    texture2d<float> bloomTexture [[texture(1)]],
    constant BloomParams &params [[buffer(0)]]
) {
    constexpr sampler s(mag_filter::linear, min_filter::linear);
    float4 scene = sceneTexture.sample(s, in.texCoord);
    float4 bloom = bloomTexture.sample(s, in.texCoord);

    // Additive blend with intensity control
    float3 result = scene.rgb + bloom.rgb * params.intensity;
    return float4(result, scene.a);
}
