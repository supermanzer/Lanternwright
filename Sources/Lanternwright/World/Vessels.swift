import Metal
import simd

/// F12.11 / F12.12, GREY-BOX (plain shapes; no art until the user has played it): the two rooms that use the water columns' law once more, and what stands in them.
///  - The LEDGER LIFT (`Vessels.lift`, the room of shelves): a column with no pipe to the sea, Maren's ledger on a shelf that rides its float, and the empty bay the ledger belongs in, at the line.
///  - The CHAIN LAMP (`Vessels.lamp`, inside the dome): the same column with a lamp on its float; its light falls on the last pin of the chain on the wall, whose board carries the line.
/// Each stands among SOURCE columns with one two-way cock apiece: the handle lies along the pipe the water may run in, toward the supply or toward the vessel.
/// Geometry, poses and readouts only; the law is `SharedWater` and the rules are `ShelfAndDome`.
enum Vessels {
    struct Source { var column: SIMD2<Float>; var valve: SIMD2<Float>; var supply: [SIMD2<Float>]; var run: [SIMD2<Float>]; var notch: Float? }
    struct Site { var key: String; var target: Float; var tolerance: Float; var vessel: SIMD2<Float>; var sources: [Source] }

    /// The lift's line. One column shut in and poured once gives 0.50 at most, both together 0.67 at most, so the line (0.69 ... 0.81) asks for a column filled again and poured again on top of what the lift keeps.
    static let lift = Site(key: "lift", target: 0.75, tolerance: 0.06, vessel: SIMD2(0, -1.75), sources: [
        Source(column: SIMD2(-2.4, -1.75), valve: SIMD2(-2.4, -0.75), supply: [SIMD2(-2.4, 0.45)], run: [SIMD2(0, -0.75), SIMD2(0, -1.75)], notch: nil),
        Source(column: SIMD2(2.4, -1.75), valve: SIMD2(2.4, -0.75), supply: [SIMD2(2.4, 0.45)], run: [SIMD2(0, -0.75), SIMD2(0, -1.75)], notch: nil)])
    /// The lamp's line. Its three sources are the gates' own waters, standing for good at the lines the player held them at (0.90, 0.20, 0.45). None of them alone, poured however often, comes inside 0.585 ... 0.655:
    /// the high one passes from 0.45 straight to 0.675. The tolerance is narrower than a gate's for that reason.
    static let lamp = Site(key: "lamp", target: 0.62, tolerance: 0.035, vessel: SIMD2(0, 0), sources: [
        Source(column: SIMD2(-2.6, -1.0), valve: SIMD2(-2.6, 0), supply: [SIMD2(-2.6, 1.2), SIMD2(-7.9, 1.2)], run: [SIMD2(0, 0)], notch: WaterColumns.targets[1]),
        Source(column: SIMD2(-1.3, -3.2), valve: SIMD2(-1.3, -2.2), supply: [SIMD2(-2.4, -2.2), SIMD2(-2.4, -7.4)], run: [SIMD2(0, -2.2), SIMD2(0, 0)], notch: WaterColumns.targets[2]),
        Source(column: SIMD2(2.6, -1.0), valve: SIMD2(2.6, 0), supply: [SIMD2(2.6, 1.2), SIMD2(7.9, 1.2)], run: [SIMD2(0, 0)], notch: WaterColumns.targets[3])])
    // Written out one by one (see `ColumnPuzzle.seaNames`).
    static let liftCocks: [String] = ["ti_cock_lift_0", "ti_cock_lift_1"]
    static let lampCocks: [String] = ["ti_cock_lamp_0", "ti_cock_lamp_1", "ti_cock_lamp_2"]
    static func cocks(_ s: Site) -> [String] { s.key == "lift" ? liftCocks : lampCocks }
    static let ledgerName = "ti_maren_ledger", lampName = "ta_chain_lamp", beamName = "ta_chain_lamp_beam", spotName = "ta_chain_lamp_spot", shaftName = "ta_chain_shaft", skyName = "ta_chain_sky", glowName = "ta_dome_glow"
    static func pinName(_ k: Int) -> String { "ta_chain_pin_\(k)" }
    static func bodyName(_ s: Site) -> String { "ta_\(s.key)_works" }
    static func waterName(_ s: Site, _ i: Int) -> String { "ta_\(s.key)_water_\(i)" }
    static func floatName(_ s: Site, _ i: Int) -> String { "ta_\(s.key)_float_\(i)" }
    static func glassName(_ s: Site, _ i: Int) -> String { "ta_\(s.key)_glass_\(i)" }
    static func flowName(_ s: Site, _ i: Int, _ k: Int) -> String { "ta_\(s.key)_flow_\(i)_\(k)" }
    static func notchName(_ s: Site) -> String { "ta_\(s.key)_notch" }

    /// The site's floor, in the world: the middle of the ledger room's slab, or of the dome's.
    static func origin(_ scene: Scene, _ s: Site) -> SIMD3<Float> {
        s.key == "lift" ? ArchiveLayout.ledgerRoom + SIMD3(0, 0.07, 0) : SIMD3(ArchiveLayout.dome.x, DomeHall.floorY(scene), ArchiveLayout.dome.z)
    }
    static func foot(_ scene: Scene, _ s: Site, _ i: Int) -> SIMD3<Float> {
        let q = i < s.sources.count ? s.sources[i].column : s.vessel
        return origin(scene, s) + SIMD3(q.x, 0, q.y)
    }
    static let cockHeight: Float = 1.0
    static func cockPoint(_ scene: Scene, _ s: Site, _ i: Int) -> SIMD3<Float> { origin(scene, s) + SIMD3(s.sources[i].valve.x, cockHeight, s.sources[i].valve.y) }

    // MARK: Building

