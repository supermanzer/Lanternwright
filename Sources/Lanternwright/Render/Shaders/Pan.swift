import Foundation

/// F13.2: a pan of the Two Lamps world. One flat sheet per pan whose fragment draws everything the law says about the water there: the white floor through it, each lamp's rings (added, as the water adds them), the salt that gathers on the
/// still lines and knits into a road, and in the fog pan the old ridge and the boat's outline. The rule is `RippleLaw`'s and the sizes are `LampPan`'s and `LampsLayout`'s, put in here, so what is drawn is what carries a player.
/// `ObjectUniforms` for this material (27): tint = the lamps' places (Ax, Az, Bx, Bz); emissive = (A's rings, B's rings, salt 0...1, 4 first pan / 5 fog pan / 6 basin), a lamp's rings as `LampsLook.Rings.packed`; lod.y = time in beats.
enum PanShaders {
    static var source: String { """
    constant float PAN_RING = \(RippleLaw.ring), PAN_BASIN_RING = \(RippleLaw.basinRing), PAN_ROAD = \(LampPan.roadHalf), PAN_REACH = \(reach), PAN_BASIN_REACH = \(basinReach), PAN_EDGE = \(LampsLook.Rings.edge);
    constant float PAN_LEAP = \(LampsLayout.leap), PAN_LEE = \(LampsLayout.lee), PAN_HALF = \(LampsLayout.first.halfWidth), PAN_NORTH = \(LampsLayout.first.north);
    constant float PAN_FRONT[2] = { \(LampsLayout.first.front), \(LampsLayout.fog.front) };
    constant float2 PAN_HULL = float2(\(LampsLayout.hull.x), \(LampsLayout.hull.y));
    constant float2 PAN_BASIN = float2(\(LampsLayout.basin.x), \(LampsLayout.basin.y));
    """ + "\n" + body }
    /// How far a lamp's rings run (m): across the pan and past its far corner.
    static let reach: Float = 60, basinReach: Float = 5

