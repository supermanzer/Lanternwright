import Foundation
import Metal
import simd

/// Everything about the Two Lamps that can be seen to change, in one value: the game fills it every tick and a screenshot fills it from a name, and `TwoLamps.show` draws it. Nothing here decides anything.
struct LampsLook {
    enum Lantern { case hull, hand, cradle }
    var side: PageAuthor = .ilse
    var pans = LampsLook.asFound(.ilse)
    /// A lamp's rings: how far the first has run from it (`front`) and, once it is lifted, how far the last (`tail`), each 0...1 of the pan's reach. The two are apart so that rings cut short still run out across the water.
    struct Rings: Equatable {
        var front: Float = 0, tail: Float = 0
        init(full: Bool = false) { front = full ? 1 : 0 }
        /// The rings come up and die away over this share of the reach, not at a line.
        static let edge: Float = 0.25
        mutating func step(_ dt: Float, on: Bool, seconds: Float) {
            guard on || front > 0 else { return }
            if front < 1 { front = min(1, front + dt / seconds) }
            if !on || tail > 0 { tail += dt / seconds * (on ? 3 : 1); if tail >= 1 { front = 0; tail = 0 } }
        }
        /// 0...1: how much of them there is at `d` metres (`pan_on` in Pan.swift is the same).
        func amount(_ d: Float, _ reach: Float) -> Float {
            let w = Self.edge * reach
            return smoothstep(0, 1, (front * (reach + w) - d) / w) * (1 - smoothstep(0, 1, (tail * (reach + w) - d) / w))
        }
        /// Both in one number, for the shader: the tail in thousandths before the point, the front after it.
        var packed: Float { (tail * 1000).rounded() + min(front, 1) * 0.999 }
    }
    var rings = [[Rings(), Rings()], [Rings(), Rings()]]
    /// Each lamp (and the basin's second float) on its way: 0 in the water, 1 hung up.
    var raised = [[Glide(1), Glide(1)], [Glide(1), Glide(1)]], basinRaised = Glide(1)
    var basinDown = false, basinRings = [Rings(full: true), Rings()], basinKnit: Float = 0
    /// The gate, 0 shut to 1 latched open, and how hard the water moves at its float and at the bell (eased: heavy things take a few beats).
    var gate: Float = 0, bob: Float = 0, swing: Float = 0
    var lantern = Lantern.hull
    /// 0...1: how far through the hold on a mark, and how far the world has answered an ending.
    var hold: Float = 0, answer: Float = 0
    var ending: LampEnding?
    var time: Float = 0
    /// The time a named state is drawn at (a screenshot's `--clock`).
    nonisolated(unsafe) static var stillClock: Float = 0

    /// As the player finds the pans (plan 5.1, 5.2): the near sibling's lamp one notch back in the first, all lifted.
    static func asFound(_ side: PageAuthor) -> [LampPan] {
        [LampPan(shape: LampsLayout.first, notch: side == .oren ? [0, 1] : [1, 0]), LampPan(shape: LampsLayout.fog, notch: [1, 2])]
    }

    /// `lamps:1D0D:1D2D:g` = both pans with every lamp's notch and D (down) or U (up), then letters: g gate open, b basin float down, t lantern taken, c lantern in the cradle, o Oren's route,
    /// 1/2/3 the endings (Ilse, Oren, both). Everything is settled: rings across, salt knit, the bell at its swing. `lamps` alone is the world as found.
    static func named(_ s: String) -> LampsLook {
        let parts = s.split(separator: ":", omittingEmptySubsequences: false).map(String.init), opts = parts.count > 3 ? parts[3] : ""
        var l = LampsLook()
        l.time = stillClock
        if opts.contains("o") { l.side = .oren }
        l.pans = asFound(l.side)
        for k in 0..<2 where parts.count > k + 1 {
            let c = Array(parts[k + 1]); guard c.count == 4 else { continue }
            l.pans[k] = LampPan(shape: LampsLayout.shapes[k], notch: [Int(String(c[0])) ?? 0, Int(String(c[2])) ?? 0], down: [c[1] == "D", c[3] == "D"])
            l.pans[k].settle()
            l.rings[k] = l.pans[k].down.map { Rings(full: $0) }; l.raised[k] = l.pans[k].down.map { Glide($0 ? 0 : 1) }
        }
        l.bob = l.pans[0].strength(LampsLayout.gateFloat); l.swing = l.pans[1].strength(LampsLayout.bell)
        if opts.contains("g") { l.gate = 1 }
        if opts.contains("b") { l.basinDown = true; l.basinRings = [Rings(full: true), Rings(full: true)]; l.basinRaised = Glide(0); l.basinKnit = 1 }
        if opts.contains("t") { l.lantern = .hand }
        if opts.contains("c") { l.lantern = .cradle; l.hold = 0 }
        for (c, e) in [("1", LampEnding.ilse), ("2", .oren), ("3", .both)] where opts.contains(c) { l.ending = e; l.answer = 1; l.hold = 1; l.lantern = .cradle }
        return l
    }
}

/// F13.2: the finale world, in plain shapes (docs/plans/F13-finale-world.md section 3). The stone is boxes, the water is `PanShaders`, and everything that moves is drawn from a `LampsLook`.
enum TwoLamps {
    static let returnIDs = ["tl_return_ilse", "tl_return_oren"]
    static func side(_ i: Int) -> Float { i == 0 ? -1 : 1 }