    static func build(into scene: Scene, device: MTLDevice) {
        for s in [lift, lamp] { addWorks(scene, device: device, s) }
        addLedger(scene, device: device)
        addLamp(scene, device: device)
        for s in [lift, lamp] { set(scene, s, water: SharedWater(sources: s.sources.count), matched: false) }
        setLedger(scene, level: 0, home: 0)
        setLamp(scene, level: 0, lit: 0, done: false)
    }

    private static func addWorks(_ scene: Scene, device: MTLDevice, _ s: Site) {
        let brass = ArchiveProps.brass, o = origin(scene, s)
        var b = MeshBuilder()
        var glass = MeshBuilder()
        glass.cylinder(radiusTop: WaterColumns.glassRadius, radiusBottom: WaterColumns.glassRadius, height: WaterColumns.capY - WaterColumns.plinthTop, segments: 24, smooth: true, caps: false, surface: Surface(color: SIMD3(0.86, 0.95, 0.98), roughness: 0.04, material: .emissiveGlass), transform: translation(SIMD3(0, WaterColumns.plinthTop, 0)))
        let glassMesh = glass.build(device: device, label: "vessel glass")
        var water = MeshBuilder()
        water.cylinder(radiusTop: WaterColumns.waterRadius, radiusBottom: WaterColumns.waterRadius, height: 1, segments: 20, smooth: true, surface: Surface(color: SIMD3(1, 1, 1), roughness: 0.1, material: .emissiveGlass))
        let waterMesh = water.build(device: device, label: "vessel water")
        var float = MeshBuilder()
        float.cylinder(radiusTop: 0.27, radiusBottom: 0.27, height: 0.07, segments: 20, smooth: true, surface: brass, transform: translation(SIMD3(0, -0.02, 0)))
        let floatMesh = float.build(device: device, label: "vessel float")
        var ring = MeshBuilder()
        ring.torus(major: WaterColumns.waterRadius + 0.02, minor: 0.012, segments: 24, sides: 5, surface: Surface(color: SIMD3(0.85, 0.95, 1.0), roughness: 0.2, material: .emissiveGlass))
        let ringMesh = ring.build(device: device, label: "vessel water moving")
        for i in 0...s.sources.count {
            let f = foot(scene, s, i), local = f - o
            var c = MeshBuilder()
            c.chamferBox(size: SIMD3(1.1, WaterColumns.plinthTop + 0.24, 1.1), chamfer: 0.04, surface: i == s.sources.count ? ArchiveProps.slate : ArchiveProps.slateLight, transform: translation(SIMD3(0, (WaterColumns.plinthTop - 0.06 - 0.3) / 2, 0)))
            WaterColumns.addBody(&c)
            if i < s.sources.count, let n = s.sources[i].notch {          // the gate's own line, green as it was left, so the water is known again (and is not taken for a line still to be met)
                var k = MeshBuilder()
                for face: Float in [-1, 1] { WaterColumns.addNotch(&k, rod: WaterColumns.scaleX, y: WaterColumns.waterTop(level: n), z: 0, outward: -1, face: face) }
                scene.add("ta_\(s.key)_known_\(i)", mesh: k.build(device: device, label: "known line \(i)"), uniforms: ObjectUniforms(model: translation(f), tint: WaterColumns.notchMatchedTint, emissive: SIMD4(WaterColumns.notchMatched, WaterColumns.notchMatchedGlow)))
            }
            b.append(c, transform: translation(local))
            scene.add(waterName(s, i), mesh: waterMesh, uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: WaterColumns.waterTint, emissive: SIMD4(WaterColumns.water, 0.7)))
            scene.add(floatName(s, i), mesh: floatMesh)
            for k in 0..<WaterColumns.flowRings { scene.add(flowName(s, i, k), mesh: ringMesh, uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(0.6, 0.85, 1.0, 1.8)), hidden: true) }
            scene.add(glassName(s, i), mesh: glassMesh, uniforms: ObjectUniforms(model: translation(f), tint: SIMD4(0.92, 0.98, 1, 1), emissive: SIMD4(0, 0, 0, 0)), refractive: true)
            scene.colliders.addCylinder(center: SIMD2(f.x, f.z), radius: 0.6, minY: f.y - 1, maxY: f.y + WaterColumns.capY)
        }
        for (i, src) in s.sources.enumerated() { addPipes(&b, s, src, last: i == s.sources.count - 1); let p = cockPoint(scene, s, i)
            scene.colliders.addCylinder(center: SIMD2(p.x, p.z), radius: 0.18, minY: o.y - 1, maxY: p.y)
            scene.add(cocks(s)[i], mesh: pointerMesh(device: device, cocks(s)[i])) }
        scene.add(bodyName(s), mesh: b.build(device: device, label: "\(s.key) works"), uniforms: ObjectUniforms(model: translation(o), emissive: s.key == "lamp" ? DomeHall.fill : SIMD4(0, 0, 0, 0)))
        if s.key == "lift" {          // the lamp's line is on its wall board instead
            var n = MeshBuilder()
            for face: Float in [-1, 1] { WaterColumns.addNotch(&n, rod: WaterColumns.scaleX, y: WaterColumns.waterTop(level: s.target), z: 0, outward: -1, face: face, tolerance: s.tolerance) }
            scene.add(notchName(s), mesh: n.build(device: device, label: "lift notch"), uniforms: ObjectUniforms(model: translation(foot(scene, s, s.sources.count))))
        }
    }

    /// One source's pipework in the site's frame: a standpipe under the handle; from it three pipes at the handle's height, to the column behind it, on to the supply, and square off toward the vessel, the last two going down to the floor.
    /// A lever with ONE red end, an arrow along +x: it lies over the pipe the column is joined to (the stranger test could not read a lever with two alike).
    static func pointerMesh(device: MTLDevice, _ label: String) -> Mesh {
        var m = MeshBuilder()
        m.box(size: SIMD3(0.74, 0.07, 0.09), surface: ArchiveProps.brass, transform: translation(SIMD3(0.07, 0.08, 0)))
        m.cylinder(radiusTop: 0.01, radiusBottom: 0.17, height: 0.34, segments: 4, smooth: false, surface: WaterColumns.grip, transform: translation(SIMD3(0.40, 0.08, 0)) * rotationZ(-.pi / 2))
        m.cylinder(radiusTop: 0.08, radiusBottom: 0.08, height: 0.16, segments: 14, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(0, -0.06, 0)))
        return m.build(device: device, label: label)
    }
    private static func addPipes(_ b: inout MeshBuilder, _ s: Site, _ src: Source, last: Bool) {
        let brass = ArchiveProps.brass, v = src.valve, y = cockHeight - 0.1, r: Float = 0.08, low: Float = 0.10
        func at(_ q: SIMD2<Float>, _ h: Float) -> SIMD3<Float> { SIMD3(q.x, h, q.y) }
        b.cylinder(radiusTop: 0.075, radiusBottom: 0.075, height: y, segments: 12, smooth: true, surface: brass, transform: translation(at(v, 0)))
        b.sphere(radius: 0.14, segments: 14, surface: brass, transform: translation(at(v, y)))
        b.tube(points: [at(src.column, y), at(v, y)], radii: [r, r], sides: 10, caps: false, surface: brass)
        func leg(_ to: [SIMD2<Float>]) {
            let d = simd_normalize(to[0] - v)
            let pts = [at(v, y), at(v + d * 0.62, y), at(v + d * 0.80, y - 0.2), at(v + d * 0.80, low)] + to.map { at($0, low) }
            b.tube(points: pts, radii: [Float](repeating: r, count: pts.count), sides: 10, caps: true, surface: brass)
        }
        leg(src.supply); leg(src.run)
        guard s.key == "lift", let end = src.supply.last else { return }
        // The sea's little stone well, as at every column outside.
        for k: Float in [-1, 1] {
            b.chamferBox(size: SIMD3(0.78, 0.34, 0.14), chamfer: 0.03, surface: ArchiveProps.slate, transform: translation(SIMD3(end.x, 0.05, end.y + k * 0.32)))
            b.chamferBox(size: SIMD3(0.14, 0.34, 0.50), chamfer: 0.03, surface: ArchiveProps.slate, transform: translation(SIMD3(end.x + k * 0.32, 0.05, end.y)))
        }
        b.box(size: SIMD3(0.50, 0.02, 0.50), surface: Surface(color: SIMD3(0.10, 0.30, 0.55), roughness: 0.08, material: .paint), transform: translation(SIMD3(end.x, 0.15, end.y)))
    }

    // MARK: The ledger and its bay

    /// The bay: its middle (x, z) in the room's frame, and its shelf's top: exactly where the carriage stands with the water on the line.
    static let bayXZ = SIMD2<Float>(1.36, -2.32), bayWidth: Float = 0.80
    static var bayShelf: Float { WaterColumns.waterTop(level: lift.target) }
    static func ledgerPoint(_ scene: Scene) -> SIMD3<Float> { origin(scene, lift) + SIMD3(bayXZ.x, bayShelf + 0.22, bayXZ.y + 0.12) }

    private static func addLedger(_ scene: Scene, device: MTLDevice) {
        let o = origin(scene, lift), oak = ArchiveProps.oak, c = bayXZ, h: Float = 3.05, d: Float = 0.42
        var b = MeshBuilder()
        for sx: Float in [-1, 1] { b.box(size: SIMD3(0.06, h, d), surface: oak, transform: translation(SIMD3(c.x + sx * (bayWidth / 2 - 0.03), h / 2, c.y))) }
        b.box(size: SIMD3(bayWidth - 0.13, h - 0.03, 0.03), surface: oak, transform: translation(SIMD3(c.x, h / 2, c.y - d / 2 + 0.02)))
        let tops: [Float] = [0.10, 0.62, 1.16, 1.72, bayShelf, h - 0.02]
        for y in tops { b.box(size: SIMD3(bayWidth - 0.12, 0.05, d - 0.01), surface: oak, transform: translation(SIMD3(c.x, y - 0.025, c.y))) }
        for (row, y) in tops.dropLast(2).enumerated() {          // every other bay is full of ledgers
            var x = c.x - bayWidth / 2 + 0.08, k: Int32 = 0
            while x < c.x + bayWidth / 2 - 0.15 {
                k += 1
                let u = Island.noise.unit(Int32(row) &* 31 &+ k, 977), w = 0.06 + 0.05 * u
                b.box(size: SIMD3(w, 0.32 + 0.09 * u, 0.28), surface: Surface(color: SIMD3(0.30, 0.20, 0.13) * (0.7 + 0.6 * u), roughness: 0.85, material: .paper), transform: translation(SIMD3(x + w / 2, y + (0.32 + 0.09 * u) / 2, c.y)))
                x += w + 0.005
            }
        }
        // The bay's lip, in the notch's brass, runs across to the lift's glass: the shelf the carriage has to come level with.
        b.box(size: SIMD3(bayWidth + 0.02, 0.05, 0.05), surface: ArchiveProps.brass, transform: translation(SIMD3(c.x, bayShelf - 0.025, c.y + d / 2 + 0.02)))
        scene.add("ta_lift_case", mesh: b.build(device: device, label: "ledger case"), uniforms: ObjectUniforms(model: translation(o)))
        for dx: Float in [-0.2, 0.2] { scene.colliders.addCylinder(center: SIMD2(o.x + c.x + dx, o.z + c.y), radius: 0.3, minY: o.y - 1, maxY: o.y + h) }
        var glow = MeshBuilder()
        glow.box(size: SIMD3(bayWidth - 0.16, h - bayShelf - 0.10, 0.02), surface: Surface(color: SIMD3(1, 1, 1), roughness: 0.6, material: .emissiveGlass), transform: translation(SIMD3(c.x, (h + bayShelf) / 2 - 0.01, c.y - d / 2 + 0.05)))
        scene.add("ta_lift_bay", mesh: glow.build(device: device, label: "ledger bay"), uniforms: ObjectUniforms(model: translation(o), tint: SIMD4(0.8, 0.6, 0.35, 1), emissive: SIMD4(1.0, 0.62, 0.25, 0.9)))
        // The carriage: a collar round the glass and a shelf on its right. The book is its own item: it moves over into the bay.
        var car = MeshBuilder()
        car.torus(major: 0.47, minor: 0.035, segments: 28, sides: 6, surface: ArchiveProps.brass, transform: translation(SIMD3(0, -0.04, 0)))
        car.box(size: SIMD3(0.46, 0.05, 0.40), surface: ArchiveProps.brass, transform: translation(SIMD3(0.72, -0.025, 0)))
        scene.add("ta_lift_carriage", mesh: car.build(device: device, label: "ledger carriage"))
        var book = MeshBuilder()
        book.box(size: SIMD3(0.32, 0.42, 0.10), surface: Surface(color: SIMD3(0.55, 0.07, 0.05), roughness: 0.7, material: .paint), transform: translation(SIMD3(0, 0.21, 0)))
        book.box(size: SIMD3(0.28, 0.38, 0.104), surface: Surface(color: SIMD3(0.90, 0.84, 0.68), roughness: 0.9, material: .paper), transform: translation(SIMD3(0.025, 0.21, 0)) * float4x4(diagonal: SIMD4(1, 1, 0.8, 1)))
        for y: Float in [0.08, 0.34] { book.box(size: SIMD3(0.325, 0.03, 0.108), surface: ArchiveProps.brass, transform: translation(SIMD3(0, y, 0))) }
        scene.add(ledgerName, mesh: book.build(device: device, label: "Maren's ledger"))
    }
    /// The carriage at the lift's water, the ledger on it (`home` 0) or moved across into its bay (1).
    static func setLedger(_ scene: Scene, level: Float, home: Float) {
        let f = foot(scene, lift, 2), y = WaterColumns.waterTop(level: level), t = min(max(home, 0), 1), o = origin(scene, lift)
        scene.update("ta_lift_carriage") { $0.uniforms.model = translation(f + SIMD3(0, y, 0)) }
        let from = f + SIMD3(0.72, y, 0), to = SIMD3(o.x + bayXZ.x, o.y + bayShelf, o.z + bayXZ.y + 0.08)
        scene.update(ledgerName) { $0.uniforms.model = translation(from + (to - from) * t) }
    }

    // MARK: The lamp, the chain on the wall and the light that leaves

    static let lampAbove: Float = 0.18          // the flame above its water
    /// Where a point of the map (`ChainMap`'s card) comes on the wall: its bearing (from north, + east) and its height above the dome's floor. The first stand hangs at -26 degrees and the last at +52, so that from
    /// the doorway neither the lamp's column nor its board hides any of them; the heights are the map's own ups and downs, hung so that the LAST ring is where the flame stands with the water on the line.
    static func onWall(_ p: (x: Double, y: Double)) -> (bearing: Float, height: Float) {
        let pins = ChainMap.pins, end = pins[pins.count - 1], t = (p.x - pins[0].x) / max(end.x - pins[0].x, 0.01)
        return ((Float(t) * 78 - 26) * .pi / 180, WaterColumns.waterTop(level: lamp.target) + lampAbove + Float(end.y - p.y) * 3.0)
    }
    static func pinBearing(_ k: Int) -> Float { onWall(ChainMap.pins[k]).bearing }
    static func pinHeight(_ k: Int) -> Float { onWall(ChainMap.pins[k]).height }
    /// The broken line's links, in order: the strokes of the map between the last stand reached and the last ring. They light one by one, then the ring.
    static var darkLinks: [ChainMap.Stroke] {
        let from = ChainMap.pins[ChainMap.reached - 1].x, to = ChainMap.pins[ChainMap.pins.count - 1].x
        return ChainMap.strokes.filter { $0.a.x > from && $0.b.x < to }
    }
    static func linkName(_ k: Int) -> String { "ta_chain_link_\(k)" }
    static func wallPoint(_ scene: Scene, _ k: Int, y: Float, out: Float = 0) -> SIMD3<Float> {
        let a = pinBearing(k), r = DomeHall.inner - 0.12 - out
        return origin(scene, lamp) + SIMD3(sin(a) * r, y, -cos(a) * r)
    }
    private static func addLamp(_ scene: Scene, device: MTLDevice) {
        let o = origin(scene, lamp), n = ChainMap.pins.count, last = n - 1
        // The chain on the wall, drawn from the map's own strokes: brass where it is whole and at its loose end; the broken line's links are items of their own, dark until the lamp lights them.
        var chain = MeshBuilder()
        func stroke(_ m: inout MeshBuilder, _ s: ChainMap.Stroke, _ radius: Float, _ surface: Surface) {          // along the wall, not through the room
            let from = onWall(s.a), to = onWall(s.b), steps = max(2, Int(abs(to.bearing - from.bearing) * 180 / .pi / 5) + 1), r = DomeHall.inner - 0.10
            let pts = (0...steps).map { j -> SIMD3<Float> in
                let t = Float(j) / Float(steps), a = from.bearing + (to.bearing - from.bearing) * t
                return SIMD3(sin(a) * r, from.height + (to.height - from.height) * t, -cos(a) * r)
            }
            m.tube(points: pts, radii: [Float](repeating: radius, count: pts.count), sides: 6, caps: true, surface: surface)
        }
        let dark = darkLinks
        for s in ChainMap.strokes where !dark.contains(where: { $0.a.x == s.a.x }) {
            let from = onWall(s.a), to = onWall(s.b), side = DomeHall.lintelBearing
            guard from.bearing < -side, to.bearing > side else { stroke(&chain, s, 0.025, ArchiveProps.brass); continue }
            // F14.6: this one passes the north door: it is carried over the lintel.
            let r = DomeHall.inner - 0.10, over = DomeHall.doorHeight + 0.62
            var way = [from, (-side, over)], pts: [SIMD3<Float>] = []
            for k in 1...4 { way.append((-side + 2 * side * Float(k) / 4, over)) }
            way.append(to)
            for (p, q) in zip(way, way.dropFirst()) { for j in 0..<4 { let t = Float(j) / 4, a = p.0 + (q.0 - p.0) * t; pts.append(SIMD3(sin(a) * r, p.1 + (q.1 - p.1) * t, -cos(a) * r)) } }
            pts.append(SIMD3(sin(to.bearing) * r, to.height, -cos(to.bearing) * r))
            chain.tube(points: pts, radii: [Float](repeating: 0.025, count: pts.count), sides: 6, caps: true, surface: ArchiveProps.brass)
        }
        for (k, s) in dark.enumerated() {
            var m = MeshBuilder(); stroke(&m, s, 0.035, Surface(color: SIMD3(1, 1, 1), roughness: 0.4, material: .emissiveGlass))
            scene.add(linkName(k), mesh: m.build(device: device, label: "chain link \(k)"), uniforms: ObjectUniforms(model: translation(o)))
        }
        // The last pin's board: the gates' board again (the same ten ticks, the same height for a tenth), with its line on the last pin.
        let a = pinBearing(last), board = translation(SIMD3(sin(a) * (DomeHall.inner - 0.16), 0, -cos(a) * (DomeHall.inner - 0.16))) * rotationY(-a)
        let foot = WaterColumns.waterTop(level: 0) + lampAbove, mid = foot + WaterColumns.waterHeight / 2
        chain.chamferBox(size: SIMD3(1.5, WaterColumns.waterHeight + 0.4, 0.12), chamfer: 0.03, surface: Surface(color: SIMD3(0.10, 0.11, 0.13), roughness: 0.85, material: .standard), transform: board * translation(SIMD3(0, mid, 0)))
        var ticks = MeshBuilder()
        WaterColumns.addScale(&ticks, x: 0.24, foot: foot, z: 0.08, outward: 1)
        chain.append(ticks, transform: board)
        scene.add("ta_chain_wall", mesh: chain.build(device: device, label: "chain on the wall"), uniforms: ObjectUniforms(model: translation(o), emissive: DomeHall.fill))
        var notch = MeshBuilder()
        let half = lamp.tolerance * WaterColumns.waterHeight, y = foot + WaterColumns.waterHeight * lamp.target
        for s: Float in [-1, 1] { notch.box(size: SIMD3(0.82, 0.06, 0.07), surface: WaterColumns.notchSurface, transform: board * translation(SIMD3(-0.19, y + s * (half + 0.03), 0.12))) }
        notch.box(size: SIMD3(0.12, 2 * half + 0.12, 0.07), surface: WaterColumns.notchSurface, transform: board * translation(SIMD3(-0.54, y, 0.12)))
        scene.add(notchName(lamp), mesh: notch.build(device: device, label: "lamp notch"), uniforms: ObjectUniforms(model: translation(o)))
        for k in 0..<n {
            var p = MeshBuilder()
            let s = Surface(color: SIMD3(1, 1, 1), roughness: 0.4, material: .emissiveGlass)
            if k == last { p.torus(major: 0.17, minor: 0.035, segments: 24, sides: 8, surface: s, transform: rotationY(-a) * rotationX(.pi / 2)) }          // the empty ring: the pin with no name
            else { p.sphere(radius: 0.15, segments: 16, surface: s) }
            scene.add(pinName(k), mesh: p.build(device: device, label: "chain pin \(k)"), uniforms: ObjectUniforms(model: translation(wallPoint(scene, k, y: pinHeight(k), out: k == last ? 0.22 : 0))))
        }
        var flame = MeshBuilder()
        flame.sphere(radius: 0.15, segments: 16, surface: Surface(color: SIMD3(1, 1, 1), roughness: 0.4, material: .emissiveGlass))
        scene.add(lampName, mesh: flame.build(device: device, label: "chain lamp"))
        var spot = MeshBuilder()
        spot.torus(major: 0.06, minor: 0.03, segments: 24, sides: 8, surface: Surface(color: WaterColumns.light, roughness: 0.3, material: .emissiveGlass), transform: rotationY(-a) * rotationX(.pi / 2))
        scene.add(spotName, mesh: spot.build(device: device, label: "chain lamp spot"), uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(WaterColumns.light, 3.5)))
        func bar(_ w: Float) -> Mesh {
            var m = MeshBuilder()
            m.box(size: SIMD3(w, 1, w), surface: Surface(color: WaterColumns.light, roughness: 0.3, material: .emissiveGlass), transform: translation(SIMD3(0, 0.5, 0)))
            return m.build(device: device, label: "chain light")
        }
        let u = ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(WaterColumns.light, 3.2))
        scene.add(beamName, mesh: bar(0.022), uniforms: u)
        scene.add(shaftName, mesh: bar(0.16), uniforms: u, hidden: true)
        scene.add(skyName, mesh: bar(0.30), uniforms: u, hidden: true)
        scene.add(glowName, mesh: bar(0.22), uniforms: ObjectUniforms(model: matrix_identity_float4x4, tint: SIMD4(0.8, 0.55, 0.3, 1), emissive: SIMD4(1.0, 0.66, 0.28, 3)), hidden: true)
    }
    /// The seconds' worth of the ending: `lit` 0 (dark) ... 1. The chain lights link by link along the first two thirds; then the light goes up into the glass on the dome's crown (F14.5), and from the glass down into the chamber behind the dome, onto the lens there (F14.6).
    static func setLamp(_ scene: Scene, level: Float, lit: Float, done: Bool) {
        let n = ChainMap.pins.count, last = n - 1, f = foot(scene, lamp, 3)
        let flame = f + SIMD3(0, WaterColumns.waterTop(level: level) + lampAbove, 0)
        scene.update(lampName) { $0.uniforms.model = translation(flame); $0.uniforms.emissive = SIMD4(1.0, 0.66, 0.28, done ? 6 : 2.2) }
        let spot = wallPoint(scene, last, y: WaterColumns.waterTop(level: level) + lampAbove, out: 0.24)
        scene.update(spotName) { $0.uniforms.model = translation(spot) }
        WaterColumns.span(scene, beamName, flame, spot)
        // The stands reached are alight already, as the map has them; then link by link along the broken line, and the empty ring last.
        let steps = Float(darkLinks.count + 1)
        func light(_ name: String, _ on: Bool) {
            scene.update(name) { $0.uniforms.tint = on ? SIMD4(1, 0.8, 0.5, 1) : SIMD4(0.35, 0.27, 0.14, 1); $0.uniforms.emissive = on ? SIMD4(1.0, 0.66, 0.28, 4) : SIMD4(1.0, 0.7, 0.3, 0.15) }
        }
        for k in 0..<n { light(pinName(k), k < ChainMap.reached || lit * 1.5 >= 1) }
        for k in darkLinks.indices { light(linkName(k), lit * 1.5 >= Float(k + 1) / steps) }
        let up = min(max((lit - 0.70) / 0.12, 0), 1), out = min(max((lit - 0.82) / 0.18, 0), 1)
        let glass = DomeHall.glassPoint(scene), waiting = !scene.archive.domeBlocking && lit <= 0
        scene.update(DomeHall.glassName) { $0.uniforms.tint = waiting || up >= 1 ? SIMD4(1, 0.8, 0.5, 1) : SIMD4(0.42, 0.46, 0.48, 1); $0.uniforms.emissive = SIMD4(1.0, 0.66, 0.28, up >= 1 ? 6 : (waiting ? 1.1 : 0.05)) }
        scene.update(shaftName) { $0.hidden = up <= 0 }
        // The door open and the chain still dark: the lamp's own light stands faint and short over the crown's glass, so the dome is seen from the paths below it (F12.2).
        scene.update(glowName) { $0.hidden = !waiting }
        WaterColumns.span(scene, glowName, glass, glass + SIMD3(0, 14, 0))
        if up > 0 { WaterColumns.span(scene, shaftName, flame, flame + (glass - flame) * up) }
        scene.update(skyName) { $0.hidden = out <= 0 }
        if out > 0 { WaterColumns.span(scene, skyName, glass, glass + (ChamberHall.lensCentre - glass) * out) }
    }

    // MARK: Driving the columns

    static func set(_ scene: Scene, _ s: Site, water w: SharedWater, matched: Bool) {
        var was = scene.archive.vesselShown[s.key] ?? w.shown, flow = scene.archive.vesselFlow[s.key] ?? [Float](repeating: 0, count: w.shown.count)
        let cycle = Float(WaterColumns.flowRings) * WaterColumns.flowSpacing
        for (i, l) in w.shown.enumerated() {
            let f = foot(scene, s, i), top = WaterColumns.waterTop(level: l), delta = l - was[i]
            let moving = abs(delta) > 1e-4 && abs(delta) < 0.05          // a pour, not the tide's slow walk (0.0003 a tick at most) nor a load
            if moving { flow[i] += delta * 6 }
            for k in 0..<WaterColumns.flowRings {
                let h = (Float(k) * WaterColumns.flowSpacing + flow[i]).truncatingRemainder(dividingBy: cycle), y = WaterColumns.waterFloor + (h < 0 ? h + cycle : h)
                scene.update(flowName(s, i, k)) { $0.hidden = !moving || y > top - 0.03; $0.uniforms.model = translation(f + SIMD3(0, y, 0)) }
            }
            scene.update(waterName(s, i)) { $0.uniforms.model = translation(f + SIMD3(0, WaterColumns.waterFloor, 0)) * float4x4(diagonal: SIMD4(1, top - WaterColumns.waterFloor, 1, 1)) }
            scene.update(floatName(s, i)) { $0.uniforms.model = translation(f + SIMD3(0, top + 0.02, 0)) }
        }
        was = w.shown
        scene.archive.vesselShown[s.key] = was; scene.archive.vesselFlow[s.key] = flow
        for (i, src) in s.sources.enumerated() {
            let to = simd_normalize((w.joined[i] ? src.run[0] : src.supply[0]) - src.valve), p = cockPoint(scene, s, i)
            scene.update(cocks(s)[i]) { $0.uniforms.model = translation(p) * rotationY(atan2(-to.y, to.x)) }
        }
        for (i, src) in s.sources.enumerated() {          // a gate's line is green while its water stands on it, dark while it is lent out
            guard let n = src.notch else { continue }
            let on = abs(w.shown[i] - n) < 0.06
            scene.update("ta_\(s.key)_known_\(i)") {
                $0.uniforms.emissive = on ? SIMD4(WaterColumns.notchMatched, WaterColumns.notchMatchedGlow) : SIMD4(0, 0, 0, 0)
                $0.uniforms.tint = on ? WaterColumns.notchMatchedTint : SIMD4(0.10, 0.22, 0.14, 1)
            }
        }
        scene.update(notchName(s)) {
            $0.uniforms.emissive = matched ? SIMD4(WaterColumns.notchMatched, WaterColumns.notchMatchedGlow) : SIMD4(WaterColumns.notchIdle, WaterColumns.notchIdleGlow)
            $0.uniforms.tint = matched ? WaterColumns.notchMatchedTint : SIMD4(1, 1, 1, 1)
        }
    }
}

