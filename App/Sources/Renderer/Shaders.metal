// Windowsill shaders. Everything is premultiplied alpha over a transparent window.
// Struct layouts must match RenderTypes.swift and WindowsillCore's ParticleInstance / PileVertex.

#include <metal_stdlib>
using namespace metal;

struct ParticleInstance {
    float2 position;   // points, y down from the top-left
    float2 size;       // across, along
    float2 direction;  // of travel, never zero
    float alpha;
    float kind;        // 0 disc, 1 streak
    float softness;
    float padding;
};

struct PileVertex {
    float2 position;
    float v;
    float alpha;
};

struct FrameUniforms {
    float2 viewportSize;
    float time;
    float daylight;
    float4 snowTint;
    float4 rainTint;
};

struct EffectUniforms {
    float2 viewportSize;
    float time;
    float fog;
    float2 sunCenter;
    float sunRadius;
    float sunIntensity;
    float4 sunColor;
    float flash;
    float moonVisible;
    float moonPhase;
    float moonRadius;
    float2 moonCenter;
    float daylight;
    float light;        // intensity tier: 0.75 subtle, 1 medium, 1.6 full
    float clouds;
    float cloudDarkness;
    float wind;
    float stars;
};

static float2 toClip(float2 points, float2 viewport) {
    return float2(points.x / viewport.x * 2.0 - 1.0, 1.0 - points.y / viewport.y * 2.0);
}

static float hash21(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1, 0));
    float c = hash21(i + float2(0, 1));
    float d = hash21(i + float2(1, 1));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbm(float2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int i = 0; i < 4; i++) {
        value += amplitude * valueNoise(p);
        p = p * 2.03 + float2(17.0, 9.0);
        amplitude *= 0.5;
    }
    return value;
}

// MARK: - Particles (snow, rain, splashes), drawn as instanced quads

struct ParticleOut {
    float4 position [[position]];
    float2 uv;
    float alpha;
    float kind;
    float softness;
};

vertex ParticleOut particle_vertex(uint vid [[vertex_id]],
                                   uint iid [[instance_id]],
                                   const device ParticleInstance *instances [[buffer(0)]],
                                   constant FrameUniforms &u [[buffer(1)]]) {
    const float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    ParticleInstance p = instances[iid];
    float2 c = corners[vid];
    float2 along = normalize(p.direction);
    float2 across = float2(-along.y, along.x);
    float2 offset = across * (c.x * p.size.x * 0.5) + along * (c.y * p.size.y * 0.5);

    ParticleOut out;
    out.position = float4(toClip(p.position + offset, u.viewportSize), 0, 1);
    out.uv = c;
    out.alpha = p.alpha;
    out.kind = p.kind;
    out.softness = p.softness;
    return out;
}

fragment float4 particle_fragment(ParticleOut in [[stage_in]],
                                  constant FrameUniforms &u [[buffer(1)]]) {
    float a;
    float3 color;
    if (in.kind < 0.5) {
        // Snow: a soft disc. A faint darker rim keeps flakes readable on light wallpapers.
        float r = length(in.uv);
        float core = 1.0 - smoothstep(1.0 - max(in.softness, 0.05), 1.0, r);
        float rim = smoothstep(0.55, 0.85, r) * (1.0 - smoothstep(0.85, 1.0, r));
        a = core * in.alpha;
        color = mix(u.snowTint.rgb, u.snowTint.rgb * 0.6, rim * 0.45);
    } else {
        // Rain: a thin streak, brightest at the head, fading along its motion blur.
        float across = 1.0 - smoothstep(0.15, 1.0, abs(in.uv.x));
        float along = smoothstep(-1.0, 0.7, in.uv.y) * (1.0 - smoothstep(0.85, 1.0, in.uv.y));
        a = across * along * in.alpha;
        color = u.rainTint.rgb;
    }
    return float4(color * a, a);
}

// MARK: - Settled snow (Dock pile, window caps)

struct PileOut {
    float4 position [[position]];
    float2 points;
    float v;
    float alpha;
};