    static let stone = Surface(color: SIMD3(0.44, 0.43, 0.41), roughness: 0.9, material: .standard)
    static let tread = Surface(color: SIMD3(0.56, 0.55, 0.52), roughness: 0.9, material: .standard)
    static let paving = Surface(color: SIMD3(0.66, 0.64, 0.58), roughness: 0.9, material: .standard)
    static let iron = Surface(color: SIMD3(0.07, 0.075, 0.08), roughness: 0.6, material: .standard)
    static let brass = Surface(color: SIMD3(0.62, 0.43, 0.17), roughness: 0.3, material: .standard)
    static let wood = Surface(color: SIMD3(0.24, 0.16, 0.10), roughness: 0.8, material: .standard)
    static let saltWhite = Surface(color: SIMD3(0.85, 0.85, 0.82), roughness: 0.9, material: .standard)
    static let glow = Surface(color: SIMD3(0.9, 0.8, 0.6), roughness: 0.5, material: .standard)

    /// How far a lifted lamp hangs above its working height, and a latched gate above its sill.
    static let lift: Float = 2.4, gateRise: Float = 2.6
    /// The cradle's height over the stand when its lamp is in the water.
    static let cradleUp: Float = 1.55
    static func cradle(_ i: Int, pan: LampPan, raised: Float? = nil) -> SIMD3<Float> {
        let l = pan.lamp(i); return SIMD3(l.x - side(i) * 0.35, LampsLayout.upperTop + cradleUp + lift * (raised ?? (pan.down[i] ? 0 : 1)), l.y)
    }
    /// How deep a lamp and a basin float dip, and the height each is drawn at (over its place in the water): the dip fades in as it comes down, so it may arrive at any moment of the beat.
    static let dip: Float = 0.12, basinDip: Float = 0.03, basinLift: Float = 0.88
    static func ride(_ raised: Float, lift: Float, dip: Float, beat: Float) -> Float { lift * raised - (1 - raised) * dip * (0.5 - 0.5 * cos(beat)) }

