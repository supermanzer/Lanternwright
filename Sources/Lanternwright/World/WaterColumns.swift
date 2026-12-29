import Metal
import simd

/// P03 (A1, builder A): the WATER COLUMNS, the Tide Archive's one law ("still water keeps its level; joined water shares it"). Column 0 teaches on the landing; columns 1 (tide), 2 (wind) and 3 (stone) stand on the dry
/// rims above their sluice gates. Builder B owns the rules (`Game/ColumnPuzzle.swift`); this file is geometry, poses and readouts only, driven by `set` and `setLink`.
///  - a column: a stone plinth, a glass tube with the water inside it (its height is `level`), a brass scale of tenths, a float with a mirror on the water;
///  - a sea valve (columns 0...2): a lever on a standpipe, ALONG its pipe = open, ACROSS = shut; column 3 has no sea pipe at all;
///  - two link valves beside column 3, on the brass pipes that run visibly to columns 1 and 2;
///  - on each gate's lintel, the column's own scale with the target as a brass notch on it (F11 C1), green while the float's light is in it (C2)
/// Positions are `ArchiveLayout.column`; interaction points are base-ground heights (`TideSpots` lifts boxes to the built terrain).
enum WaterColumns {
    static let count = 4
    /// The level (0 low water ... 1 high) each column's gate asks for; index 0 (teaching) has none.
    static let targets: [Float] = [0, 0.90, 0.20, 0.45]
    static let tolerance: Float = 0.06
    static func columnName(_ i: Int) -> String { "ta_column_\(i)" }
    static func glassName(_ i: Int) -> String { "ta_column_glass_\(i)" }
    static func waterName(_ i: Int) -> String { "ta_column_water_\(i)" }
    static func floatName(_ i: Int) -> String { "ta_column_float_\(i)" }
    static func leverName(_ i: Int) -> String { "ta_column_valve_\(i)" }
    static func linkName(_ k: Int) -> String { "ta_column_link_\(k)" }
    static func pipeName(_ k: Int) -> String { "ta_column_pipe_\(k)" }
    static func plaqueName(_ i: Int) -> String { "ta_column_plaque_\(i)" }
    static func flowName(_ i: Int, _ k: Int) -> String { "ta_column_flow_\(i)_\(k)" }
    static let flowRings = 8, flowSpacing: Float = 0.29
    static func spotName(_ i: Int) -> String { "ta_column_spot_\(i)" }
    static func notchName(_ i: Int) -> String { "ta_column_notch_\(i)" }
    static func columnNotchName(_ i: Int) -> String { "ta_column_notch_col_\(i)" }
    static func beamOutName(_ i: Int) -> String { "ta_column_beam_out_\(i)" }

    /// The sea valve of column i (0...2; column 3 has no sea valve).
    static func seaValvePoint(_ i: Int) -> SIMD3<Float> { ArchiveLayout.column(i) + SIMD3(0.95, 1.0, -0.2) }
    /// Link valve k (0 joins columns 1 and 3, k 1 joins 2 and 3): both stand beside column 3, on the side their pipe leaves.
    static func linkValvePoint(_ k: Int) -> SIMD3<Float> { ArchiveLayout.column(3) + SIMD3(k == 0 ? -1.6 : 1.6, 1.0, -0.2) }

    // The column's own frame (y from its footing): the plinth's top, the water's floor and its full height, the cap.
    static let plinthTop: Float = 0.45, waterFloor: Float = 0.55, waterHeight: Float = 2.3
    static let glassRadius: Float = 0.36, waterRadius: Float = 0.30, capY: Float = 3.5          // the cap stands clear of the float at full tide, with room for the light (F11 A6)
    static func waterTop(level: Float) -> Float { waterFloor + 0.05 + waterHeight * min(max(level, 0), 1) }

    // The gate's carving, in the sluice room's frame (origin at the gate's foot): the carved column's foot and height, and how far north (-Z, towards the player at the column) it stands off the lintel.
    static let carveFoot: Float = 0.7, carveHeight: Float = waterHeight, carveWidth: Float = 1.6, carveZ: Float = 0, boardHalf: Float = 0.14          // one scale: a tenth is as tall here as on the column
    /// Where the light lands for `level` on gate i's (1...3) carving, in the world.
    static func spotPoint(_ i: Int, level: Float) -> SIMD3<Float> {
        ArchiveLayout.sluices[i - 1] + SIMD3(0, carveFoot + carveHeight * min(max(level, 0), 1), carveZ - boardHalf - 0.05)
    }