vertex PileOut pile_vertex(uint vid [[vertex_id]],
                           const device PileVertex *vertices [[buffer(0)]],
                           constant FrameUniforms &u [[buffer(1)]]) {
    PileVertex pv = vertices[vid];
    PileOut out;
    out.position = float4(toClip(pv.position, u.viewportSize), 0, 1);
    out.points = pv.position;
    out.v = pv.v;
    out.alpha = pv.alpha;
    return out;
}

fragment float4 pile_fragment(PileOut in [[stage_in]],
                              constant FrameUniforms &u [[buffer(1)]]) {
    // Soft, feathered top edge.
    float edge = 1.0 - smoothstep(0.82, 1.0, in.v);
    // Subtle shading: cooler and a touch darker toward the base, bright at the crest.
    float shade = mix(0.84, 1.0, pow(saturate(in.v), 0.6));
    // A faint rim just under the crest so the silhouette reads on light wallpapers.
    float rim = smoothstep(0.7, 0.86, in.v) * (1.0 - smoothstep(0.86, 0.98, in.v));
    float grain = (hash21(floor(in.points * 0.5)) - 0.5) * 0.03;
    float3 color = u.snowTint.rgb * (shade + grain) * float3(0.95, 0.97, 1.0) * (1.0 - 0.1 * rim);
    float a = edge * in.alpha * 0.92;
    return float4(color * a, a);
}

// MARK: - Full-screen light: sun glow, fog, moon, lightning

struct EffectsOut {
    float4 position [[position]];
    float2 uv;
};