    static func build(device: MTLDevice) -> Scene {
        let scene = Scene(kind: .twoLamps)
        scene.terrain = Terrain(spec: .twoLamps)
        for chunk in TerrainMesh.buildChunks(terrain: scene.terrain, device: device) { scene.add(chunk.name, mesh: chunk.mesh, uniforms: chunk.uniforms) }
        scene.maxDrop = LampsLayout.maxDrop
        scene.pans = LampsLook.asFound(.ilse)
        func add(_ name: String, hidden: Bool = false, _ make: (inout MeshBuilder) -> Void) { var b = MeshBuilder(); make(&b); scene.add(name, mesh: b.build(device: device, label: name), hidden: hidden) }
        let floor = LampsLayout.floor - 0.3

        // Stone: slabs, stairs, kerbs.
        add("tl_stone") { b in
            for s in LampsLayout.slabs { slab(&b, s, floor, stone) }
            for st in LampsLayout.stairs { for (k, s) in LampsLayout.steps(st).enumerated() { slab(&b, s, floor, k % 2 == 0 ? tread : stone) } }
            for (k, p) in LampsLayout.shapes.enumerated() {
                let south = LampsLayout.panSouth[k]
                for x in [-1, 1] as [Float] { slab(&b, .init(x0: x * p.halfWidth + min(0, x * 0.4), x1: x * p.halfWidth + max(0, x * 0.4), z0: p.north, z1: south, top: 0.14), floor, stone) }
                if k == 1 { slab(&b, .init(x0: -p.halfWidth, x1: p.halfWidth, z0: p.north - 0.4, z1: p.north, top: 0.14), floor, stone) }
            }
        }
        // The paved way: from each landing to the basin and on to the lower point (lighter flags, flush).
        add("tl_paving") { b in
            func way(_ a: SIMD2<Float>, _ c: SIMD2<Float>, _ y: Float) {
                let d = c - a, n = max(1, Int(simd_length(d) / 1.1)), yaw = atan2(d.x, d.y)
                for i in 0...n { let p = a + d * (Float(i) / Float(n)); b.box(size: SIMD3(1.5, 0.03, 0.9), surface: paving, transform: translation(SIMD3(p.x, y + 0.012, p.y)) * rotationY(yaw)) }
            }
            for s in [-1, 1] as [Float] { way(SIMD2(s * 14, 93), SIMD2(s * 4.6, 80), 1.5); way(SIMD2(s * 4.6, 80), SIMD2(s * 1.2, 72.5), 1.5) }
            way(SIMD2(0, 71.5), SIMD2(0, 63.6), 1.5); way(SIMD2(0, 24.4), SIMD2(0, 21.2), 4)
        }
        for s in LampsLayout.slabs { scene.platforms.append(.init(center: SIMD2((s.x0 + s.x1) / 2, (s.z0 + s.z1) / 2), halfSize: SIMD2((s.x1 - s.x0) / 2, (s.z1 - s.z0) / 2), top: s.top)) }
        // F14.11 (#174): what is drawn as a stair is stair, over its whole width. (The strips were 0.35 m narrower on each side, and beyond them the ground was the pan's floor: a player there was refused every step, on treads they could see.)
        for st in LampsLayout.stairs { scene.walkables.append(Walkable(a: SIMD2(0, st.z0), b: SIMD2(0, st.z1), halfWidth: st.half, y0: st.y0, y1: st.y1, surface: .stone)) }
        for w in LampsLayout.wallRounds { scene.colliders.addCylinder(center: w, radius: LampsLayout.wallRound, minY: -1, maxY: LampsLayout.upperTop - 0.1) }

        // The basin: a bowl to look down into, its two floats on a gallows, and the lever that lowers the second.
        let c = LampsLayout.basin, r = LampsLayout.basinRadius, wy = LampsLayout.basinWater
        add("tl_bowl") { b in
            b.cylinder(radiusTop: r + 0.25, radiusBottom: r + 0.1, height: wy - 0.03 - LampsLayout.lowerTop, segments: 64, surface: stone, transform: translation(SIMD3(c.x, LampsLayout.lowerTop, c.y)))
            b.torus(major: r + 0.12, minor: 0.14, segments: 64, sides: 10, surface: tread, transform: translation(SIMD3(c.x, wy, c.y)))
            for f in LampsLayout.basinFloats { b.box(size: SIMD3(0.06, 0.06, 3.3), surface: iron, transform: translation(SIMD3(f.x, wy + 1.5, f.y + 1.6))) }
            b.box(size: SIMD3(2.3, 0.08, 0.08), surface: brass, transform: translation(SIMD3(0, wy + 1.5, c.y + 3.2)))
            for x in [-1.1, 1.1] as [Float] { b.box(size: SIMD3(0.09, wy + 1.5 - LampsLayout.lowerTop, 0.09), surface: iron, transform: translation(SIMD3(x, (wy + 1.5 + LampsLayout.lowerTop) / 2, c.y + 3.25))) }
        }
        add("tl_pan_basin") { b in b.cylinder(radiusTop: r + 0.02, radiusBottom: r + 0.02, height: 0.02, segments: 64, surface: Surface(color: .one, material: .pan), transform: translation(SIMD3(c.x, wy - 0.02, c.y))) }
        for i in 0..<2 { add("tl_basin_float\(i)") { b in
            b.sphere(radius: 0.10, segments: 16, surface: brass); b.cylinder(radiusTop: 0.012, radiusBottom: 0.012, height: 1.5, segments: 8, surface: iron)
        } }
        post(add, "tl_basin_winch", LampsLayout.basinWinch, base: LampsLayout.lowerTop)
        scene.colliders.addCylinder(center: c, radius: r + 0.2, minY: 0, maxY: 4)

        // The two pans, their water, and the machines on the points.
        for (k, p) in LampsLayout.shapes.enumerated() {
            let south = LampsLayout.panSouth[k], mid = (p.north + south) / 2
            add("tl_pan\(k)") { b in b.plane(width: p.halfWidth * 2, depth: south - p.north, grid: k == 0 ? 96 : 1, surface: Surface(color: .one, material: .pan), transform: translation(SIMD3(0, LampsLayout.pan, mid))) }
            let top = LampsLayout.standTop[k], half = LampsLayout.standHalf[k], drive = p.front + (k == 0 ? 4.4 : 7.2)
            // One shaft, from side to side across the point: why the two lamps can only dip together.
            add("tl_shaft\(k)") { b in
                b.cylinder(radiusTop: 0.09, radiusBottom: 0.09, height: p.lampX * 2, segments: 12, surface: brass, transform: translation(SIMD3(p.lampX, top + 0.06, drive)) * rotationZ(.pi / 2))
                for i in 0..<2 { b.cylinder(radiusTop: 0.32, radiusBottom: 0.32, height: 0.12, segments: 20, surface: brass, transform: translation(SIMD3(side(i) * (half - 0.1) + 0.06, top + 0.06, drive)) * rotationZ(.pi / 2)) }
            }
            for i in 0..<2 {
                let s = side(i)
                add("tl_rail\(k)_\(i)") { b in
                    b.box(size: SIMD3(0.14, 0.12, 8.6), surface: iron, transform: translation(SIMD3(s * (half - 0.12), top + 0.06, p.front + 4)))
                    for n in 0..<LampPan.notches { b.box(size: SIMD3(0.5, 0.05, 0.12), surface: brass, transform: translation(SIMD3(s * (half - 0.3), top + 0.03, p.front + Float(n) * LampPan.notchStep))) }
                }
                // Its foot on the rail, an arm out over the water, and a sleeve the lamp's pole slides in.
                let out = p.lampX - half
                add("tl_carriage\(k)_\(i)") { b in
                    b.box(size: SIMD3(0.36, 0.3, 0.6), surface: wood, transform: translation(SIMD3(-s * (out + 0.12), top + 0.2, 0)))
                    b.box(size: SIMD3(out + 0.3, 0.12, 0.16), surface: iron, transform: translation(SIMD3(-s * out / 2, top + 0.32, 0)))
                    b.cylinder(radiusTop: 0.13, radiusBottom: 0.13, height: 0.4, segments: 14, surface: brass, transform: translation(SIMD3(0, top + 0.12, 0)))
                }
                add("tl_lamp\(k)_\(i)") { b in                                 // origin at the water
                    b.sphere(radius: 0.45, segments: 20, surface: brass, transform: translation(SIMD3(0, 0.1, 0)))
                    b.cylinder(radiusTop: 0.05, radiusBottom: 0.05, height: top + 1.9, segments: 10, surface: iron, transform: translation(SIMD3(0, 0.3, 0)))
                }
                add("tl_flame\(k)_\(i)") { b in b.sphere(radius: 0.2, segments: 16, surface: glow, transform: translation(SIMD3(0, top + 2.3, 0))) }
                post(add, "tl_winch\(k)_\(i)", LampsLayout.winch(k, i), base: top)
                add("tl_slider\(k)_\(i)") { b in
                    let q = LampsLayout.slider(k, i)
                    b.box(size: SIMD3(0.12, q.y - top, 0.12), surface: iron, transform: translation(SIMD3(q.x, (q.y + top) / 2, q.z)))
                    b.box(size: SIMD3(0.10, 0.07, 1.1), surface: iron, transform: translation(q))
                    for n in 0..<LampPan.notches { b.box(size: SIMD3(0.14, 0.03, 0.03), surface: brass, transform: translation(q + SIMD3(0, 0.04, Float(n - 2) * 0.24))) }
                }
                add("tl_knob\(k)_\(i)") { b in b.sphere(radius: 0.09, segments: 14, surface: brass, transform: translation(SIMD3(0, 0.12, 0))) }
                if k == 1 {
                    add("tl_cradle_\(i)") { b in
                        b.box(size: SIMD3(0.42, 0.05, 0.42), surface: brass, transform: translation(SIMD3(0, -0.2, 0)))
                        for x in [-1, 1] as [Float] { for z in [-1, 1] as [Float] { b.box(size: SIMD3(0.035, 0.42, 0.035), surface: brass, transform: translation(SIMD3(x * 0.19, 0, z * 0.19))) } }
                    }
                    add("tl_lid_\(i)", hidden: true) { b in b.box(size: SIMD3(0.44, 0.46, 0.44), surface: iron, transform: translation(SIMD3(0, 0.01, 0))) }          // the other sibling's stays shut
                    // Where each of them stood: the salt worn off the stone, and a reed that nods when the other's lamp dips (plan section 6).
                    add("tl_worn_\(i)") { b in
                        b.cylinder(radiusTop: 1.0, radiusBottom: 1.0, height: 0.012, segments: 28, surface: saltWhite, transform: translation(SIMD3(s * LampsLayout.worn.x, top, LampsLayout.worn.y)))
                        for f in [-0.17, 0.17] as [Float] { b.box(size: SIMD3(0.13, 0.012, 0.34), surface: Surface(color: SIMD3(0.16, 0.15, 0.14), roughness: 0.95), transform: translation(SIMD3(s * LampsLayout.worn.x + f, top + 0.014, LampsLayout.worn.y - 0.2))) }
                    }
                    add("tl_reed_\(i)") { b in b.cylinder(radiusTop: 0.012, radiusBottom: 0.03, height: 1.7, segments: 8, surface: Surface(color: SIMD3(0.30, 0.33, 0.14), roughness: 0.8)); b.sphere(radius: 0.06, segments: 10, surface: wood, transform: translation(SIMD3(0, 1.7, 0))) }
                }
            }
        }
        // The first pan's gate: bars, hung on the float in front of it by a chain anyone can follow.
        let g = LampsLayout.gateFloat
        add("tl_gate") { b in
            for i in 0..<9 { b.box(size: SIMD3(0.09, LampsLayout.gateHeight, 0.09), surface: iron, transform: translation(SIMD3(-1.8 + 0.45 * Float(i), LampsLayout.foot + LampsLayout.gateHeight / 2, 0))) }
            for y in [0.35, 1.3, 2.35] as [Float] { b.box(size: SIMD3(4, 0.12, 0.11), surface: iron, transform: translation(SIMD3(0, LampsLayout.foot + y, 0))) }
            b.box(size: SIMD3(0.14, 0.14, g.y - LampsLayout.gateZ), surface: brass, transform: translation(SIMD3(0, 1.9, (g.y - LampsLayout.gateZ) / 2)))          // the arm that carries it
            for k in 0..<6 { b.torus(major: 0.10, minor: 0.028, segments: 14, sides: 6, surface: brass, transform: translation(SIMD3(0, 1.8 - 0.19 * Float(k), g.y - LampsLayout.gateZ)) * rotationY(k % 2 == 0 ? 0 : .pi / 2)) }
        }
        add("tl_gate_float") { b in b.cylinder(radiusTop: 0.62, radiusBottom: 0.62, height: 0.75, segments: 24, surface: Surface(color: SIMD3(0.55, 0.20, 0.10), roughness: 0.6)); b.cylinder(radiusTop: 0.64, radiusBottom: 0.64, height: 0.12, segments: 24, surface: saltWhite, transform: translation(SIMD3(0, 0.34, 0))) }
        add("tl_gate_frame") { b in for x in [-1, 1] as [Float] { b.box(size: SIMD3(0.22, 6.2, 0.26), surface: tread, transform: translation(SIMD3(x * 1.95, 3.1, LampsLayout.gateZ))) }; b.box(size: SIMD3(4.3, 0.26, 0.3), surface: tread, transform: translation(SIMD3(0, 6.2, LampsLayout.gateZ))) }
        for i in 0..<9 { scene.colliders.addCylinder(center: SIMD2(-1.8 + 0.45 * Float(i), LampsLayout.gateZ), radius: 0.25, minY: -1, maxY: 2.6) }

        // F14.9: the row of floats before the far wall: what the water does there, from side to side, to be read from the lamps 25 m off.
        for i in LampsLayout.corks.indices { add("tl_cork\(i)") { b in
            b.cylinder(radiusTop: 0.42, radiusBottom: 0.42, height: 0.30, segments: 18, surface: Surface(color: SIMD3(0.55, 0.20, 0.10), roughness: 0.6), transform: translation(SIMD3(0, -0.10, 0)))
            b.cylinder(radiusTop: 0.06, radiusBottom: 0.06, height: LampsLayout.corkStaff, segments: 8, surface: iron)
            b.sphere(radius: 0.28, segments: 16, surface: Surface(color: SIMD3(0.55, 0.20, 0.10), roughness: 0.6), transform: translation(SIMD3(0, LampsLayout.corkStaff, 0)))
        } }
        add("tl_rest_line") { b in for x in [-1, 1] as [Float] { b.box(size: SIMD3(LampsLayout.first.halfWidth - 2.1, 0.11, 0.02), surface: iron, transform: translation(SIMD3(x * (LampsLayout.first.halfWidth + 2.1) / 2, LampsLayout.pan + LampsLayout.corkStaff, 35.21))) } }

        // The hull's lantern on its salt, the coiled rope, the bell on its mast with its two marks.
        add("tl_block") { b in b.cylinder(radiusTop: 0.24, radiusBottom: 0.55, height: 1.02, segments: 9, smooth: false, surface: saltWhite, transform: translation(SIMD3(LampsLayout.hull.x, LampsLayout.floor, LampsLayout.hull.y))) }
        add("tl_lantern") { b in
            b.cylinder(radiusTop: 0.10, radiusBottom: 0.10, height: 0.22, segments: 14, surface: glow, transform: translation(SIMD3(0, -0.11, 0)))
        }
        add("tl_lantern_frame") { b in
            b.cylinder(radiusTop: 0.13, radiusBottom: 0.15, height: 0.04, segments: 14, surface: iron, transform: translation(SIMD3(0, -0.15, 0))); b.cone(radius: 0.14, height: 0.10, segments: 14, surface: iron, transform: translation(SIMD3(0, 0.11, 0)))
            b.torus(major: 0.06, minor: 0.012, segments: 16, sides: 6, surface: iron, transform: translation(SIMD3(0, 0.25, 0)) * rotationX(.pi / 2))
        }
        add("tl_rope") { b in for k in 0..<4 { b.torus(major: 0.24 - 0.02 * Float(k), minor: 0.028, segments: 24, sides: 6, surface: Surface(color: SIMD3(0.42, 0.32, 0.18), roughness: 0.9), transform: translation(SIMD3(-0.62, 0.05 + 0.05 * Float(k), LampsLayout.hull.y + 0.5))) }
            b.cylinder(radiusTop: 0.32, radiusBottom: 0.5, height: 0.74, segments: 9, smooth: false, surface: saltWhite, transform: translation(SIMD3(-0.62, LampsLayout.floor, LampsLayout.hull.y + 0.5))) }
        add("tl_hump") { b in b.cylinder(radiusTop: 0.42, radiusBottom: 0.6, height: 0.16 - LampsLayout.floor, segments: 9, smooth: false, surface: saltWhite, transform: translation(SIMD3(LampsLayout.hullPage.x, LampsLayout.floor, LampsLayout.hullPage.y))) }
        let sheet = PuzzleProps.pageMesh().build(device: device, label: "lamps page")
        for n in TwoLampsPuzzle.pageIDs { scene.add("page_\(n)", mesh: sheet); _ = layPage(scene, n, side: .ilse) }
        let bell = LampsLayout.bell, py = LampsLayout.bellPivot, arm = LampsLayout.bellArm
        add("tl_mast") { b in
            b.tube(points: [SIMD3(0, LampsLayout.floor, bell.y - 1.6), SIMD3(0, py + 1.2, bell.y - 1.6)], radii: [0.30, 0.20], sides: 12, surface: wood)          // one mast, behind: nothing stands before a mark
            b.box(size: SIMD3(0.3, 0.3, 2.2), surface: wood, transform: translation(SIMD3(0, py + 0.2, bell.y - 0.7)))
            let arc = (0...24).map { k -> SIMD3<Float> in let t = LampsLayout.bellSwing * 1.12 * (Float(k) / 12 - 1); return SIMD3((arm + 0.25) * sin(t), py - (arm + 0.25) * cos(t), bell.y - 0.7) }
            b.tube(points: arc, radii: Array(repeating: 0.09, count: arc.count), sides: 8, surface: iron)          // the crossbar behind it
        }
        add("tl_marks") { b in for m in [LampRules.lowMark, LampRules.highMark] { for x in [-1, 1] as [Float] {
            let t = LampsLayout.bellSwing * m * x, d = SIMD3<Float>(sin(t), -cos(t), 0)
            b.box(size: SIMD3(0.42, 1.7, 0.12), surface: Surface(color: SIMD3(0.20, 0.13, 0.05), roughness: 0.6), transform: translation(SIMD3(0, py, bell.y - 0.55) + d * (arm + 0.25)) * rotationZ(t))
        } } }
        add("tl_bell") { b in                                                  // origin at the pivot, hanging down
            b.cylinder(radiusTop: 0.05, radiusBottom: 0.05, height: arm - 0.9, segments: 8, surface: iron, transform: translation(SIMD3(0, -(arm - 0.9), 0)))
            b.cylinder(radiusTop: 0.5, radiusBottom: 1.15, height: 1.7, segments: 24, surface: Surface(color: SIMD3(0.30, 0.22, 0.10), roughness: 0.4), transform: translation(SIMD3(0, -3.6, 0)))
            b.sphere(radius: 0.55, segments: 18, surface: Surface(color: SIMD3(0.30, 0.22, 0.10), roughness: 0.4), transform: translation(SIMD3(0, -1.9, 0)))
        }
        add("tl_tail") { b in b.sphere(radius: 0.34, segments: 18, surface: glow, transform: translation(SIMD3(0, -arm, 0))) }

        // Oren's side: the last trees of the wood, standing in salt.
        for (n, p) in LampsLayout.trees.enumerated() {
            add("tl_tree\(n)") { b in
                let h = 7 + 1.3 * Float(n % 3)
                b.cylinder(radiusTop: 0.12, radiusBottom: 0.28, height: h, segments: 8, surface: wood, transform: translation(SIMD3(p.x, LampsLayout.floor, p.y)))
                for k in 0..<3 { b.cone(radius: 1.9 - 0.5 * Float(k), height: 3, segments: 9, smooth: false, surface: Surface(color: SIMD3(0.16, 0.30, 0.30), roughness: 0.7), transform: translation(SIMD3(p.x, h * 0.35 + 1.7 * Float(k), p.y))) }
            }
        }
        // What an ending brings: Varrow's lamp far to the south, and the lights out past the mast.
        add("tl_far_varrow", hidden: true) { b in b.sphere(radius: 2.2, segments: 16, surface: glow, transform: translation(LampsLayout.farVarrow + SIMD3(0, 17, 0))); b.cone(radius: 6, height: 15, segments: 10, surface: iron, transform: translation(LampsLayout.farVarrow)) }
        add("tl_far_light", hidden: true) { b in b.sphere(radius: 1.6, segments: 16, surface: glow, transform: translation(LampsLayout.farLight + SIMD3(0, 10, 0))); b.cylinder(radiusTop: 0.3, radiusBottom: 0.5, height: 9, segments: 8, surface: iron, transform: translation(LampsLayout.farLight)) }
        add("tl_far_stand", hidden: true) { b in b.sphere(radius: 1.0, segments: 16, surface: iron, transform: translation(LampsLayout.farStand + SIMD3(0, 9, 0))); b.cylinder(radiusTop: 0.25, radiusBottom: 0.5, height: 8, segments: 8, surface: iron, transform: translation(LampsLayout.farStand)) }

        for (i, sib) in [PageAuthor.ilse, .oren].enumerated() {
            let at = LampsLayout.returnLens(sib)
            LensLook.add(to: scene, device: device, ringName: "tl_return_ring_\(i)", coreName: "tl_return_core_\(i)", model: translation(at), tint: i == 0 ? SIMD3(1.0, 0.72, 0.40) : SIMD3(0.45, 0.80, 1.0))
        }
        show(scene, LampsLook())
        return scene
    }

