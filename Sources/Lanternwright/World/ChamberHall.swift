import Foundation
import Metal
import simd

/// F14.6 (#168, #170): the roofless chamber behind the dome holds the lens to the Two Lamps. Its oak door is shut until the Chain Lamp's light has come over the wall and onto the lens; then it sinks, as the dome's do.
enum ChamberHall {
    static let doorName = "ta_chamber_door", ringName = "ta_new_lens_ring", coreName = "ta_new_lens_core", standName = "ta_new_lens_stand"
    static let doorDrop: Float = 3.5, doorHeight: Float = 3.1, doorHalf: Float = 1.42
    /// In the doorway, between the jambs.
    static var doorZ: Float { (ArchiveProps.chamberRadius - 0.45) * sin(75 * Float.pi / 180) }
    /// At the back, so that the light from the dome's crown comes in over the lintel, and high enough to be seen from beside the Chain Lamp through both doorways.
    static let lensCentre = ArchiveLayout.prismChamber + SIMD3(0, 1.45, -3)
    static let tint = SIMD3<Float>(1.0, 0.80, 0.50)
    /// Where a player who comes back through the lens stands: in front of it, facing it.
    static let arrival = ArchiveLayout.prismChamber + SIMD3(0, 0, 0.3)
    /// Outside its door: where a save made inside, from when the chamber had no door, is taken while the door is shut.
    static let doorstep = ArchiveLayout.prismChamber + SIMD3(0, 0, 9.5)
    static func holds(_ p: SIMD3<Float>) -> Bool { simd_length(SIMD2(p.x - ArchiveLayout.prismChamber.x, p.z - ArchiveLayout.prismChamber.z)) < ArchiveProps.chamberRadius + 0.4 }

    static func add(_ scene: Scene, device: MTLDevice) {
        let c = ArchiveLayout.prismChamber
        var d = MeshBuilder()
        d.box(size: SIMD3(2 * doorHalf, doorHeight + 0.3, 0.2), surface: ArchiveProps.oak, transform: translation(SIMD3(0, (doorHeight - 0.3) / 2, 0)))
        for h: Float in [0.5, 1.5, 2.5] { d.box(size: SIMD3(2 * doorHalf - 0.02, 0.1, 0.24), surface: ArchiveProps.iron, transform: translation(SIMD3(0, h, 0))) }
        d.torus(major: 0.14, minor: 0.022, segments: 14, sides: 5, surface: ArchiveProps.brass, transform: translation(SIMD3(0.8, 1.2, 0.13)) * rotationX(.pi / 2))
        scene.add(doorName, mesh: d.build(device: device, label: "chamber door"), uniforms: ObjectUniforms(model: doorModel(open: 0)))
        scene.colliders.cylinders += doorColliders
        LensLook.add(to: scene, device: device, ringName: ringName, coreName: coreName, model: translation(lensCentre), tint: tint)
        let foot = scene.terrain.sampleHeight(x: lensCentre.x, z: lensCentre.z), top = lensCentre.y - LensLook.ringMajor - LensLook.ringMinor
        var s = MeshBuilder()
        s.chamferBox(size: SIMD3(1.3, top - foot + 0.45, 0.6), chamfer: 0.05, surface: ArchiveProps.slateLight, transform: translation(SIMD3(lensCentre.x, (top + 0.05 + foot - 0.4) / 2, lensCentre.z)))
        scene.add(standName, mesh: s.build(device: device, label: "new lens stand"), uniforms: ObjectUniforms(model: matrix_identity_float4x4))
        for x: Float in [-0.35, 0.35] { scene.colliders.addCylinder(center: SIMD2(lensCentre.x + x, lensCentre.z), radius: 0.35, minY: c.y - 1, maxY: c.y + 3) }
        setLens(scene, lit: 0, time: 0)
    }
    static var doorColliders: [CylinderCollider] {
        let c = ArchiveLayout.prismChamber
        return [Float(-1), -0.5, 0, 0.5, 1].map { CylinderCollider(center: SIMD2(c.x + $0, c.z + doorZ), radius: 0.5, minY: c.y - 2, maxY: c.y + 8) }
    }
    static func doorModel(open: Float) -> float4x4 { translation(ArchiveLayout.prismChamber + SIMD3(0, -min(max(open, 0), 1) * doorDrop, doorZ)) }
    static func setDoor(_ scene: Scene, open: Float) {
        let st = scene.archive, shut = open < 0.5
        scene.update(doorName) { $0.uniforms.model = doorModel(open: open) }
        guard shut != st.chamberBlocking else { return }
        let door = doorColliders
        if shut { scene.colliders.cylinders += door } else { scene.colliders.cylinders.removeAll { c in door.contains { $0.center == c.center && $0.radius == c.radius } } }
        st.chamberBlocking = shut
    }
    /// 0 dull ... 1 lit, breathing.
    static func setLens(_ scene: Scene, lit: Float, time: Float) {
        let breath = 1 + 0.08 * sin(time * 1.4)
        scene.update(ringName) { $0.uniforms.emissive.w = LensLook.ringLit * lit * breath }
        scene.update(coreName) { $0.hidden = lit <= 0; $0.uniforms.emissive.w = LensLook.discLit * lit * breath }
    }
}
