import Metal
import simd

/// F11 A4 (#118, #128, #137, "the wall flickers", "the crosses flicker"): no two faces of the named props lie in one plane facing the same way. Where they do, the depth test picks a winner pixel by pixel and
/// the pick changes as the camera moves (z-fighting): grey dressed stone against brick in a doorway, one bar of a cross against the other.
enum Coplanar {
    struct Tri { var p: [SIMD3<Float>]; var n: SIMD3<Float>; var item: String }

    static func triangles(_ item: DrawItem) -> [Tri] {
        let mesh = item.mesh
        let vn = mesh.vertexBuffer.length / MemoryLayout<Vertex>.stride
        let verts = mesh.vertexBuffer.contents().bindMemory(to: Vertex.self, capacity: vn)
        let idx = mesh.indexBuffer.contents().bindMemory(to: UInt32.self, capacity: mesh.indexCount)
        func world(_ i: UInt32) -> SIMD3<Float> { let p = verts[Int(i)].position, w = item.uniforms.model * SIMD4(p.x, p.y, p.z, 1); return SIMD3(w.x, w.y, w.z) }
        return stride(from: 0, to: mesh.indexCount, by: 3).compactMap { t in
            let p = [world(idx[t]), world(idx[t + 1]), world(idx[t + 2])], c = simd_cross(p[1] - p[0], p[2] - p[0])
            guard simd_length(c) > 1e-5 else { return nil }
            return Tri(p: p, n: simd_normalize(c), item: item.name)
        }
    }

    /// The area (m2) that two coplanar triangles share: `b` clipped by `a`'s three edges, in a's plane.
    static func overlap(_ a: Tri, _ b: Tri) -> Float {
        var poly = b.p
        for i in 0..<3 {
            let o = a.p[i], edge = a.p[(i + 1) % 3] - o, inward = simd_normalize(simd_cross(a.n, edge))
            var next: [SIMD3<Float>] = []
            for j in 0..<poly.count {
                let u = poly[j], v = poly[(j + 1) % poly.count], du = simd_dot(u - o, inward) - 0.002, dv = simd_dot(v - o, inward) - 0.002          // 2 mm in: a shared edge is not an overlap
                if du >= 0 { next.append(u) }
                if (du >= 0) != (dv >= 0) { next.append(u + (v - u) * (du / (du - dv))) }
            }
            poly = next
            if poly.count < 3 { return 0 }
        }
        var sum = SIMD3<Float>.zero
        for j in 1..<(poly.count - 1) { sum += simd_cross(poly[j] - poly[0], poly[j + 1] - poly[0]) }
        return simd_length(sum) / 2
    }

    /// The total area (m2) where two of these items' faces share a plane, and one point where they do.
    static func fighting(_ items: [DrawItem]) -> (area: Float, at: SIMD3<Float>?, pairs: Int) {
        let tris = items.flatMap(triangles)
        var area: Float = 0, at: SIMD3<Float>?, pairs = 0, worst: Float = 0
        for i in tris.indices {
            let a = tris[i]
            for j in (i + 1)..<max(tris.count, i + 1) {
                let b = tris[j]
                if simd_dot(a.n, b.n) < 0.9995 || abs(simd_dot(b.p[0] - a.p[0], a.n)) > 0.002 { continue }
                let s = overlap(a, b)
                if s < 0.0004 { continue }
                area += s; pairs += 1
                if s > worst { worst = s; at = (b.p[0] + b.p[1] + b.p[2]) / 3 }
            }
        }
        return (area, at, pairs)
    }
}

extension SelfTestRunner {
    func runCoplanar(device: MTLDevice) {
        guard name == "all" || name == "coplanar" else { return }
        let scene = TideArchive.build(device: device)
        for (what, names) in [("the ledger room and its door", [LedgerRoom.roomName, LedgerRoom.doorName]), ("the dome's round windows", [DomeWindows.bezelsName] + (0..<DomeWindows.count).map { DomeWindows.name($0) })] {
            let items = scene.items.filter { names.contains($0.name) }
            let f = Coplanar.fighting(items)
            check(items.count == names.count && f.pairs == 0, "coplanar: \(what): no two faces share a plane (\(f.pairs) pairs, \(String(format: "%.3f", f.area)) m2\(f.at.map { String(format: ", e.g. at %.2f, %.2f, %.2f", $0.x, $0.y, $0.z) } ?? ""))")
        }
    }
}