    private static func slab(_ b: inout MeshBuilder, _ s: LampsLayout.Slab, _ floor: Float, _ m: Surface) {
        b.box(size: SIMD3(s.x1 - s.x0, s.top - floor, s.z1 - s.z0), surface: m, transform: translation(SIMD3((s.x0 + s.x1) / 2, (s.top + floor) / 2, (s.z0 + s.z1) / 2)))
    }
    /// A post with a wheel on it: every "Lower / Lift" control is this shape.
    private static func post(_ add: (String, Bool, (inout MeshBuilder) -> Void) -> Void, _ name: String, _ at: SIMD3<Float>, base: Float) {
        add(name + "_post", false) { b in b.box(size: SIMD3(0.14, at.y - base, 0.14), surface: iron, transform: translation(SIMD3(at.x, (at.y + base) / 2, at.z))) }
        add(name, false) { b in                                                // turns about z at its own origin
            b.torus(major: 0.24, minor: 0.035, segments: 28, sides: 8, surface: brass, transform: rotationX(.pi / 2))
            for k in 0..<2 { b.box(size: SIMD3(0.46, 0.05, 0.05), surface: brass, transform: rotationZ(Float(k) * .pi / 2)) }
        }
    }

    /// Lay page `n` where the route finds it, and say where that is. Page 19 lies on a hump of the hull's salt, clear of the water.
    static func layPage(_ scene: Scene, _ n: Int, side s: PageAuthor) -> SIMD3<Float> {
        let p = LampsLayout.page(n, side: s), y: Float = n == 19 ? 0.16 : (n == 18 ? LampsLayout.upperTop : LampsLayout.lowerTop)
        let at = n == 19 ? LampsLayout.hullPage : p
        scene.update("page_\(n)") { $0.uniforms.model = translation(SIMD3(at.x, y + 0.02, at.y)) * rotationY(0.4 + 0.9 * Float(n)) }
        return SIMD3(at.x, y + 0.1, at.y)
    }

