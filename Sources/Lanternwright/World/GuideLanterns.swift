import Metal
import simd
import Foundation

/// S04.8: the guides of the route world (S02 section 3, lever 3). On Ilse's route there is ONE lantern, Oren's, a little ahead of her along the corridor, always ahead, never reached: "he left me". On Oren's
/// route there are LAMPS Ilse left lit, one at every stand along the corridor, each coming on as he draws near: "she would not follow", yet the lamps are there. Neither can be reached or spoken to: they
/// are light, not characters. Both follow the world's Navigation corridor (`path`), so they lead where the corridor leads and nowhere else.
///
/// The logic here is pure (a path in, positions and states out) and tested; `Game.syncGuides` drives the scene items every frame; the items are built hidden by `build` (the Archive's world calls it; until it
/// lands the stand-in Glass Wood does, behind `Game.tideArchiveEnabled`).
struct GuidePath {
    let points: [SIMD2<Float>]
    let cumulative: [Float]
    var length: Float { cumulative.last ?? 0 }

    init(_ pts: [SIMD2<Float>]) {
        var p: [SIMD2<Float>] = []
        for q in pts where p.last.map({ simd_length($0 - q) > 0.01 }) ?? true { p.append(q) }
        points = p
        var c: [Float] = [0]
        for i in 1..<max(p.count, 1) { c.append(c[i - 1] + simd_length(p[i] - p[i - 1])) }
        cumulative = p.isEmpty ? [] : c
    }

    /// The point `s` metres along the path (clamped to its ends).
    func point(at s: Float) -> SIMD2<Float> {
        guard let first = points.first else { return .zero }
        guard points.count > 1 else { return first }
        let t = min(max(s, 0), length)
        var i = 1
        while i < points.count - 1 && cumulative[i] < t { i += 1 }
        let seg = max(cumulative[i] - cumulative[i - 1], 1e-4)
        return points[i - 1] + (points[i] - points[i - 1]) * ((t - cumulative[i - 1]) / seg)
    }

    /// How far along the path the nearest point to `p` is.
    func progress(of p: SIMD2<Float>) -> Float {
        guard points.count > 1 else { return 0 }
        var best = Float.infinity, at: Float = 0
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i], ab = b - a
            let t = min(max(simd_dot(p - a, ab) / max(simd_dot(ab, ab), 1e-6), 0), 1)
            let d = simd_length(p - (a + ab * t))
            if d < best { best = d; at = cumulative[i - 1] + t * simd_length(ab) }
        }
        return at
    }
}

/// F09.2 (#94, #98: "The floating light follows me away from this location if I turn around... it should stay at its final location once the player has followed it"). The guide light LEADS only while the player
/// approaches its target: it keeps `ahead` metres in front of the player along the route to the objective, never moves back (turning round does not draw it after the player), and when the player comes within
/// `settleRange` of the target it goes there and STAYS (steady glow) until the next objective relights it toward that one. Pure: a path and the player's position in, a position out.
struct GuideLight {
    static let ahead: Float = 14, settleRange: Float = 6, speed: Float = 7, settleSpeed: Float = 14
    let path: GuidePath
    /// Metres along `path` where the light is. Only ever grows.
    private(set) var s: Float
    private(set) var parked = false
    var position: SIMD2<Float> { path.point(at: s) }
    var target: SIMD2<Float> { path.points.last ?? .zero }

    /// A light for a new objective: `path` runs from where the light is to the objective; it appears `ahead` of a player standing on the path's start.
    init(path: GuidePath, player: SIMD2<Float>) {
        self.path = path
        s = min(path.progress(of: player) + GuideLight.ahead, path.length)
        if simd_length(player - (path.points.last ?? .zero)) < GuideLight.settleRange { s = path.length; parked = true }
    }

    mutating func step(dt: Float, player: SIMD2<Float>) {
        guard !parked else { return }
        let near = simd_length(player - target) < GuideLight.settleRange
        let desired = near ? path.length : min(path.progress(of: player) + GuideLight.ahead, path.length)
        s = max(s, min(desired, s + (near ? GuideLight.settleSpeed : GuideLight.speed) * dt))          // forward only, at a walking light's pace (quicker when it is going to its post)
        if s >= path.length - 0.01 { s = path.length; parked = true }
    }
}

