import Metal
import simd

/// P03 (A1, builder A): the WATER COLUMNS, the Tide Archive's one law ("still water keeps its level; joined water shares it"). Column 0 teaches on the landing; columns 1 (tide), 2 (wind) and 3 (stone) stand on the dry
/// rims above their sluice gates. Builder B owns the rules (`Game/ColumnPuzzle.swift`); this file is geometry and poses only, driven by `set` and `setLink`.
/// Positions are `ArchiveLayout.column`; interaction points are base-ground heights (`TideSpots` lifts boxes to the built terrain).
enum WaterColumns {
    static let count = 4
    /// The level (0 low water ... 1 high) each column's gate asks for; index 0 (teaching) has none.
    static let targets: [Float] = [0, 0.90, 0.20, 0.45]
    static func columnName(_ i: Int) -> String { "ta_column_\(i)" }
    static func waterName(_ i: Int) -> String { "ta_column_water_\(i)" }
    static func leverName(_ i: Int) -> String { "ta_column_valve_\(i)" }
    static func linkName(_ k: Int) -> String { "ta_column_link_\(k)" }
    /// The sea valve of column i (0...2; column 3 has no sea valve).
    static func seaValvePoint(_ i: Int) -> SIMD3<Float> { ArchiveLayout.column(i) + SIMD3(0.75, 1.0, -0.25) }
    /// Link valve k (0 joins columns 1 and 3, k 1 joins 2 and 3): both stand beside column 3, on the side their pipe leaves.
    static func linkValvePoint(_ k: Int) -> SIMD3<Float> { ArchiveLayout.column(3) + SIMD3(k == 0 ? -1.5 : 1.5, 0.9, -0.1) }

    static let waterHeight: Float = 2.4, waterFloor: Float = 0.55
    private static func ground(_ scene: Scene, _ p: SIMD3<Float>) -> Float { scene.terrain.sampleHeight(x: p.x, z: p.z) }

    static func build(into scene: Scene, device: MTLDevice) {
        for i in 0..<count {
            let c = ArchiveLayout.column(i), y = ground(scene, c)
            var b = MeshBuilder()
            b.cylinder(radiusTop: 0.45, radiusBottom: 0.45, height: waterFloor + 0.4, segments: 16, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(0, -0.4, 0)))
            scene.add(columnName(i), mesh: b.build(device: device, label: "water column \(i)"), uniforms: ObjectUniforms(model: translation(SIMD3(c.x, y, c.z))))
            var w = MeshBuilder()
            w.cylinder(radiusTop: 0.3, radiusBottom: 0.3, height: 1, segments: 16, smooth: true, surface: Surface(color: SIMD3(0.10, 0.42, 0.55), roughness: 0.15, material: .standard))
            scene.add(waterName(i), mesh: w.build(device: device, label: "column water \(i)"))
        }
        for i in 0..<3 { addLever(scene, device: device, leverName(i), at: seaValvePoint(i)) }
        for k in 0..<2 { addLever(scene, device: device, linkName(k), at: linkValvePoint(k)) }
        for i in 0..<count { set(scene, i, level: 0.5, shut: false, agree: 0) }
        for k in 0..<2 { setLink(scene, k, open: false) }
    }
    private static func addLever(_ scene: Scene, device: MTLDevice, _ name: String, at p: SIMD3<Float>) {
        var m = MeshBuilder()
        m.box(size: SIMD3(0.5, 0.08, 0.08), surface: ArchiveProps.brass)
        scene.add(name, mesh: m.build(device: device, label: name))
    }
    private static func lever(_ scene: Scene, _ name: String, at p: SIMD3<Float>, open: Bool) {
        let y = p.y - ArchiveLayout.groundY(p.x, p.z) + ground(scene, p)
        scene.update(name) { $0.uniforms.model = translation(SIMD3(p.x, y, p.z)) * rotationY(open ? 0 : .pi / 2) }
    }

    /// Column i's water height (`level` 0...1), its sea valve's pose (`shut`; ignored for column 3) and the readout's glow (`agree` 0...1: how near the gate's line).
    static func set(_ scene: Scene, _ i: Int, level: Float, shut: Bool, agree: Float) {
        guard (0..<count).contains(i) else { return }
        let c = ArchiveLayout.column(i), l = min(max(level, 0), 1)
        let base = SIMD3(c.x, ground(scene, c) + waterFloor, c.z)
        scene.update(waterName(i)) { $0.uniforms.model = translation(base) * float4x4(diagonal: SIMD4(1, max(0.02, waterHeight * l), 1, 1)); $0.uniforms.emissive = SIMD4(0.2, 0.8, 1.0, 0.15 + 0.6 * min(max(agree, 0), 1)) }
        if i < 3 { lever(scene, leverName(i), at: seaValvePoint(i), open: !shut) }
    }
    static func setLink(_ scene: Scene, _ k: Int, open: Bool) {
        guard (0..<2).contains(k) else { return }
        lever(scene, linkName(k), at: linkValvePoint(k), open: open)
    }
}

extension ArchiveLayout {
    /// P03: column 0 teaching (the landing), 1 tide, 2 wind, 3 stone (on the north rim of its sluice room, aside from the line of sight to its gate).
    static func column(_ i: Int) -> SIMD3<Float> {
        let xz: [SIMD2<Float>] = [SIMD2(4.0, 89.0), SIMD2(sluiceSites[0].x + 2.6, sluiceSites[0].y - 14.5), SIMD2(sluiceSites[1].x - 2.6, sluiceSites[1].y - 14.5), SIMD2(sluiceSites[2].x - 2.6, sluiceSites[2].y - 14.5)]
        let p = xz[min(max(i, 0), 3)]
        return point(p.x, p.y)
    }
}