    // MARK: Drawing a state

    static func show(_ scene: Scene, _ l: LampsLook) {
        scene.pans = l.pans
        let beat = 2 * Float.pi * l.time / RippleLaw.beat
        func at(_ n: String, _ m: float4x4) { scene.update(n) { $0.uniforms.model = m } }
        func hide(_ n: String, _ h: Bool) { scene.update(n) { $0.hidden = h } }
        func light(_ n: String, _ c: SIMD3<Float>, _ w: Float) { scene.update(n) { $0.uniforms.emissive = SIMD4(c, w) } }
        let warm = SIMD3<Float>(1.0, 0.72, 0.38), own = l.side == .oren ? 1 : 0

        for k in 0..<2 {
            let p = l.pans[k], a = p.lamp(0), c = p.lamp(1)
            scene.update("tl_pan\(k)") { $0.uniforms.tint = SIMD4(a.x, a.y, c.x, c.y); $0.uniforms.emissive = SIMD4(l.rings[k][0].packed, l.rings[k][1].packed, p.knit, k == 0 ? 4 : 5); $0.uniforms.lod = SIMD4(0, (l.time / RippleLaw.beat).truncatingRemainder(dividingBy: 1), 0, 0) }
            for i in 0..<2 {
                let q = p.lamp(i), fixed = k == 0 && i != own
                let up = l.raised[k][i].x, dip = ride(up, lift: lift, dip: dip, beat: beat)
                at("tl_carriage\(k)_\(i)", translation(SIMD3(q.x, 0, q.y)))
                at("tl_lamp\(k)_\(i)", translation(SIMD3(q.x, dip, q.y))); at("tl_flame\(k)_\(i)", translation(SIMD3(q.x, dip, q.y)))
                light("tl_flame\(k)_\(i)", warm, 2.4 - 2.15 * simd_clamp(up, 0, 1))
                let w = LampsLayout.winch(k, i), s = LampsLayout.slider(k, i)
                at("tl_winch\(k)_\(i)", translation(w) * rotationZ((1 - up) * .pi * 1.25))
                at("tl_knob\(k)_\(i)", translation(s + SIMD3(0, 0, (p.back[i] / LampPan.notchStep - 2) * 0.24)))
                for n in ["tl_rail", "tl_slider", "tl_knob"] { hide("\(n)\(k)_\(i)", fixed) }          // in the first pan the other sibling's lamp has no rail
            }
        }
        // The basin.
        let bb = 2 * Float.pi * l.time / RippleLaw.basinBeat, f = LampsLayout.basinFloats
        for i in 0..<2 { at("tl_basin_float\(i)", translation(SIMD3(f[i].x, LampsLayout.basinWater + 0.02 + ride(i == 0 ? 0 : l.basinRaised.x, lift: basinLift, dip: basinDip, beat: bb), f[i].y))) }
        scene.update("tl_pan_basin") { $0.uniforms.tint = SIMD4(f[0].x, f[0].y, f[1].x, f[1].y); $0.uniforms.emissive = SIMD4(l.basinRings[0].packed, l.basinRings[1].packed, l.basinKnit, 6); $0.uniforms.lod = SIMD4(0, (l.time / RippleLaw.basinBeat).truncatingRemainder(dividingBy: 1), 0, 0) }
        at("tl_basin_winch", translation(LampsLayout.basinWinch) * rotationZ((1 - l.basinRaised.x) * .pi * 1.25))

        // The gate rides on its float: up with every beat as far as the water throws it, and once it has latched, all the way.
        let ride = heave(l, LampsLayout.gateFloat), up = ride + (gateRise - ride) * l.gate * l.gate * l.gate * (10 + l.gate * (6 * l.gate - 15))
        at("tl_gate", translation(SIMD3(0, up, LampsLayout.gateZ)))
        at("tl_gate_float", translation(SIMD3(LampsLayout.gateFloat.x, up - 0.25, LampsLayout.gateFloat.y)))
        for i in scene.colliders.cylinders.indices where scene.colliders.cylinders[i].center.y == LampsLayout.gateZ && abs(scene.colliders.cylinders[i].center.x) < LampsLayout.gateHalf { scene.colliders.cylinders[i].minY = l.gate > 0.8 ? 50 : -1; scene.colliders.cylinders[i].maxY = l.gate > 0.8 ? 51 : 2.6 }

        for (i, p) in LampsLayout.corks.enumerated() { at("tl_cork\(i)", translation(SIMD3(p.x, LampsLayout.pan + heave(l, p), p.y))) }

        // The bell.
        let swing = translation(SIMD3(LampsLayout.bell.x, LampsLayout.bellPivot, LampsLayout.bell.y)) * rotationZ(LampsLayout.bellSwing * l.swing * sin(beat))
        at("tl_bell", swing); at("tl_tail", swing); light("tl_tail", SIMD3(1.0, 0.80, 0.50), 2.6)
        light("tl_marks", SIMD3(1.0, 0.50, 0.12), l.lantern == .cradle ? 2.2 : 0)          // the marks take light when the lantern is set: the world's answer to that click, and what is looked at next (F13.4)

        // The lantern: where it is, and how brightly it burns.
        let place = l.lantern == .cradle ? cradle(own, pan: l.pans[1], raised: l.raised[1][own].x) : LampsLayout.lantern
        for n in ["tl_lantern", "tl_lantern_frame"] { at(n, translation(place)); hide(n, l.lantern == .hand) }
        light("tl_lantern", warm, l.lantern == .cradle ? 1.6 + 1.3 * max(l.hold, l.answer) : 2.0)
        for i in 0..<2 {
            let c = translation(cradle(i, pan: l.pans[1], raised: l.raised[1][i].x)); at("tl_cradle_\(i)", c); at("tl_lid_\(i)", c); hide("tl_lid_\(i)", i == own)
            light("tl_cradle_\(i)", warm, i == own && l.lantern == .hand ? 1.6 : 0)
            let nod = 0.05 + (0.28 * (0.5 - 0.5 * cos(beat)) - 0.05) * (1 - simd_clamp(l.raised[1][1 - i].x, 0, 1))
            at("tl_reed_\(i)", translation(SIMD3(side(i) * 3.6, LampsLayout.upperTop, 14.4)) * rotationX(-nod))
        }

        // The answer to an ending.
        let e = l.answer > 0 ? l.ending : nil
        hide("tl_far_varrow", e == nil || e == .oren); light("tl_far_varrow", SIMD3(1.0, 0.86, 0.62), 2.8 * l.answer)
        hide("tl_far_light", e == nil || e == .ilse); light("tl_far_light", SIMD3(0.75, 0.90, 1.0), 2.8 * l.answer)
        hide("tl_far_stand", e != .ilse)
        for n in 0..<6 { scene.update("tl_tree\(n)") { $0.uniforms.tint = e == .ilse ? SIMD4(SIMD3(repeating: 1 - 0.8 * l.answer), 1) : SIMD4(1, 1, 1, 1) } }
    }