    static let water = SIMD3<Float>(0.10, 0.36, 0.85), waterTint = SIMD4<Float>(0.12, 0.30, 0.62, 1)
    static let light = SIMD3<Float>(1.0, 0.82, 0.48)
    static let grip = Surface(color: SIMD3(0.55, 0.09, 0.05), roughness: 0.5, material: .paint)

    private static func ground(_ scene: Scene, _ x: Float, _ z: Float) -> Float { scene.terrain.sampleHeight(x: x, z: z) }
    /// The world height of a base-ground interaction point (the same lift `TideSpots` applies to B's boxes).
    static func lifted(_ scene: Scene, _ p: SIMD3<Float>) -> SIMD3<Float> { SIMD3(p.x, p.y - ArchiveLayout.groundY(p.x, p.z) + ground(scene, p.x, p.z), p.z) }
    /// Column i's foot: the highest ground under its plinth (`Placement.upright`), and how deep its footing goes.
    static func foot(_ scene: Scene, _ i: Int) -> (at: SIMD3<Float>, depth: Float) {
        let c = ArchiveLayout.column(i), up = Placement.upright(terrain: scene.terrain, x: c.x, z: c.z, radius: 0.75, yaw: 0)
        return (SIMD3(c.x, up.transform.columns.3.y, c.z), up.depth)
    }