/// F12.12 (grey-box): the dome is hollow: a drum with a doorway on the south, a slab floor, and a crown with a glass over it. Its door is shut until the Ledger Lift is solved.
/// F14.6: a second doorway on the north, toward the chamber, shut until the Chain Lamp's light has gone there.
enum DomeHall {
    static let inner: Float = 8.2, doorHalf: Float = 1.05, doorHeight: Float = 3.0, floorTop: Float = 0.05, doorDrop: Float = 3.3
    static let rampEnd: Float = 13.0          // how far south of the dome's axis the ramp meets the ground
    static let northRampEnd: Float = 11.0
    static let doorName = "ta_dome_door", northDoorName = "ta_dome_north_door", glassName = "ta_crown_glass", insideName = "ta_dome_inside"
    /// A little light of its own on everything in the hall: the shell shades it from the whole sky.
    static let fill = SIMD4<Float>(0.62, 0.52, 0.40, 0.10)
    static var crownY: Float { ArchiveProps.domePoint(14, 0).y }
    /// F14.5: the glass on the crown, which the lamp's light goes up into and leaves from.
    static let glassRadius: Float = 0.85
    static func glassPoint(_ scene: Scene) -> SIMD3<Float> { SIMD3(ArchiveLayout.dome.x, footY(scene) + crownY + 1.05, ArchiveLayout.dome.z) }
    /// The bearing of the north door's outer jamb, seen from the lamp.
    static let lintelBearing: Float = 12 * .pi / 180
    static func footY(_ scene: Scene) -> Float { let c = ArchiveLayout.dome; return Placement.upright(terrain: scene.terrain, x: c.x, z: c.z, radius: ArchiveProps.domeDrum, yaw: 0).transform.columns.3.y }
    static func floorY(_ scene: Scene) -> Float { footY(scene) + floorTop }
    static let wallRadius: Float = 8.7, wallCollider: Float = 0.9
    /// The whole drum as one solid, for whatever must not be put inside it (the route's lanterns).
    static func solid(_ scene: Scene) -> CylinderCollider { let c = ArchiveLayout.dome; return CylinderCollider(center: SIMD2(c.x, c.z), radius: ArchiveProps.domeDrum + 0.4, minY: c.y - 4, maxY: c.y + 20) }