    /// How high the first pan's water stands at `p` now (m over its rest): what `pan_heave` draws, and what rides on it.
    static func heave(_ l: LampsLook, _ p: SIMD2<Float>) -> Float {
        let a = l.pans[0].lamp(0), b = l.pans[0].lamp(1), r = l.rings[0]
        return LampsLayout.leap * LampsLayout.open(p) * RippleLaw.heave(p, a, b, onA: r[0].amount(simd_length(p - a), PanShaders.reach), onB: r[1].amount(simd_length(p - b), PanShaders.reach), phase: l.time / RippleLaw.beat)
    }

    /// The lantern in the player's hand: low and to the right, moving with the view (nil: it is where `show` put it).
    static func carry(_ scene: Scene, _ camera: Camera?) {
        guard let c = camera else { return }
        let r = SIMD3<Float>(cos(c.yaw), 0, sin(c.yaw)), up = simd_cross(r, c.forward), p = c.position + c.forward * 1.15 + r * 0.72 - up * 0.62
        for n in ["tl_lantern", "tl_lantern_frame"] { scene.update(n) { $0.hidden = false; $0.uniforms.model = translation(p) * rotationY(-c.yaw) } }
    }

    /// F14.9: a moment of real play, for frame sequences: `lamps:0U1U:1U2U:o>w0@2>s-1@12` = as `LampsLook.named`, then the first pan's winch i turned (`w`), its near lamp slid a notch (`s+1` south, `s-1` north), the basin's wheel (`b`), the
    /// player put at x, z (`p0,58.6`), a walk north, along a road if one starts here (`a`), or nothing (`n`), each followed by that many seconds of the game itself. What the player could do and was told is written to stderr.
    static func play(_ g: Game, _ s: String) {
        let steps = s.split(separator: ">").map(String.init), look = LampsLook.named(steps[0]), own = look.side == .oren ? 1 : 0
        g.state.set(look.side == .oren ? Game.pathOrenFlag : Game.pathIlseFlag); g.state.set(TwoLampsPuzzle.arrivedFlag); g.state.set(TwoLampsPuzzle.gateFlag, look.gate > 0)
        g.travel(to: .twoLamps); g.player.position = SIMD3(0, LampsLayout.lowerTop, 66)
        g.lamps?.load(look.pans.flatMap { $0.notch + $0.down.map { $0 ? 1 : 0 } } + [look.basinDown ? 1 : 0])
        g.simulate(seconds: 0.1)
        for step in steps.dropFirst() {
            let q = step.split(separator: "@").map(String.init)
            if q[0].hasPrefix("w") { g.activate(TwoLampsPuzzle.winch(0, Int(q[0].dropFirst()) ?? 0)) }
            if q[0].hasPrefix("s") { g.lamps?.slide(TwoLampsPuzzle.slider(0, own), by: Int(q[0].dropFirst()) ?? 0, click: false) }
            if q[0] == "b" { g.activate(TwoLampsPuzzle.basinWinch) }
            if q[0].hasPrefix("p") { let v = q[0].dropFirst().split(separator: ",").compactMap { Float($0) }; if v.count == 2 { g.player.position = SIMD3(v[0], g.scene.groundHeight(x: v[0], z: v[1]), v[1]) } }
            if q[0] == "a" {
                var input = InputState(); input.move = SIMD2(0, 1)
                var stood = 0
                for _ in 0..<1500 where g.player.position.z > 22 && stood < 60 {
                    let p = g.player.position, z = p.z - 1, pan = g.lamps!.look.pans[0]
                    let x = pan.hasRoads && z < 57.5 && z > 36 ? pan.crossings(z: z).min { abs($0 - p.x) < abs($1 - p.x) }.flatMap { abs($0 - p.x) < 1.6 ? $0 : nil } ?? p.x : p.x
                    g.player.yaw = atan2((z < 36 ? 0 : x) - p.x, p.z - z); g.simulate(seconds: 1 / 60, input: input)
                    stood = simd_length(g.player.position - p) < 0.005 ? stood + 1 : 0
                }
            }
            g.simulate(seconds: q.count > 1 ? Float(q[1]) ?? 0 : 0)
        }
        let eye = g.player.position + SIMD3(0, Player.eyeHeight, 0)
        var said = "at \(eye.x),\(eye.y),\(eye.z)\n" + (g.banner.map { "said: \($0)\n" } ?? "")
        for it in g.interactables where it.enabled && g.offers(it.id) && simd_length(eye - simd_clamp(eye, it.min, it.max)) <= it.reach { said += "prompt \(it.id): \(g.lamps?.prompt(it.id, right: 1) ?? it.prompt)\n" }
        FileHandle.standardError.write(Data(said.utf8))
    }