enum GuideLanterns {
    /// F10 (A's flag): a guide light must never hang inside a CLOSED sluice gate. The Archive's sluice walk has a vertex at each room's centre, which is where the gate stands, so a route that follows the
    /// walk runs through a shut gate's collider. This takes a route and the closed gates' colliders and returns a route that keeps `clearance` metres off each: a vertex that lies too near a gate is dropped
    /// (the route's last point, where the light is going, is kept; its first is only the corridor node nearest where the light starts, which is often a gate's centre: `NavNetwork.route` returns nodes, never the start itself), and a leg that still passes too near gets a waypoint on the side it was nearer to. Pure.
    static func avoidClosedGates(_ route: [SIMD2<Float>], closed: [(center: SIMD2<Float>, radius: Float)], clearance: Float = 0.8) -> [SIMD2<Float>] {
        guard route.count > 1, !closed.isEmpty else { return route }
        var out = route.enumerated().filter { i, p in i == route.count - 1 || !closed.contains { simd_length(p - $0.center) < $0.radius + clearance } }.map(\.element)
        var i = 0
        while i + 1 < out.count, out.count < route.count + 4 * closed.count + 8 {          // (a cap: two shut gates closer than their reach could otherwise chase each other's detours for ever)
            let a = out[i], b = out[i + 1], ab = b - a
            let len2 = max(simd_dot(ab, ab), 1e-6)
            var detour: SIMD2<Float>?
            for g in closed {
                let reach = g.radius + clearance
                let t = min(max(simd_dot(g.center - a, ab) / len2, 0), 1), nearest = a + ab * t
                guard simd_length(nearest - g.center) < reach else { continue }
                var side = nearest - g.center
                if simd_length(side) < 0.05 { side = SIMD2(-ab.y, ab.x) }                       // straight through the centre: go round on the leg's left
                detour = g.center + simd_normalize(side) * (reach + 0.2)
                break
            }
            if let d = detour, simd_length(d - a) > 0.05, simd_length(d - b) > 0.05 { out.insert(d, at: i + 1) }
            i += 1
        }
        return out
    }
    /// The colliders of the Archive's gates that are shut now: the gates open in order, so those from `opened` on.
    static func closedGates(opened: Int) -> [(center: SIMD2<Float>, radius: Float)] { (0..<3).filter { $0 >= opened }.map { ArchiveProps.gateCollider($0) } }

    /// Oren's lantern stays this far ahead of the player along the path (Ilse's route), and never reaches the path's end before the player does.
    static let ahead: Float = 14
    /// Ilse's lamps: one at every `spacing` m of path, lit when the player is within `litRange` m of it along the path, and kept lit once lit.
    static let spacing: Float = 26, litRange: Float = 34
    static let maxLamps = 12
    static let lanternName = "ti_guide_lantern"
    static func lampName(_ k: Int) -> String { "ti_guide_lamp_\(k)" }

    static func lanternDistance(playerProgress: Float, pathLength: Float) -> Float { min(playerProgress + ahead, pathLength) }
    static func lampCount(pathLength: Float) -> Int { min(maxLamps, max(0, Int((pathLength / spacing).rounded(.down)))) }
    static func lampDistance(_ k: Int) -> Float { spacing * Float(k + 1) }
    /// A lamp is lit while the player is nearer than `litRange` to it, or has passed it: it never goes out behind them.
    static func lampLit(_ k: Int, playerProgress: Float) -> Bool { playerProgress >= lampDistance(k) - litRange }

    /// F09.8 (#114): Varrow's own guide light (the lens, once the quay is up; and the quay, after a stone is struck too early): hidden until the game shows it.
    /// A12 (Q142): by day the old lantern (a 0.26 m cage round a 7 cm glass bead) measured about 10 px at 12 m, a tiny white glyph on a dark hillside, and the user walked past it. The shader gives every part of an
    /// object the object's emissive (a cage glows as much as its bead), so a cage is only ever a lit silhouette; the light is now what it reads as: a 0.44 m orb with two tilted rings round it, 0.95 m across,
    /// which makes a halo at any angle, 60 px wide at 12 m and 28 px at 25 m. Only Varrow's light changes: the Archive's and the Glass Wood's (`build`) is the old lantern.
    static let varrowOrb: Float = 0.22, varrowRing: Float = 0.47
    static func buildLantern(into scene: Scene, device: MTLDevice) {
        let glass = Surface(color: SIMD3(1.0, 0.82, 0.5), roughness: 0.3, material: .emissiveGlass)
        var m = MeshBuilder()
        m.sphere(radius: varrowOrb, segments: 16, surface: glass, transform: translation(SIMD3(0, 0, 0)))
        m.torus(major: varrowRing, minor: 0.018, segments: 36, sides: 6, surface: glass, transform: rotationX(0.35))
        m.torus(major: varrowRing * 0.82, minor: 0.014, segments: 36, sides: 6, surface: glass, transform: rotationZ(1.1) * rotationX(-0.4))
        var u = ObjectUniforms(model: matrix_identity_float4x4); u.emissive = SIMD4(1.0, 0.72, 0.3, 2.4)
        scene.add(lanternName, mesh: m.build(device: device, label: "guide lantern"), uniforms: u, hidden: true)
    }

