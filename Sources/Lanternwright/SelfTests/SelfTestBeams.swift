import Metal
import simd

/// F11 A6 (#139, "the light appears to come directly through the stone"): no beam of light runs into, out of or through anything solid. Every beam item's axis is cast against the scene's solid triangles.
enum BeamCast {
    /// The two ends of a bar-shaped item: its mesh's long axis, in world space.
    static func ends(_ item: DrawItem) -> (SIMD3<Float>, SIMD3<Float>) {
        let lo = item.mesh.boundsMin, hi = item.mesh.boundsMax, ext = hi - lo, mid = (lo + hi) / 2
        var a = mid, b = mid
        if ext.y >= ext.x && ext.y >= ext.z { a.y = lo.y; b.y = hi.y } else if ext.x >= ext.z { a.x = lo.x; b.x = hi.x } else { a.z = lo.z; b.z = hi.z }
        let wa = item.uniforms.model * SIMD4(a, 1), wb = item.uniforms.model * SIMD4(b, 1)
        return (SIMD3(wa.x, wa.y, wa.z), SIMD3(wb.x, wb.y, wb.z))
    }

    /// The first solid thing the segment a...b crosses, `trim` m in from each end.
    static func blocker(_ a: SIMD3<Float>, _ b: SIMD3<Float>, trim: Float, solids: [(name: String, lo: SIMD3<Float>, hi: SIMD3<Float>, tris: [Coplanar.Tri])]) -> (String, SIMD3<Float>)? {
        let len = simd_length(b - a), dir = (b - a) / max(len, 1e-5)
        guard len > 2 * trim else { return nil }
        let lo = simd_min(a, b), hi = simd_max(a, b)
        for s in solids where s.lo.x <= hi.x && s.hi.x >= lo.x && s.lo.y <= hi.y && s.hi.y >= lo.y && s.lo.z <= hi.z && s.hi.z >= lo.z {
            for t in s.tris {
                let e1 = t.p[1] - t.p[0], e2 = t.p[2] - t.p[0], q = simd_cross(dir, e2), det = simd_dot(e1, q)
                if abs(det) < 1e-8 { continue }
                let o = a - t.p[0], u = simd_dot(o, q) / det, r = simd_cross(o, e1), v = simd_dot(dir, r) / det, d = simd_dot(e2, r) / det
                if u >= 0 && v >= 0 && u + v <= 1 && d > trim && d < len - trim { return (s.name, a + dir * d) }
            }
        }
        return nil
    }
}

extension SelfTestRunner {
    func runBeams(device: MTLDevice) {
        guard name == "all" || name == "beams" else { return }
        let worlds: [(String, Scene)] = [("Varrow", Scene.makeWorld(device: device)), ("Glass Wood", GlassWood.build(device: device)), ("Archive", TideArchive.build(device: device))]
        for (world, scene) in worlds {
            if world == "Archive" {          // and the chamber's beams reach the wall: the incoming one starts on it, the three components end on it
                let c = ArchiveLayout.prismChamber
                let radii = ["ta_beam_in", ArchiveProps.beamOutName(0), ArchiveProps.beamOutName(1), ArchiveProps.beamOutName(2)].compactMap { n -> Float? in
                    guard let item = scene.items.first(where: { $0.name == n }) else { return nil }
                    let (a, b) = BeamCast.ends(item), far = simd_length(SIMD2(a.x - c.x, a.z - c.z)) > simd_length(SIMD2(b.x - c.x, b.z - c.z)) ? a : b
                    return simd_length(SIMD2(far.x - c.x, far.z - c.z))
                }
                check(radii.count == 4 && radii.allSatisfy { ArchiveProps.chamberFace - $0 >= 0 && ArchiveProps.chamberFace - $0 < 0.15 }, "beams: the prism chamber's four beams each reach the wall's face without entering it (\(radii.map { String(format: "%.2f", ArchiveProps.chamberFace - $0) }.joined(separator: ", ")) m short)")
            }
            let isBeam = { (n: String) in n.contains("beam") && !n.hasPrefix("ta_column_spot") }
            let solids = scene.items.filter { !$0.hidden && !$0.lightOnly && !$0.refractive && $0.uniforms.emissive.w < 0.5 && !isBeam($0.name) }.map { item -> (name: String, lo: SIMD3<Float>, hi: SIMD3<Float>, tris: [Coplanar.Tri]) in
                let w = item.worldBounds
                return (item.name, w.min, w.max, Coplanar.triangles(item))
            }
            let beams = scene.items.filter { isBeam($0.name) }
            var bad: [String] = []
            // The column shafts land on their floats' mirrors and the white beam leaves its slit: a beam's own end is not something in its way.
            let others = solids.filter { !$0.name.hasPrefix("ta_column_float") && $0.name != ArchiveProps.slitName }
            for beam in beams {
                let (a, b) = BeamCast.ends(beam)
                if simd_length(b - a) < 0.3 { continue }
                if let (what, at) = BeamCast.blocker(a, b, trim: 0.004, solids: beam.name.hasPrefix("ta_") ? others : solids) { bad.append("\(beam.name) meets \(what) at \(String(format: "%.1f, %.1f, %.1f", at.x, at.y, at.z))") }
            }
            check(bad.isEmpty, "beams: \(world): none of the \(beams.count) beams runs into or through anything solid (\(bad.joined(separator: "; ")))")
        }
    }
}
