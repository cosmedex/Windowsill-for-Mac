// Windowsill shaders. Everything is premultiplied alpha over a transparent window.
// Struct layouts must match RenderTypes.swift and WindowsillCore's ParticleInstance / PileVertex.

#include <metal_stdlib>
using namespace metal;

struct ParticleInstance {
    float2 position;   // points, y down from the top-left
    float2 size;       // across, along
    float2 direction;  // of travel, never zero
    float alpha;
    float kind;        // 0 disc (snow, splash), 1 streak (rain), 2 raindrop on the glass
    float softness;
    float seed;        // per-flake random 0…2π, for an irregular outline
};

struct PileVertex {
    float2 position;
    float v;           // height above the snow's base, points
    float depth;       // snow depth in this column, points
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
    float frost;
    float beams;       // sunbeam strength
    float padding0;
    float padding1;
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

constant float kSnowSpread = 1.35;
constant float kRainSpread = 2.4;

struct ParticleOut {
    float4 position [[position]];
    float2 uv;
    float alpha;
    float kind;
    float softness;
    float seed;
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
    // The quad is a little larger than the particle: room for the soft darker halo (snow) or flanks
    // (rain) that keep it readable over bright wallpapers. The fragment shader scales back.
    float spread = p.kind < 0.5 ? kSnowSpread : (p.kind < 1.5 ? kRainSpread : 1.0);
    float2 offset = across * (c.x * p.size.x * 0.5 * spread) + along * (c.y * p.size.y * 0.5);