    /// The items: one lantern and `maxLamps` lamps, hidden until the game shows them. A small post with a cage and a core that is the light.
    static func build(into scene: Scene, device: MTLDevice, chainMap: Bool = true) {
        let hidden = true                                                  // `Game` shows what it needs: the guides while a route is on (syncGuides), the stand-in's map only when the Glass Wood stands in for the Archive
        let iron = Surface(color: SIMD3(0.05, 0.055, 0.07), roughness: 0.5, material: .iron)
        let glass = Surface(color: SIMD3(1.0, 0.82, 0.5), roughness: 0.3, material: .emissiveGlass)
        func lantern(post: Bool) -> MeshBuilder {
            var m = MeshBuilder()
            if post { m.cylinder(radiusTop: 0.03, radiusBottom: 0.04, height: 1.4, segments: 8, smooth: true, surface: iron, transform: matrix_identity_float4x4) }
            let y: Float = post ? 1.5 : 0
            m.box(size: SIMD3(0.2, 0.03, 0.2), surface: iron, transform: translation(SIMD3(0, y - 0.13, 0)))
            m.box(size: SIMD3(0.2, 0.03, 0.2), surface: iron, transform: translation(SIMD3(0, y + 0.13, 0)))
            for sx: Float in [-1, 1] { for sz: Float in [-1, 1] { m.box(size: SIMD3(0.02, 0.26, 0.02), surface: iron, transform: translation(SIMD3(sx * 0.09, y, sz * 0.09))) } }
            m.sphere(radius: 0.07, segments: 10, surface: glass, transform: translation(SIMD3(0, y, 0)))
            return m
        }
        // The chain map (S04.8, `ChainMap`): a slate slab on a post with the brass pins on it; read like the door note. Placed by the stand-in until the Archive's own spot lands.
        if chainMap {
            let slate = Surface(color: SIMD3(0.16, 0.19, 0.2), roughness: 0.8, material: .dressed)
            let brass = Surface(color: SIMD3(0.7, 0.55, 0.22), roughness: 0.35, material: .paleMetal)
            var map = MeshBuilder()
            map.cylinder(radiusTop: 0.05, radiusBottom: 0.07, height: 1.0, segments: 8, smooth: true, surface: iron, transform: matrix_identity_float4x4)
            map.box(size: SIMD3(1.1, 0.7, 0.05), surface: slate, transform: translation(SIMD3(0, 1.25, 0)) * rotationX(-0.35))
            for p in ChainMap.pins { map.sphere(radius: 0.025, segments: 8, surface: brass, transform: translation(SIMD3(Float(p.x - 0.5) * 1.0, 1.25 + Float(0.5 - p.y) * 0.6, 0.04)) * rotationX(0)) }
            let at = TideStandIn.mapPosition(scene: scene)
            scene.add(ChainMap.interactableName, mesh: map.build(device: device, label: "chain map"), uniforms: ObjectUniforms(model: translation(SIMD3(at.x, at.y - 0.5, at.z))), hidden: hidden)
        }
        var u = ObjectUniforms(model: matrix_identity_float4x4); u.emissive = SIMD4(1.0, 0.72, 0.3, 2.4)
        scene.add(lanternName, mesh: lantern(post: false).build(device: device, label: "guide lantern"), uniforms: u, hidden: hidden)
        for k in 0..<maxLamps {
            var l = ObjectUniforms(model: matrix_identity_float4x4); l.emissive = SIMD4(1.0, 0.72, 0.3, 0)
            scene.add(lampName(k), mesh: lantern(post: true).build(device: device, label: "guide lamp"), uniforms: l, hidden: hidden)
        }
    }
}