vertex EffectsOut effects_vertex(uint vid [[vertex_id]]) {
    const float2 positions[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    EffectsOut out;
    out.position = float4(positions[vid], 0, 1);
    out.uv = float2((positions[vid].x + 1.0) * 0.5, 1.0 - (positions[vid].y + 1.0) * 0.5);
    return out;
}

fragment float4 effects_fragment(EffectsOut in [[stage_in]],
                                 constant EffectUniforms &u [[buffer(0)]]) {
    float2 p = in.uv * u.viewportSize;
    float3 color = float3(0.0);
    float alpha = 0.0;

    if (u.sunIntensity > 0.001) {
        float d = length(p - u.sunCenter) / u.sunRadius;
        // A luminous core inside a wide, soft halo.
        float glow = (exp(-d * d * 7.0) * 0.55 + exp(-d * d * 1.8) * 0.45) * u.sunIntensity;
        glow = max(glow - 0.004, 0.0) / (1.0 - 0.004);
        // Light adds brightness rather than covering what's below: mostly additive (colour with
        // little alpha), so a warm glow over a dark wallpaper reads as sunlight, not brown haze.
        color += u.sunColor.rgb * glow;
        alpha += glow * 0.12;
    }

    // Night sky: a deep-blue glow along the top and faint, slowly twinkling stars.
    if (u.stars > 0.001 && p.y < u.viewportSize.y * 0.65) {
        float fromTop = p.y / u.viewportSize.y;
        float glow = (1.0 - smoothstep(0.0, 0.45, fromTop)) * 0.12 * u.stars * min(u.light, 1.3);
        color = color * (1.0 - glow) + float3(0.08, 0.12, 0.28) * glow;
        alpha = alpha * (1.0 - glow) + glow;

        float2 cellSize = float2(38.0, 38.0);
        float2 cell = floor(p / cellSize);
        float h = hash21(cell);
        if (h > 0.9) {
            float2 starCentre = (cell + float2(hash21(cell + 3.1), hash21(cell + 7.7)) * 0.8 + 0.1) * cellSize;
            float radius = 0.7 + 1.1 * hash21(cell + 11.3);
            float twinkle = 0.65 + 0.35 * sin(u.time * (0.35 + h * 0.6) + h * 40.0);
            float fade = 1.0 - smoothstep(0.1, 0.6, fromTop);
            float star = (1.0 - smoothstep(radius * 0.35, radius, length(p - starCentre))) * twinkle * fade;
            float a = star * 0.55 * u.stars * min(u.light, 1.4);
            color = color * (1.0 - a) + float3(0.92, 0.94, 1.0) * a;
            alpha = alpha * (1.0 - a) + a;
        }
    }

    // A faint band of cloud along the top while it rains or snows, drifting with the wind.
    if (u.clouds > 0.001 && p.y < u.viewportSize.y * 0.34) {
        float fromTop = p.y / u.viewportSize.y;
        float band = 1.0 - smoothstep(0.0, 0.34, fromTop);
        float t = u.time;
        float2 q = float2(p.x / 560.0 + t * (0.004 + 0.01 * u.wind), p.y / 240.0);
        float n = fbm(q) * 0.65 + fbm(q * 2.1 + float2(t * 0.003, 0.0)) * 0.35;
        float c = smoothstep(0.38, 0.78, n * 0.75 + band * 0.45) * band * u.clouds * 0.34 * u.light;
        c = min(c, 0.6);
        float3 pale = float3(0.88, 0.90, 0.94);
        float3 dark = float3(0.30, 0.33, 0.40);
        float3 cloudColor = mix(pale, dark, u.cloudDarkness) * mix(0.55, 1.0, u.daylight);
        color = color * (1.0 - c) + cloudColor * c;
        alpha = alpha * (1.0 - c) + c;
    }

    if (u.fog > 0.001) {
        float2 q = p / 420.0;
        float t = u.time;
        float n = fbm(q + float2(t * 0.010, t * 0.004)) * 0.6 + fbm(q * 1.9 - float2(t * 0.006, -t * 0.003)) * 0.4;
        // Stronger tiers both thicken the fog and spread it over more of the screen.
        float low = 0.32 - 0.12 * saturate(u.light - 1.0);
        float f = min(smoothstep(low, 0.85, n) * u.fog * 0.42 * u.light, 0.72);
        float3 fogColor = mix(float3(0.56, 0.59, 0.65), float3(0.88, 0.90, 0.93), u.daylight);
        color = color * (1.0 - f) + fogColor * f;
        alpha = alpha * (1.0 - f) + f;
    }

    if (u.moonVisible > 0.001) {
        float2 m = (p - u.moonCenter) / u.moonRadius;
        float r = length(m);
        float disc = 1.0 - smoothstep(0.95, 1.0, r);
        if (disc > 0.0) {
            // The terminator: an ellipse across the disc, from the real moon phase.
            float limb = sqrt(max(0.0, 1.0 - m.y * m.y));
            float c = cos(6.2831853 * u.moonPhase);
            float lit = u.moonPhase < 0.5
                ? smoothstep(c * limb - 0.05, c * limb + 0.05, m.x)
                : 1.0 - smoothstep(-c * limb - 0.05, -c * limb + 0.05, m.x);
            float a = disc * mix(0.04, 0.3, lit) * u.moonVisible;
            color = color * (1.0 - a) + float3(0.93, 0.94, 0.98) * a;
            alpha = alpha * (1.0 - a) + a;
        } else {
            float halo = exp(-(r - 1.0) * 3.5) * 0.04 * u.moonVisible;
            color += float3(0.85, 0.88, 0.95) * halo;
            alpha += halo;
        }
    }

    if (u.flash > 0.0) {
        color = color * (1.0 - u.flash) + float3(u.flash);
        alpha = alpha * (1.0 - u.flash) + u.flash;
    }

    float strongest = max(color.r, max(color.g, color.b));
    if (strongest > 1.0 / 255.0) {
        // Dither: soft gradients over large areas otherwise show 8-bit banding contours.
        color = max(color + (hash21(p + fract(u.time) * 61.0) - 0.5) / 255.0, 0.0);
        // Additive light has far more colour than alpha. Where alpha would round to 0, macOS drops
        // the pixel and its colour with it, leaving a hard edge; keep alpha at least one step.
        alpha = max(alpha, 1.0 / 255.0);
    }
    return float4(color, saturate(alpha));
}