    ParticleOut out;
    out.position = float4(toClip(p.position + offset, u.viewportSize), 0, 1);
    out.uv = c;
    out.alpha = p.alpha;
    out.kind = p.kind;
    out.softness = p.softness;
    out.seed = p.seed;
    return out;
}

fragment float4 particle_fragment(ParticleOut in [[stage_in]],
                                  constant FrameUniforms &u [[buffer(1)]]) {
    float a;
    float3 color;
    if (in.kind < 0.5) {
        // Snow: a soft, slightly irregular clump (real flakes are aggregates, not discs). A faint
        // darker rim keeps flakes readable on light wallpapers.
        float angle = atan2(in.uv.y, in.uv.x);
        float outline = 1.0 - 0.12 * (0.5 + 0.5 * sin(3.0 * angle + in.seed))
                            - 0.07 * (0.5 + 0.5 * sin(5.0 * angle + in.seed * 1.7));
        float r = length(in.uv) * kSnowSpread / outline;
        float core = 1.0 - smoothstep(1.0 - max(in.softness, 0.05), 1.0, r);
        float rim = smoothstep(0.55, 0.85, r) * (1.0 - smoothstep(0.85, 1.0, r));
        a = core * in.alpha;
        color = mix(u.snowTint.rgb, u.snowTint.rgb * 0.6, rim * 0.45) * (0.94 + 0.06 * (1.0 - r));
        // Against a bright sky real snow reads slightly grey: a faint shade (alpha, no colour) keeps
        // flakes visible on white mountains and pale wallpapers.
        // The shade covers the whole flake, centre included, so on white it reads as a soft grey
        // dot, not a ring; the colour stays just under white so it still glows on dark wallpapers.
        float body = 1.0 - smoothstep(0.7, kSnowSpread, r);
        float shade = body * 0.2 * in.alpha * (1.0 - 0.7 * in.softness);
        return float4(color * a * 0.9, a + shade * (1.0 - a));
    } else if (in.kind > 1.5) {
        // A raindrop on the glass: a small lens. It can't refract the desktop (that would need screen
        // capture), so it suggests one: a dark meniscus at the edge, a faint body, a bright caustic
        // along the bottom and a crisp highlight at the top left.
        float angle = atan2(in.uv.y, in.uv.x);
        float outline = 1.0 - 0.06 * (0.5 + 0.5 * sin(2.0 * angle + in.seed));
        float r = length(in.uv) / outline;
        float body = 1.0 - smoothstep(0.86, 1.0, r);
        if (body <= 0.0) { return float4(0.0); }
        float rim = smoothstep(0.6, 0.95, r) * body;
        float caustic = smoothstep(0.25, 0.9, in.uv.y) * (1.0 - smoothstep(0.7, 0.98, r)) * 0.7;
        float highlight = 1.0 - smoothstep(0.0, 0.3, length(in.uv - float2(0.34, -0.4)));
        float light = mix(0.45, 1.0, u.daylight);
        // Premultiplied: the meniscus darkens (alpha, no colour), the light adds colour.
        float3 add = u.rainTint.rgb * (caustic * 0.5 + highlight * 0.95) * light + u.rainTint.rgb * 0.16 * body;
        float darken = rim * 0.3 + body * 0.06;
        return float4(add * in.alpha, saturate(darken + max(caustic * 0.3, highlight * 0.8)) * in.alpha);
    } else {
        // Rain: a thin streak, brightest at the head, fading along its motion blur.
        float x = abs(in.uv.x) * kRainSpread;
        float across = 1.0 - smoothstep(0.15, 1.0, x);
        float along = smoothstep(-1.0, 0.7, in.uv.y) * (1.0 - smoothstep(0.85, 1.0, in.uv.y));
        a = across * along * in.alpha;
        color = u.rainTint.rgb;
        // Faint darker flanks: rain is grey against a bright sky, bright against a dark one.
        float flank = smoothstep(0.3, 1.0, x) * (1.0 - smoothstep(1.0, kRainSpread, x));
        float shade = flank * along * in.alpha * 0.32;
        return float4(color * a, a + shade * (1.0 - a));
    }
    return float4(color * a, a);
}

// MARK: - Settled snow (Dock pile, window caps)

struct PileOut {
    float4 position [[position]];
    float2 points;
    float v;
    float depth;
};

vertex PileOut pile_vertex(uint vid [[vertex_id]],
                           const device PileVertex *vertices [[buffer(0)]],
                           constant FrameUniforms &u [[buffer(1)]]) {
    PileVertex pv = vertices[vid];
    PileOut out;
    out.position = float4(toClip(pv.position, u.viewportSize), 0, 1);
    out.points = pv.position;
    out.v = pv.v;
    out.depth = pv.depth;
    return out;
}

// The snow's surface at screen x: the heightfield's depth plus lumps. Lumps are fixed to the screen
// (no time), so the drift keeps its shape, and they scale with depth, so a dusting stays a dusting.
static float snowCrest(float x, float depth) {
    float grown = saturate(depth / 10.0);
    float hummocks = (fbm(float2(x / 52.0, 3.7)) - 0.5) * 0.36 * min(depth, 26.0);
    float clumps = (valueNoise(float2(x / 13.0, 9.1)) - 0.5) * 2.8 * grown;
    float crumbs = (valueNoise(float2(x / 4.3, 1.3)) - 0.5) * 1.1 * grown;
    return max(depth + hummocks + clumps + crumbs, 0.0);
}

fragment float4 pile_fragment(PileOut in [[stage_in]],
                              constant FrameUniforms &u [[buffer(1)]]) {
    float x = in.points.x;
    float crest = snowCrest(x, in.depth);
    float below = crest - in.v;                       // points under the surface (< 0 above it)
    float coverage = smoothstep(-0.6, 0.7, below);    // soft but defined edge, like powder
    if (coverage <= 0.0) { return float4(0.0); }

    // Light from the upper left: faces of lumps turned toward it are brighter, the others cooler.
    float slope = (snowCrest(x + 1.5, in.depth) - snowCrest(x - 1.5, in.depth)) / 3.0;
    float facing = clamp(slope * 0.9, -1.0, 1.0);
    float skin = 1.0 - smoothstep(0.0, 5.0, below);  // the few points just under the surface
    float height01 = saturate(in.v / max(crest, 1.0));
    float clumpy = fbm(float2(x / 9.0, in.v / 5.0)) - 0.5;
    float light = 0.78 + 0.15 * height01 + 0.10 * skin * facing + 0.07 * clumpy + 0.04 * skin;

    // Snow in shade is blue (it reflects the sky); in light it's a warm white.
    float3 shade = mix(float3(0.78, 0.85, 0.99), float3(1.0, 0.995, 0.975), saturate((light - 0.72) / 0.3));
    // A faint line just under the crest keeps the silhouette readable on light wallpapers.
    float rim = smoothstep(0.4, 1.2, below) * (1.0 - smoothstep(1.2, 2.6, below));
    float3 color = u.snowTint.rgb * light * shade * (1.0 - 0.07 * rim);

    // A few ice crystals catch the light near the surface.
    float2 cell = floor(float2(x, in.v) / 2.5);
    float glint = step(0.993, hash21(cell)) * skin * (0.55 + 0.45 * sin(u.time * 1.6 + hash21(cell + 5.3) * 40.0));
    color += glint * 0.35 * mix(0.4, 1.0, u.daylight);

    float a = coverage * saturate(in.depth / 1.5) * 0.94;
    return float4(min(color, float3(1.0)) * a, a);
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

        // Sunbeams: soft shafts fanning out from the sun, turning very slowly, as if through haze.
        if (u.beams > 0.001) {
            float2 toPixel = p - u.sunCenter;
            float angle = atan2(toPixel.y, toPixel.x);
            float shafts = fbm(float2(angle * 7.0 + u.time * 0.004, u.time * 0.006)) ;
            shafts = smoothstep(0.42, 0.85, shafts);
            float fall = exp(-d * 1.15) * (1.0 - exp(-d * 6.0));   // not inside the core, fading outward
            float beam = shafts * fall * u.beams;
            color += u.sunColor.rgb * beam;
            alpha += beam * 0.1;
        }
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
        float density = smoothstep(0.38, 0.78, n * 0.75 + band * 0.45);
        float c = density * band * u.clouds * 0.34 * u.light;
        c = min(c, 0.6);
        float3 pale = float3(0.88, 0.90, 0.94);
        float3 dark = float3(0.30, 0.33, 0.40);
        float3 cloudColor = mix(pale, dark, u.cloudDarkness) * mix(0.55, 1.0, u.daylight);
        // Volume: thick cores are darker, thin edges catch the light (and the sun's colour when it's low).
        float thin = 1.0 - smoothstep(0.2, 0.9, density);
        cloudColor *= mix(0.86, 1.08, thin);
        cloudColor += u.sunColor.rgb * thin * saturate(u.sunIntensity * 2.5) * 0.25;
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

    // Frost on the pane: feathery crystals creeping in from the corners and, more thinly, the edges.
    // Fixed to the screen (no time), so it costs a single still frame.
    if (u.frost > 0.001) {
        float2 size = u.viewportSize;
        float edge = min(min(p.x, size.x - p.x), min(p.y, size.y - p.y));
        float2 nearest = float2(p.x < size.x * 0.5 ? 0.0 : size.x, p.y < size.y * 0.5 ? 0.0 : size.y);
        float corner = length(p - nearest);
        float reach = (40.0 + 110.0 * u.frost) * min(u.light, 1.2);
        // In the corners, running a little way along the edges near them.
        float distanceIn = min(corner * 0.6, edge * 4.0 + corner * 0.35);
        if (distanceIn < reach + 60.0) {
            float ragged = (fbm(p / 48.0) - 0.5) * 70.0;
            float mask = 1.0 - smoothstep(reach * 0.25, reach, distanceIn + ragged);
            // Feathers radiate from the corner: noise in polar coordinates, sharpened into fine
            // needles at two scales (no grid-aligned noise, which reads as a maze).
            float2 rel = p - nearest;
            float r = length(rel);
            float angle = atan2(abs(rel.y), abs(rel.x));
            float coarse = fbm(float2(angle * 38.0, r / 22.0));
            float fine = fbm(float2(angle * 71.0 + 3.0, r / 12.0));
            float crystal = pow(1.0 - abs(coarse * 2.0 - 1.0), 10.0) * 0.6 + pow(1.0 - abs(fine * 2.0 - 1.0), 14.0) * 0.4;
            float a = (mask * mask * 0.14 + mask * crystal * 0.22) * min(u.frost, 1.0);
            float3 frostColor = mix(float3(0.70, 0.78, 0.92), float3(0.90, 0.95, 1.0), u.daylight);
            color = color * (1.0 - a) + frostColor * a;
            alpha = alpha * (1.0 - a) + a;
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