    // MARK: Views (`--view tl-...`)

    static func view(_ name: String) -> Camera? {
        func eye(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, y + Player.eyeHeight, z) }
        let s: Float = name.hasSuffix("-oren") ? 1 : -1, base = name.replacingOccurrences(of: "-oren", with: "")
        let lo = LampsLayout.lowerTop, hi = LampsLayout.upperTop, bellAt = SIMD3(LampsLayout.bell.x, 6.5, LampsLayout.bell.y)
        switch base {
        case "tl-landing":  return Viewpoints.lookFrom(eye(s * 14, lo, 92), at: SIMD3(0, 2.2, 78))
        case "tl-basin":    return Viewpoints.lookFrom(eye(0.2, lo, 82.6), at: SIMD3(0, 1.6, 77.5))
        case "tl-lower":    return Viewpoints.lookFrom(eye(s * 1.9, lo, 62), at: SIMD3(0, 0.4, 40))
        case "tl-lower-back": return Viewpoints.lookFrom(eye(0, lo, 68.5), at: SIMD3(0, 1.4, 50))
        case "tl-winch":    return Viewpoints.lookFrom(eye(s * 0.6, lo, 65), at: SIMD3(s * 4, 2.2, 61.5))
        case "tl-gate":     return Viewpoints.lookFrom(eye(0.2, LampsLayout.road, 41), at: SIMD3(0, 2.0, 34))
        case "tl-top":      return Viewpoints.lookFrom(eye(0, hi, 24.6), at: SIMD3(0, 1.0, -10))
        case "tl-upper":    return Viewpoints.lookFrom(eye(s * 6, hi, 14.6), at: SIMD3(0, 1.5, -14))
        case "tl-stand":    return Viewpoints.lookFrom(eye(s * 8, hi, 16.0), at: bellAt)
        case "tl-stand-zoom": var c = Viewpoints.lookFrom(eye(s * 8, hi, 16.0), at: bellAt); c.fovY = LookCloser.fov(zoom: 1); return c
        case "tl-cradle":   return Viewpoints.lookFrom(eye(s * 6.8, hi, 19.5), at: SIMD3(s * 10, 5.2, 17))
        case "tl-hull":     return Viewpoints.lookFrom(eye(1.0, LampsLayout.road, -3.5), at: SIMD3(0, 0.3, -8.5))
        case "tl-south":    return Viewpoints.lookFrom(eye(0, hi, 22), at: SIMD3(-12, 6, 200))
        case "tl-north":    return Viewpoints.lookFrom(eye(0, hi, 21), at: SIMD3(6, 6, -200))
        case "tl-overview": return Viewpoints.lookFrom(SIMD3(34, 34, 100), at: SIMD3(0, 0, 24))
        case "tl-overview-fog": return Viewpoints.lookFrom(SIMD3(24, 34, 44), at: SIMD3(0, 0, -8))
        default: return nil
        }
    }
}

extension TerrainSpec {
    /// A level salt floor: the stone is all slabs, so what can be stood on is `LampsLayout`'s list.
    static let twoLamps = TerrainSpec(pads: [], path: [], seaFloor: LampsLayout.floor, baseHeight: { _, _, _ in LampsLayout.floor }, rollingAmplitude: 0, cragAmplitude: 0)
}