    static func build(into scene: Scene, device: MTLDevice) {
        let brass = ArchiveProps.brass, stone = ArchiveProps.slateLight
        var waterMesh = MeshBuilder()
        waterMesh.cylinder(radiusTop: waterRadius, radiusBottom: waterRadius, height: 1, segments: 20, smooth: true, surface: Surface(color: SIMD3(1, 1, 1), roughness: 0.1, material: .emissiveGlass))
        let waterBuilt = waterMesh.build(device: device, label: "column water")
        var glass = MeshBuilder()
        glass.cylinder(radiusTop: glassRadius, radiusBottom: glassRadius, height: capY - plinthTop, segments: 24, smooth: true, caps: false, surface: Surface(color: SIMD3(0.86, 0.95, 0.98), roughness: 0.04, material: .emissiveGlass), transform: translation(SIMD3(0, plinthTop, 0)))
        let glassBuilt = glass.build(device: device, label: "column glass")
        var float = MeshBuilder()
        float.cylinder(radiusTop: 0.27, radiusBottom: 0.27, height: 0.07, segments: 20, smooth: true, surface: brass, transform: translation(SIMD3(0, -0.02, 0)))
        float.cylinder(radiusTop: 0.13, radiusBottom: 0.13, height: 0.03, segments: 20, smooth: true, surface: Surface(color: SIMD3(0.92, 0.94, 0.95), roughness: 0.04, material: .paleMetal), transform: translation(SIMD3(0, 0.1, 0)) * rotationX(0.6))
        let floatBuilt = float.build(device: device, label: "column float")

        for i in 0..<count {
            let f = foot(scene, i)
            var b = MeshBuilder()
            let drop = f.depth + 0.3
            b.chamferBox(size: SIMD3(1.1, drop + plinthTop - 0.06, 1.1), chamfer: 0.04, surface: stone, transform: translation(SIMD3(0, (plinthTop - 0.06 - drop) / 2, 0)))
            scene.placed.append(Placement.record(kind: "ta_column", mesh: b, transform: translation(f.at)))
            addBody(&b)
            scene.add(columnName(i), mesh: b.build(device: device, label: "water column \(i)"), uniforms: ObjectUniforms(model: translation(f.at)))
            // F11 C5: the gate's notch again on the column's own scale (not the teaching column, which has no gate): the rooms flood their gates at high tide, the columns stand dry, and here target
            // and level are side by side where the valves are turned.
            if i > 0 {
                var n = MeshBuilder()
                addNotch(&n, rod: scaleX, y: waterTop(level: targets[i]), z: 0, outward: -1, face: -1)
                addNotch(&n, rod: scaleX, y: waterTop(level: targets[i]), z: 0, outward: -1, face: 1)
                scene.add(columnNotchName(i), mesh: n.build(device: device, label: "column notch \(i)"), uniforms: ObjectUniforms(model: translation(f.at), tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(notchIdle, notchIdleGlow)))
            }
            scene.add(waterName(i), mesh: waterBuilt, uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: waterTint, emissive: SIMD4(water, 0.7)))
            scene.add(floatName(i), mesh: floatBuilt)
            var ring = MeshBuilder()
            ring.torus(major: waterRadius + 0.02, minor: 0.012, segments: 24, sides: 5, surface: Surface(color: SIMD3(0.85, 0.95, 1.0), roughness: 0.2, material: .emissiveGlass))
            let ringBuilt = ring.build(device: device, label: "water moving \(i)")
            for k in 0..<flowRings { scene.add(flowName(i, k), mesh: ringBuilt, uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(0.6, 0.85, 1.0, 1.8)), hidden: true) }
            scene.add(glassName(i), mesh: glassBuilt, uniforms: ObjectUniforms(model: translation(f.at), tint: SIMD4(0.92, 0.98, 1, 1), emissive: SIMD4(0, 0, 0, 0)), refractive: true)
            scene.colliders.addCylinder(center: SIMD2(f.at.x, f.at.z), radius: 0.6, minY: f.at.y - 2, maxY: f.at.y + capY)
        }
        for i in 0..<3 { addSeaValve(scene, device: device, i) }
        addForkPost(scene, device: device)
        for k in 0..<2 { addLink(scene, device: device, k) }
        for i in 1..<count { addGateReadout(scene, device: device, i) }
        for i in 0..<count { set(scene, i, level: 0.5, shut: false, agree: 0) }
        for k in 0..<2 { setLink(scene, k, open: false) }
    }

    /// Everything of a column above its plinth: base ring, rods, hoops, cap, organ pipe and the ten-tick scale (the lift's and the well's columns are the same column: `Vessels`).
    static func addBody(_ b: inout MeshBuilder) {
        let brass = ArchiveProps.brass
        b.cylinder(radiusTop: 0.44, radiusBottom: 0.50, height: 0.16, segments: 24, smooth: true, surface: brass, transform: translation(SIMD3(0, plinthTop - 0.06, 0)))
        // Four brass rods, two hoops (a middle one stood in the light's way), the cap, and on the cap the short organ pipe it sings from.
        for a in 0..<4 {
            let ang = Float(a) / 4 * 2 * .pi + .pi / 4
            b.cylinder(radiusTop: 0.022, radiusBottom: 0.022, height: capY - plinthTop, segments: 6, smooth: true, surface: brass, transform: translation(SIMD3(cos(ang) * 0.39, plinthTop, sin(ang) * 0.39)))
        }
        for y in [waterFloor, capY] { b.torus(major: 0.39, minor: 0.028, segments: 28, sides: 6, surface: brass, transform: translation(SIMD3(0, y, 0))) }
        b.cylinder(radiusTop: 0.30, radiusBottom: 0.42, height: 0.16, segments: 24, smooth: true, surface: brass, transform: translation(SIMD3(0, capY, 0)))
        b.cylinder(radiusTop: 0.09, radiusBottom: 0.09, height: 0.5, segments: 12, smooth: true, surface: brass, transform: translation(SIMD3(0, capY + 0.14, 0)))
        b.torus(major: 0.11, minor: 0.025, segments: 16, sides: 6, surface: brass, transform: translation(SIMD3(0, capY + 0.64, 0)))
        // The scale (F11 C1): THE SAME ten ticks the gate carries (`addScale`), on a dark strip so they read against the sky; level 0 at the water's floor.
        addScale(&b, x: scaleX, foot: waterTop(level: 0), z: 0)
        for y in [plinthTop + 0.05, waterTop(level: 1) - 0.02] { b.box(size: SIMD3(0.24, 0.04, 0.04), surface: brass, transform: translation(SIMD3(-0.46, y, 0))) }          // the brackets that hold it
    }

    /// F11 C1: ONE scale for the columns and the gates: a dark strip, a brass rod on its inner edge and a brass tick at every tenth of the tide, longer at both ends and the half,
    /// running outward (-X) from the rod. `x` is the rod, `foot` level 0's height; the ticks stand proud of both faces.
    static let scaleX: Float = -0.55
    static let tickLong: Float = 0.34, tickShort: Float = 0.20
    private static let tickSurface = Surface(color: SIMD3(0.98, 0.90, 0.66), roughness: 0.6, material: .paint)          // pale enough to read on a face in shade
    static func addScale(_ b: inout MeshBuilder, x: Float, foot: Float, z: Float, outward: Float = -1) {
        b.box(size: SIMD3(tickLong + 0.1, waterHeight + 0.2, 0.02), surface: Surface(color: SIMD3(0.06, 0.07, 0.08), roughness: 0.8, material: .standard), transform: translation(SIMD3(x + outward * (tickLong / 2 + 0.02), foot + waterHeight / 2, z)))
        b.box(size: SIMD3(0.05, waterHeight + 0.14, 0.07), surface: tickSurface, transform: translation(SIMD3(x, foot + waterHeight / 2, z)))
        for t in 0...10 {
            let long = t % 5 == 0, len = long ? tickLong : tickShort
            b.box(size: SIMD3(len, long ? 0.05 : 0.032, 0.06), surface: tickSurface, transform: translation(SIMD3(x + outward * len / 2, foot + waterHeight * Float(t) / 10, z)))
        }
    }

    /// The target's notch on a scale whose rod is at `rod`: two jaws a tolerance apart (inside), joined at the back, open toward the ticks, proud of the face `face` (+1 or -1 along z).
    static func addNotch(_ b: inout MeshBuilder, rod: Float, y: Float, z: Float, outward o: Float, face: Float, tolerance t: Float = tolerance) {
        let half = t * carveHeight
        for s: Float in [-1, 1] { b.box(size: SIMD3(0.50, 0.07, 0.07), surface: notchSurface, transform: translation(SIMD3(rod + o * 0.21, y + s * (half + 0.035), z + face * 0.045))) }
        b.box(size: SIMD3(0.10, 2 * half + 0.14, 0.07), surface: notchSurface, transform: translation(SIMD3(rod + o * 0.46, y, z + face * 0.045)))
    }

    /// The valve's handle (F11 C3): a long bar with a red grip at EACH end over a brass boss, built along +X, the way the pipe under it runs: along the pipe = open, across = shut.
    static func leverMesh(device: MTLDevice, _ label: String) -> Mesh {
        var m = MeshBuilder()
        m.box(size: SIMD3(0.90, 0.07, 0.09), surface: ArchiveProps.brass, transform: translation(SIMD3(0, 0.08, 0)))
        for sx: Float in [-1, 1] { m.box(size: SIMD3(0.24, 0.12, 0.14), surface: grip, transform: translation(SIMD3(sx * 0.52, 0.08, 0))) }
        m.cylinder(radiusTop: 0.08, radiusBottom: 0.08, height: 0.16, segments: 14, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(0, -0.06, 0)))
        return m.build(device: device, label: label)
    }
    /// A standpipe from the ground up to a valve body just under the interaction point `p` (world).
    static func standpipe(_ b: inout MeshBuilder, scene: Scene, at p: SIMD3<Float>) {
        let low = ground(scene, p.x, p.z) - 0.4
        b.cylinder(radiusTop: 0.075, radiusBottom: 0.075, height: p.y - 0.1 - low, segments: 12, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(p.x, low, p.z)))
        b.sphere(radius: 0.13, segments: 14, surface: ArchiveProps.brass, transform: translation(SIMD3(p.x, p.y - 0.1, p.z)))
        b.torus(major: 0.13, minor: 0.035, segments: 16, sides: 6, surface: ArchiveProps.brass, transform: translation(SIMD3(p.x, p.y - 0.22, p.z)))
        scene.colliders.addCylinder(center: SIMD2(p.x, p.z), radius: 0.18, minY: low, maxY: p.y)
    }

    static let notchSurface = Surface(color: SIMD3(0.95, 0.72, 0.28), roughness: 0.35, material: .emissiveGlass)
    static let notchIdle = SIMD3<Float>(1.0, 0.70, 0.22), notchIdleGlow: Float = 0.25
    /// F11 C2: the notch with the light in it (and for good once its gate has opened): a cold green no other light here has, and far brighter.
    static let notchMatchedTint = SIMD4<Float>(0.08, 0.85, 0.25, 1)
    static let notchMatched = SIMD3<Float>(0.02, 1.0, 0.22), notchMatchedGlow: Float = 0.8

    static let forkPostName = "ta_fork_post", forkMarkName = "ta_fork_mark"
    /// The mark's height, tip of the tines to end of the stem (m), and its middle above the ground.
    static let forkTall: Float = 1.45, forkMid: Float = 1.32
    /// Which way its face looks: at the spot where the two quays' paths come together.
    static var forkYaw: Float { let d = ArchiveLayout.landing + SIMD3(2, 0, 10) - ArchiveLayout.forkPost; return atan2(d.x, d.z) }
    /// F14.7 (#169): the tuning fork page 13 speaks of ("Scratched beside a valve"), large and pale on a dark slate post, seen by everybody long before the page is read. Scratched by hand: every line is gone over twice, not quite in
    /// the same place.
    private static func addForkPost(_ scene: Scene, device: MTLDevice) {
        let at = ArchiveLayout.forkPost, place = translation(SIMD3(at.x, ground(scene, at.x, at.z), at.z)) * rotationY(forkYaw)
        var post = MeshBuilder()
        post.chamferBox(size: SIMD3(1.15, 3.1, 0.42), chamfer: 0.06, surface: Surface(color: SIMD3(0.045, 0.05, 0.06), roughness: 0.95, material: .standard), transform: translation(SIMD3(0, 0.95, 0)))
        post.chamferBox(size: SIMD3(1.35, 0.16, 0.6), chamfer: 0.04, surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, 2.54, 0)))
        scene.placed.append(Placement.record(kind: "ta_fork_post", mesh: post, transform: place))
        scene.add(forkPostName, mesh: post.build(device: device, label: "fork post"), uniforms: ObjectUniforms(model: place))
        scene.colliders.addCylinder(center: SIMD2(at.x, at.z), radius: 0.55, minY: at.y - 2, maxY: at.y + 3)
        var mark = MeshBuilder()
        let pale = Surface(color: SIMD3(0.98, 0.98, 0.94), roughness: 0.95, material: .paint), h = forkTall, w: Float = 0.22, z: Float = 0.212
        let bend = (0...8).map { j -> SIMD2<Float> in let a = Float.pi * (1 + Float(j) / 8); return SIMD2(cos(a) * w, sin(a) * w) }          // the U that joins the tines
        let strokes: [[SIMD2<Float>]] = [[SIMD2(-w, h * 0.55)] + bend + [SIMD2(w, h * 0.55)], [SIMD2(0, -w), SIMD2(0, h * 0.55 - h)]]
        for (s, line) in strokes.enumerated() { for pass in 0..<2 {
            let pts = line.enumerated().map { j, p -> SIMD3<Float> in
                func off(_ salt: Int32) -> Float { (ArchiveLayout.noise.unit(Int32(j * 7 + pass * 31 + s * 101), salt) - 0.5) * 0.035 }
                return SIMD3(p.x + off(971) + Float(pass) * 0.022, forkMid + p.y + off(972), z)
            }
            mark.tube(points: pts, radii: pts.indices.map { $0 == 0 || $0 == pts.count - 1 ? 0.012 : 0.028 }, sides: 6, caps: true, surface: pale)
        } }
        scene.add(forkMarkName, mesh: mark.build(device: device, label: "scratched fork"), uniforms: ObjectUniforms(model: place))
    }
    private static func addSeaValve(_ scene: Scene, device: MTLDevice, _ i: Int) {
        let p = lifted(scene, seaValvePoint(i)), f = foot(scene, i).at
        var b = MeshBuilder()
        standpipe(&b, scene: scene, at: p)
        // One straight run through the valve (F11 C3, so that "along the pipe" means something): from the column, under the handle, on for a metre and down into the sea's drain.
        let y = p.y - 0.1, end = p.x + 1.25
        b.tube(points: [SIMD3(f.x + 0.2, y, p.z), SIMD3(p.x, y, p.z), SIMD3(p.x + 0.95, y, p.z), SIMD3(end, y - 0.22, p.z), SIMD3(end, ground(scene, end, p.z) - 0.3, p.z)], radii: [Float](repeating: 0.08, count: 5), sides: 10, caps: false, surface: ArchiveProps.brass)          // one call, so the elbow is mitred
        // F11 C4: the pipe ends in a small stone well with water in it (the sea's), not a bare white ring.
        let gy = ground(scene, end, p.z)
        for s: Float in [-1, 1] {
            b.chamferBox(size: SIMD3(0.78, 0.34, 0.14), chamfer: 0.03, surface: ArchiveProps.slate, transform: translation(SIMD3(end, gy + 0.02, p.z + s * 0.32)))
            b.chamferBox(size: SIMD3(0.14, 0.34, 0.50), chamfer: 0.03, surface: ArchiveProps.slate, transform: translation(SIMD3(end + s * 0.32, gy + 0.02, p.z)))
        }
        b.box(size: SIMD3(0.50, 0.02, 0.50), surface: Surface(color: SIMD3(0.10, 0.30, 0.55), roughness: 0.08, material: .paint), transform: translation(SIMD3(end, gy + 0.12, p.z)))
        scene.add("ta_column_seapipe_\(i)", mesh: b.build(device: device, label: "sea pipe \(i)"))
        scene.add(leverName(i), mesh: leverMesh(device: device, leverName(i)))
    }

    /// The pipe's course from link valve k to its column: points every metre, the brass bedded flush in a stone gutter (it crosses the quays' paths, so nothing of it stands higher than a boot steps over).
    static func pipeCourse(_ scene: Scene, _ k: Int) -> [SIMD3<Float>] {
        let a = linkValvePoint(k), end = foot(scene, k + 1).at
        let from = SIMD2(a.x, a.z), to = SIMD2(end.x + (k == 0 ? 0.3 : -0.3), end.z + 0.2)
        let n = max(Int(simd_length(to - from)), 2)
        return (0...n).map { j in let q = from + (to - from) * (Float(j) / Float(n)); return SIMD3(q.x, ground(scene, q.x, q.y) + pipeLift, q.y) }
    }
    /// Ground distance (m) from (x, z) to pipe k's run (the straight line its course follows): the grass is kept off it.
    static func pipeDistance(_ k: Int, x: Float, z: Float) -> Float {
        let a = linkValvePoint(k), end = ArchiveLayout.column(k + 1)
        let from = SIMD2(a.x, a.z), ab = SIMD2(end.x, end.z) - from, p = SIMD2(x, z)
        let t = min(max(simd_dot(p - from, ab) / simd_dot(ab, ab), 0), 1)
        return simd_length(p - (from + ab * t))
    }
    static let pipeLift: Float = 0.05, pipeRadius: Float = 0.11

    private static func addLink(_ scene: Scene, device: MTLDevice, _ k: Int) {
        let p = lifted(scene, linkValvePoint(k)), f = foot(scene, 3).at
        var b = MeshBuilder()
        standpipe(&b, scene: scene, at: p)
        b.tube(points: [SIMD3(f.x + (k == 0 ? -0.3 : 0.3), f.y + 0.7, f.z), SIMD3(p.x, p.y - 0.1, p.z)], radii: [pipeRadius, pipeRadius], sides: 10, caps: false, surface: ArchiveProps.brass)
        var course = pipeCourse(scene, k)
        let end = foot(scene, k + 1).at
        course[0] = SIMD3(p.x, p.y - 0.1, p.z)
        course.append(SIMD3(end.x, end.y + 0.55, end.z))
        b.tube(points: course, radii: [Float](repeating: pipeRadius, count: course.count), sides: 10, caps: false, surface: ArchiveProps.brass)
        // The gutter: a stone bed under every metre of the run, and a brass collar every fourth joint.
        for j in 1..<(course.count - 2) {
            let a = course[j], c = course[j + 1], d = c - a, len = simd_length(d)
            let dir = d / len, side = simd_normalize(simd_cross(SIMD3(0, 1, 0), dir)), up = simd_cross(dir, side)
            let mid = (a + c) / 2 - SIMD3(0, pipeLift + 0.09, 0)
            let m = float4x4(columns: (SIMD4(side, 0), SIMD4(up, 0), SIMD4(dir, 0), SIMD4(mid, 1)))
            b.box(size: SIMD3(0.56, 0.2, len + 0.04), surface: ArchiveProps.slateLight, transform: m)
            if j % 4 == 0 { b.sphere(radius: pipeRadius * 1.25, segments: 10, surface: ArchiveProps.brass, transform: translation(a)) }
        }
        scene.add(pipeName(k), mesh: b.build(device: device, label: "column pipe \(k)"))
        scene.add(linkName(k), mesh: leverMesh(device: device, linkName(k)))
    }

    /// Gate i's board (F11 C1, C5): ON the gate's door, at eye height, under the lintel and between the piers: the column's own scale, and the TARGET as a brass notch exactly as tall as the gate's
    /// tolerance. Both faces carry it (the gate is met from the sea side too), and the float's light shows on both. It lifts with the door (`ArchiveProps.update`).
    private static func addGateReadout(_ scene: Scene, device: MTLDevice, _ i: Int) {
        let c = ArchiveLayout.sluices[i - 1], target = targets[i]
        var b = MeshBuilder(), notch = MeshBuilder()
        let mid = carveFoot + carveHeight / 2
        b.chamferBox(size: SIMD3(carveWidth, carveHeight + 0.4, 2 * boardHalf), chamfer: 0.03, surface: Surface(color: SIMD3(0.10, 0.11, 0.13), roughness: 0.85, material: .standard), transform: translation(SIMD3(0, mid, carveZ)))
        for sx: Float in [-1, 1] { b.chamferBox(size: SIMD3(0.14, carveHeight + 0.6, 2 * boardHalf + 0.08), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(sx * (carveWidth / 2 + 0.07), mid, carveZ))) }
        b.chamferBox(size: SIMD3(carveWidth + 0.44, 0.14, 2 * boardHalf + 0.12), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, carveFoot + carveHeight + 0.27, carveZ)))
        let half = tolerance * carveHeight, y = carveFoot + carveHeight * target
        for face: Float in [-1, 1] {          // -1 the column's side, +1 the sea's: mirrored, so the rod is on the reader's right from either
            let z = carveZ + face * (boardHalf + 0.015), o = face
            addScale(&b, x: o * 0.24, foot: carveFoot, z: z, outward: o)
            // The notch: two jaws a tolerance apart, joined at the back, open toward the scale.
            for s: Float in [-1, 1] { notch.box(size: SIMD3(0.82, 0.07, 0.07), surface: notchSurface, transform: translation(SIMD3(-o * 0.19, y + s * (half + 0.035), z + face * 0.03))) }
            notch.box(size: SIMD3(0.12, 2 * half + 0.14, 0.07), surface: notchSurface, transform: translation(SIMD3(-o * 0.54, y, z + face * 0.03)))
        }
        scene.add(plaqueName(i), mesh: b.build(device: device, label: "gate board \(i)"), uniforms: ObjectUniforms(model: translation(c)))
        scene.add(notchName(i), mesh: notch.build(device: device, label: "gate notch \(i)"), uniforms: ObjectUniforms(model: translation(c), tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(notchIdle, notchIdleGlow)))
        var ring = MeshBuilder()
        for dz: Float in [0, 2 * boardHalf + 0.1] { ring.torus(major: 0.06, minor: 0.028, segments: 24, sides: 8, surface: Surface(color: light, roughness: 0.3, material: .emissiveGlass), transform: translation(SIMD3(0, 0, dz)) * rotationX(.pi / 2)) }
        scene.add(spotName(i), mesh: ring.build(device: device, label: "gate light \(i)"), uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(light, 3)))
        // The shafts: unit bars along +Y, stretched between their ends by `set`.
        var bar = MeshBuilder()
        bar.box(size: SIMD3(0.022, 1, 0.022), surface: Surface(color: light, roughness: 0.3, material: .emissiveGlass), transform: translation(SIMD3(0, 0.5, 0)))
        let barMesh = bar.build(device: device, label: "column shaft \(i)")
        for name in [beamOutName(i)] { scene.add(name, mesh: barMesh, uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(light, 1.6))) }
    }

    static func span(_ scene: Scene, _ name: String, _ from: SIMD3<Float>, _ to: SIMD3<Float>) {
        let d = to - from, len = simd_length(d)
        guard len > 1e-3 else { return }
        scene.update(name) { $0.uniforms.model = translation(from) * rotation(aligningYTo: d / len) * float4x4(diagonal: SIMD4(1, len, 1, 1)) }
    }
    private static func lever(_ scene: Scene, _ name: String, at p: SIMD3<Float>, open: Bool) {
        let q = lifted(scene, p)
        scene.update(name) { $0.uniforms.model = translation(q) * rotationY(open ? 0 : .pi / 2) }
    }

    /// Column i's water height (`level` 0...1), its sea valve's pose (`shut`; ignored for column 3) and the readout (`agree` 0...1: how near the gate's line; it brightens the water and the light).
    static func set(_ scene: Scene, _ i: Int, level: Float, shut: Bool, agree: Float, holds: Bool = false) {
        guard (0..<count).contains(i) else { return }
        let l = min(max(level, 0), 1), a = min(max(agree, 0), 1)
        let f = foot(scene, i).at
        // F11 C3: while the water moves, bright rings travel with it (up filling, down draining).
        let delta = l - scene.archive.columnLevel[i], moving = abs(delta) > 1e-5 && abs(delta) < 0.05          // per 1/120 s tick: the tide near its turn moves this little and is still seen to; a bigger step is a load or a test pose
        if moving { scene.archive.columnFlow[i] += (delta < 0 ? -1 : 1) * max(abs(delta) * 6, 0.002) }          // never slower than a visible crawl
        let cycle = Float(flowRings) * flowSpacing
        for k in 0..<flowRings {
            let h = (Float(k) * flowSpacing + scene.archive.columnFlow[i]).truncatingRemainder(dividingBy: cycle), y = (h < 0 ? h + cycle : h)
            scene.update(flowName(i, k)) { $0.hidden = !moving || waterFloor + y > waterTop(level: l) - 0.03; $0.uniforms.model = translation(f + SIMD3(0, waterFloor + y, 0)) }
        }
        scene.archive.columnLevel[i] = l; scene.archive.columnShut[i] = shut && i < 3
        scene.update(waterName(i)) {
            $0.uniforms.model = translation(f + SIMD3(0, waterFloor, 0)) * float4x4(diagonal: SIMD4(1, waterTop(level: l) - waterFloor, 1, 1))
            $0.uniforms.emissive = SIMD4(water, 0.7 + 0.9 * a)
        }
        let floatAt = f + SIMD3(0, waterTop(level: l) + 0.02, 0)
        scene.update(floatName(i)) { $0.uniforms.model = translation(floatAt) }
        if i < 3 { lever(scene, leverName(i), at: seaValvePoint(i), open: !shut) }
        if i > 0 {
            // The light stays on the board as the door lifts.
            let door = scene.items.first { $0.name == ArchiveProps.gateName(i - 1) }.map { $0.uniforms.model.columns.3.y - ArchiveLayout.sluices[i - 1].y } ?? 0
            let spot = spotPoint(i, level: l) + SIMD3(0, door, 0), mirror = floatAt + SIMD3(0, 0.1, 0)
            scene.update(spotName(i)) { $0.uniforms.model = translation(spot); $0.uniforms.emissive = SIMD4(light, 2.5 + 3.5 * a) }
            span(scene, beamOutName(i), mirror, spot)
            let gateOpen = scene.items.first { $0.name == ArchiveProps.gateName(i - 1) }.map { $0.uniforms.emissive.w > 0.5 } ?? false
            let matched = gateOpen || (holds && abs(l - targets[i]) <= tolerance)          // never green on a gate that cannot open (water still following the sea)
            for n in [notchName(i), columnNotchName(i)] {
                scene.update(n) { $0.uniforms.emissive = matched ? SIMD4(notchMatched, notchMatchedGlow) : SIMD4(notchIdle, notchIdleGlow); $0.uniforms.tint = matched ? notchMatchedTint : SIMD4(1, 1, 1, 1) }          // (the tint takes the brass out from under the green, which the sun washed pale)
            }
        }
    }
    static func setLink(_ scene: Scene, _ k: Int, open: Bool) {
        guard (0..<2).contains(k) else { return }
        lever(scene, linkName(k), at: linkValvePoint(k), open: open)
    }

    // MARK: The voice (P03: a column sings by the air above its water; the gate's reed sounds the note it wants)

    /// Column i's note at `level`: the gate's stone tone exactly on the carved line (the teaching column: the first stone's at half tide), half an octave over the whole tide, higher water higher.
    static func hz(_ i: Int, level: Float) -> Float {
        let k = max(i - 1, 0), at = i == 0 ? 0.5 : targets[min(i, 3)]
        return ToneTable.stoneHz[k] * pow(2, (min(max(level, 0), 1) - at) * IlseTones.octavesPerLevel)
    }
    static let earshot: Float = 9, fullWithin: Float = 2.5
    /// The column the listener hears (the nearest within `earshot` of `p`) and how loud (0...1).
    static func heard(at p: SIMD3<Float>) -> (column: Int, gain: Float)? {
        var best: (column: Int, d: Float)?
        for i in 0..<count {
            let c = ArchiveLayout.column(i), d = simd_length(SIMD2(p.x - c.x, p.z - c.z))
            if d < earshot, best == nil || d < best!.d { best = (i, d) }
        }
        guard let b = best else { return nil }
        let t = min(max((earshot - b.d) / (earshot - fullWithin), 0), 1)
        return (b.column, t * t * (3 - 2 * t))
    }
}