    static func add(_ scene: Scene, device: MTLDevice, drop: Float) {
        let c = ArchiveLayout.dome, y = footY(scene), place = translation(SIMD3(c.x, y, c.z)), top = ArchiveProps.domeDrumH + 0.4
        var b = MeshBuilder()
        let stone = Surface(color: SIMD3(0.46, 0.47, 0.46), roughness: 0.9, material: .dressed)
        b.lathe(profile: [SIMD2(inner, doorHeight), SIMD2(inner, -drop)], segments: 48, smooth: true, surface: stone, omit: doorway)
        b.lathe(profile: [SIMD2(inner, top), SIMD2(inner, doorHeight)], segments: 48, smooth: true, surface: stone)
        b.lathe(profile: (0...14).reversed().map { ArchiveProps.domePoint($0, ArchiveProps.domeDrum - inner) }, segments: 48, smooth: true, surface: ArchiveProps.brass)
        b.cylinder(radiusTop: inner + 0.05, radiusBottom: inner + 0.05, height: 0.3, segments: 48, smooth: false, surface: Surface(color: SIMD3(0.72, 0.74, 0.72), roughness: 0.85, material: .dressed), transform: translation(SIMD3(0, floorTop - 0.3, 0)))
        scene.add(insideName, mesh: b.build(device: device, label: "dome hall"), uniforms: ObjectUniforms(model: place, emissive: fill))
        scene.platforms.append(Scene.Platform(center: SIMD2(c.x, c.z), radius: inner, top: y + floorTop))
        // The pad falls away toward the door (the slab lies on its highest ground): a stone ramp up to the sill, walked on at the height it is drawn.
        let from = SIMD2(c.x, c.z + inner - 0.05), to = SIMD2(c.x, c.z + rampEnd), high = y + floorTop, low = scene.terrain.sampleHeight(x: to.x, z: to.y)
        let run = to.y - from.y, fall = high - low, slope = atan2(fall, run), half = doorHalf - 0.03
        var ramp = MeshBuilder()
        ramp.box(size: SIMD3(2 * half, 0.8, simd_length(SIMD2(run, fall))), surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, (high + low) / 2, (from.y + to.y) / 2)) * rotationX(slope) * translation(SIMD3(0, -0.4, 0)))
        scene.add("ta_dome_ramp", mesh: ramp.build(device: device, label: "dome ramp"), uniforms: ObjectUniforms(model: translation(SIMD3(c.x, 0, 0))))
        scene.walkables.append(Walkable(a: from, b: to, halfWidth: half, y0: high, y1: low, surface: .stone))
        // The door: oak and iron in the doorway, as the ledger room's; it sinks.
        var d = MeshBuilder()
        d.box(size: SIMD3(2 * doorHalf, doorHeight + 0.06, 0.18), surface: ArchiveProps.oak, transform: translation(SIMD3(0, (doorHeight + 0.06) / 2, 0)))
        for h: Float in [0.5, 1.5, 2.5] { d.box(size: SIMD3(2 * doorHalf - 0.02, 0.1, 0.22), surface: ArchiveProps.iron, transform: translation(SIMD3(0, h, 0))) }
        d.torus(major: 0.14, minor: 0.022, segments: 14, sides: 5, surface: ArchiveProps.brass, transform: translation(SIMD3(0.6, 1.2, 0.12)) * rotationX(.pi / 2))
        scene.add(doorName, mesh: d.build(device: device, label: "dome door"), uniforms: ObjectUniforms(model: doorModel(scene, open: 0)))
        scene.add(northDoorName, mesh: d.build(device: device, label: "dome north door"), uniforms: ObjectUniforms(model: northDoorModel(scene, open: 0)))
        // A level stone way from the north door's sill to the slope behind the dome.
        let nFrom = SIMD2(c.x, c.z - inner + 0.05), nTo = SIMD2(c.x, c.z - northRampEnd), nLow = scene.terrain.sampleHeight(x: nTo.x, z: nTo.y), nRun = nFrom.y - nTo.y
        var way = MeshBuilder()
        way.box(size: SIMD3(2 * half, 1.0, simd_length(SIMD2(nRun, high - nLow))), surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, (high + nLow) / 2, (nFrom.y + nTo.y) / 2)) * rotationX(atan2(nLow - high, nRun)) * translation(SIMD3(0, -0.5, 0)))
        scene.add("ta_dome_north_way", mesh: way.build(device: device, label: "dome north way"), uniforms: ObjectUniforms(model: translation(SIMD3(c.x, 0, 0))))
        scene.walkables.append(Walkable(a: nFrom, b: nTo, halfWidth: half, y0: high, y1: nLow, surface: .stone))
        // F14.5: the glass on the crown, in a cage of four brass ribs under a finial. It is dull until light comes into it.
        let g = glassPoint(scene) - SIMD3(c.x, y, c.z), ringR = ArchiveProps.domePoint(14, 0.4).x + 0.2
        var cage = MeshBuilder()
        for k in 0..<4 {
            let a = (Float(k) + 0.5) * .pi / 2
            let pts = (0...8).map { j -> SIMD3<Float> in let t = Float(j) / 8, r = ringR * cos(t * .pi / 2 * 0.96); return SIMD3(cos(a) * r, crownY - 0.05 + (g.y + glassRadius + 0.35 - crownY) * sin(t * .pi / 2), sin(a) * r) }
            cage.tube(points: pts, radii: [Float](repeating: 0.06, count: pts.count), sides: 6, caps: true, surface: ArchiveProps.brass)
        }
        cage.sphere(radius: 0.16, segments: 12, surface: ArchiveProps.brass, transform: translation(SIMD3(0, g.y + glassRadius + 0.38, 0)))
        scene.add("ta_crown_cage", mesh: cage.build(device: device, label: "crown cage"), uniforms: ObjectUniforms(model: place))
        var ball = MeshBuilder()
        ball.sphere(radius: glassRadius, segments: 28, surface: Surface(color: SIMD3(1, 1, 1), roughness: 0.15, material: .emissiveGlass))
        scene.add(glassName, mesh: ball.build(device: device, label: "crown glass"), uniforms: ObjectUniforms(model: translation(glassPoint(scene)), tint: SIMD4(0.42, 0.46, 0.48, 1), emissive: SIMD4(1.0, 0.66, 0.28, 0.05)))
        scene.colliders.cylinders.append(solid(scene))          // shut: the one smooth drum, as it always was
    }
    /// The open dome's colliders: the wall as a ring of cylinders (its outside where the solid drum's was; close enough together to slide along) with a gap at the south (and, once that door is open, at the north), and the doorways' jambs.
    static func hollow(_ scene: Scene, north: Bool) -> [CylinderCollider] {
        let c = ArchiveLayout.dome, lo = c.y - 4, hi = c.y + 20
        var out: [CylinderCollider] = []
        for k in 0..<120 {
            let a = (Float(k) + 0.5) * 3 * .pi / 180
            if abs(a - .pi / 2) * wallRadius < doorHalf + wallCollider || (north && abs(a - 1.5 * .pi) * wallRadius < doorHalf + wallCollider) { continue }
            out.append(CylinderCollider(center: SIMD2(c.x + cos(a) * wallRadius, c.z + sin(a) * wallRadius), radius: wallCollider, minY: lo, maxY: hi))
        }
        for sx: Float in [-1, 1] { for z: Float in [8.4, 9.2] + (north ? [-8.4, -9.2] : []) { out.append(CylinderCollider(center: SIMD2(c.x + sx * (doorHalf + 0.42), c.z + z), radius: 0.42, minY: lo, maxY: hi)) } }
        return out
    }
    /// The lathe segments (of 48) left out for the doorways: 82.5 to 97.5 degrees, the south, and 262.5 to 277.5, the north.
    static let doorway: Set<Int> = [11, 12, 35, 36]
    static func doorModel(_ scene: Scene, open: Float) -> float4x4 { translation(SIMD3(ArchiveLayout.dome.x, footY(scene) - min(max(open, 0), 1) * doorDrop, ArchiveLayout.dome.z + 9.05)) }
    static func northDoorModel(_ scene: Scene, open: Float) -> float4x4 { translation(SIMD3(ArchiveLayout.dome.x, footY(scene) - min(max(open, 0), 1) * doorDrop, ArchiveLayout.dome.z - 9.05)) * rotationY(.pi) }
    /// Drives the doors, 0 shut ... 1 open (the same rule as `LedgerRoom.setDoor`). The north one opens only in an open dome.
    static func setDoor(_ scene: Scene, open: Float, north: Float = 0) {
        let m = doorModel(scene, open: open), n = northDoorModel(scene, open: north), st = scene.archive
        scene.update(doorName) { $0.uniforms.model = m }
        scene.update(northDoorName) { $0.uniforms.model = n }
        let shut = open < 0.5, northShut = shut || north < 0.5
        guard shut != st.domeBlocking || northShut != st.domeNorthBlocking else { return }
        let was = st.domeBlocking ? [solid(scene)] : hollow(scene, north: !st.domeNorthBlocking), now = shut ? [solid(scene)] : hollow(scene, north: !northShut)
        scene.colliders.cylinders.removeAll { c in was.contains { $0.center == c.center && $0.radius == c.radius } }
        scene.colliders.cylinders += now
        st.domeBlocking = shut; st.domeNorthBlocking = northShut
    }
}