    private static let body = #"""
// `LampsLook.Rings.amount`, from its packed form: how much of a lamp's rings there is at d metres from it.
inline float pan_on(float packed, float d, float reach) {
    float w = PAN_EDGE * reach, front = fract(packed) / 0.999, tail = floor(packed) / 1000.0;
    return smoothstep(0.0, 1.0, (front * (reach + w) - d) / w) * (1.0 - smoothstep(0.0, 1.0, (tail * (reach + w) - d) / w));
}

// `TwoLamps.heave`: how high the first pan's water stands over its rest (0 in the other pans, which are drawn flat).
float pan_heave(float2 p, constant ObjectUniforms& obj) {
    if (int(obj.emissive.w + 0.5) != 4) return 0.0;
    float da = length(p - obj.tint.xy), db = length(p - obj.tint.zw), phase = obj.lod.y;
    float2 ta = 2.0 * M_PI_F * (float2(da, db) / PAN_RING - phase);
    float2 on = float2(pan_on(obj.emissive.x, da, PAN_REACH), pan_on(obj.emissive.y, db, PAN_REACH));
    float2 s = 0.5 * float2(dot(on, cos(ta)), dot(on, sin(ta)));
    float force = length(s), foot = max(abs(p.x) - 2.0, 58.0 - p.y);
    float open = smoothstep(0.0, PAN_LEE, min(min(PAN_HALF - abs(p.x), p.y - PAN_NORTH), foot));
    return PAN_LEAP * open * 0.5 * force * (force + s.x);
}

float3 pan_color(float3 P, float2 px, constant FrameUniforms& frame, constant ObjectUniforms& obj, depth2d<float> shadowMap, texture2d<float> skyLUT, texture2d<float> irradianceMap,
                 depth2d<float> shadowNear, depth2d<float> shadowMid) {
    int mode = int(obj.emissive.w + 0.5);
    bool basin = mode == 6;
    float ring = basin ? PAN_BASIN_RING : PAN_RING, reach = basin ? PAN_BASIN_REACH : PAN_REACH;
    float2 p = P.xz, a = obj.tint.xy, b = obj.tint.zw;
    float3 V = normalize(frame.cameraPos.xyz - P);
    float fpix = max(length(dfdx(P)), length(dfdy(P)));

    // The water: two sets of rings, added. One lamp alone reaches half of what two can.
    float da = length(p - a), db = length(p - b), phase = obj.lod.y;
    float onA = pan_on(obj.emissive.x, da, reach), onB = pan_on(obj.emissive.y, db, reach);
    float wave = 0.5 * (onA * cos(2.0 * M_PI_F * (da / ring - phase)) + onB * cos(2.0 * M_PI_F * (db / ring - phase)));
    float force = 0.5 * length(float2(onA + onB * cos(2.0 * M_PI_F * (da - db) / ring), onB * sin(2.0 * M_PI_F * (da - db) / ring)));          // how hard the water moves here, whatever the moment
    float crest = smoothstep(0.08, 0.85, wave), trough = smoothstep(0.08, 0.85, -wave);

    // The floor, seen through the water a little displaced by the view's slant.
    float depth = basin ? 0.1 : 0.72;
    float up = mode == 4 ? pan_heave(p, obj) : 0.0;
    float2 q = p - V.xz / max(V.y, 0.25) * (depth * 0.5 + 0.7 * up);
    float mottle = vnoiseV(float3(q * (basin ? 2.0 : 0.35), 1.0));
    float3 floorCol = mix(float3(0.23, 0.30, 0.35), float3(0.29, 0.36, 0.40), mottle);

    // The old ridge (fog pan): hard old salt, sallow so that it is not taken for a shadow, half a metre under, bent round an empty outline.
    if (mode == 5) {
        float2 h = q - PAN_HULL;
        float bulge = 1.55 * (1.0 - smoothstep(1.2, 4.2, abs(h.y)));
        float edge = 0.18 * (vnoiseV(float3(q * 1.7, 3.0)) - 0.5);
        float ridge = (1.0 - smoothstep(0.85, 1.05, abs(abs(q.x) - bulge) + edge)) * smoothstep(3.0, 1.0, q.y) * smoothstep(-30.5, -29.0, q.y);
        floorCol = mix(floorCol, float3(0.40, 0.355, 0.27), ridge * 0.9);
        float hw = 1.15 * sqrt(saturate(1.0 - pow(abs(h.y) / 2.9, 2.0)));          // the hull: a boat's plan, 5.8 m long
        float inside = step(abs(h.y), 2.9) * step(abs(h.x), hw);
        floorCol = mix(floorCol, float3(0.36, 0.43, 0.46), inside);
        float rim = step(abs(h.y), 2.95) * (1.0 - smoothstep(0.10, 0.16, abs(abs(h.x) - hw)));
        floorCol = mix(floorCol, float3(0.035, 0.03, 0.028), rim);
    }

    // F14.10 (#173, #175): the first pan's old way, from the stone foot to the stair: the same old salt, worn through and drowned.
    if (mode == 4) {
        float edge = 0.30 * (vnoiseV(float3(q * 1.3, 3.0)) - 0.5);
        float way = (1.0 - smoothstep(0.95, 1.15, abs(q.x) + edge)) * smoothstep(58.2, 57.8, q.y) * smoothstep(35.0, 35.3, q.y) * (1.0 - 0.75 * smoothstep(0.1, 0.8, up));          // lost under a crest, plain in the calm
        floorCol = mix(floorCol, float3(0.50, 0.44, 0.33) * (0.80 + 0.4 * vnoiseV(float3(q * 2.2, 9.0))), way * 0.95);
    }

    // F14.9: where the water leaps its crests break white; one lamp's rings are only paler and darker; where it lies still it is one even tone.
    float3 col = floorCol * (1.0 - 0.55 * trough) + float3(0.42, 0.52, 0.56) * crest * (mode == 4 ? 0.5 : 1.0);          // (a heaving crest has the light on it as well)
    float foam = smoothstep(0.52, 0.80, wave + 0.16 * (vnoiseV(float3(p * (basin ? 14.0 : 2.4), 2.0)) - 0.5)) * smoothstep(0.55, 0.8, force);
    col = mix(col, mode == 4 ? float3(0.55, 0.74, 0.82) : float3(0.85, 0.93, 0.95), 0.7 * foam);

    // The salt: loose grains spread evenly, and shaken along to the still lines once both lamps' rings have crossed.
    float f = da - db, line = (floor(f / ring) + 0.5) * ring;
    float slope = max(length((p - a) / max(da, 1e-3) - (p - b) / max(db, 1e-3)), 1e-4);
    float off = abs(line) < length(a - b) ? abs(f - line) / slope : 1e4;
    float unit = basin ? 0.125 : 1.0;                                    // the basin is the same thing, an eighth the size
    float knit = obj.emissive.z * (basin || p.y < PAN_FRONT[mode == 5 ? 1 : 0] ? 1.0 : 0.0);
    float road = PAN_ROAD * (basin ? 0.20 : 1.0);
    float grain = vnoiseV(float3(p * 5.0 / unit, 7.0)), fine = vnoiseV(float3(p * 17.0 / unit, 11.0));
    float speck = smoothstep(0.78, 0.86, vnoiseV(float3(p * 14.0 / unit, 5.0))) * (1.0 - smoothstep(0.01, 0.05, fpix / unit));          // grains, too small to be taken for stepping stones
    float loose = speck * 0.28 * (1.0 - knit);
    float reachOut = mix(3.2 * unit, road, smoothstep(0.0, 0.9, knit));
    // A pale drift that draws in and whitens (F14.9: it was a net of blotches over half the pan, and hid the rings).
    float gather = (1.0 - smoothstep(reachOut * 0.35, reachOut, off)) * (0.75 + 0.25 * mix(grain, fine, 0.5)) * smoothstep(0.0, 0.25, knit) * (0.35 + 0.65 * knit);
    float aa = max(fpix, 0.015 * unit);
    float solid = smoothstep(0.90, 1.0, knit) * (1.0 - smoothstep(road - aa, road + aa, off));
    float rimShade = smoothstep(0.90, 1.0, knit) * (1.0 - smoothstep(road + aa, road + 0.35 * road + 2.0 * aa, off));
    col = mix(col, float3(0.62, 0.68, 0.70), max(loose, 0.85 * gather));
    col = mix(col, float3(0.05, 0.07, 0.085), rimShade * (1.0 - solid) * 0.8);
    float3 salt = float3(0.93, 0.93, 0.90) * (0.93 + 0.10 * fine);
    col = mix(col, salt, solid);

    // Light: the sun with its shadows, and the sky; then what the still surface gives back of the sky, held down so the rings stay readable from the points.
    float3 N = float3(0.0, 1.0, 0.0);
    if (mode == 4) N = normalize(float3(pan_heave(p - float2(0.1, 0.0), obj) - pan_heave(p + float2(0.1, 0.0), obj), 0.2, pan_heave(p - float2(0.0, 0.1), obj) - pan_heave(p + float2(0.0, 0.1), obj)));
    float3 L = normalize(frame.sunDir.xyz);
    int cascade = 2;
    float shadow = sun_shadow(P, N, saturate(L.y), px, frame, shadowMap, shadowNear, shadowMid, cascade);
    float3 light = frame.sunColor.rgb * frame.sunColor.w * mix(0.55, 1.0, shadow) * saturate(dot(N, L)) / M_PI_F + irradianceMap.sample(skySampler, lut_uv(N)).rgb;
    col *= light;
    float F = min(0.02 + 0.98 * pow(1.0 - saturate(V.y), 5.0), 0.30) * (1.0 - solid);
    float3 R = float3(-V.x, max(V.y, 0.05), -V.z);
    col = mix(col, skyLUT.sample(skySampler, lut_uv(normalize(R)), level(1)).rgb, F);
    return apply_fog(col, P, frame, skyLUT);
}
"""#
}
