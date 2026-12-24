import simd

extension SelfTestRunner {
    /// F12.15 (#159): every Archive page sheet lies ON what is drawn under it, not under it. `Scene.groundHeight` knows the terrain, walkables and platforms but not the slabs that are only meshes (the gallery
    /// court's floor), so this measures against the triangles the renderer draws: a vertical line through each vertex of the sheet meets every visible solid surface there.
    /// `buried` is how far the highest surface within `reach` above a vertex stands over it (a roof or a dome far overhead is not a floor); `gap` is the smallest height of the sheet over the surface under it.
    static func pageAgainstDrawnFloor(_ scene: Scene, sheet: String, reach: Float = 0.6) -> (buried: Float, over: String, gap: Float)? {
        guard let page = scene.items.first(where: { $0.name == sheet }) else { return nil }
        func world(_ m: float4x4, _ v: SIMD4<Float>) -> SIMD3<Float> { let w = m * SIMD4(v.x, v.y, v.z, 1); return SIMD3(w.x, w.y, w.z) }
        func vertices(_ mesh: Mesh) -> UnsafeMutablePointer<Vertex> { mesh.vertexBuffer.contents().bindMemory(to: Vertex.self, capacity: mesh.vertexBuffer.length / MemoryLayout<Vertex>.stride) }
        let count = page.mesh.vertexBuffer.length / MemoryLayout<Vertex>.stride
        let points = (0..<count).map { world(page.uniforms.model, vertices(page.mesh)[$0].position) }
        var lo = SIMD2<Float>(repeating: .infinity), hi = -lo
        for p in points { lo = simd_min(lo, SIMD2(p.x, p.z)); hi = simd_max(hi, SIMD2(p.x, p.z)) }
        var near: [(a: SIMD3<Float>, b: SIMD3<Float>, c: SIMD3<Float>, item: String)] = []
        for item in scene.items where !item.hidden && !item.refractive && !item.lightOnly && item.name != sheet && !item.name.hasPrefix("ti_page_") {
            let box = item.worldBounds
            if box.min.x > hi.x || box.max.x < lo.x || box.min.z > hi.y || box.max.z < lo.y { continue }
            let v = vertices(item.mesh), idx = item.mesh.indexBuffer.contents().bindMemory(to: UInt32.self, capacity: item.mesh.indexCount)
            for t in stride(from: 0, to: item.mesh.indexCount, by: 3) {
                let a = world(item.uniforms.model, v[Int(idx[t])].position), b = world(item.uniforms.model, v[Int(idx[t + 1])].position), c = world(item.uniforms.model, v[Int(idx[t + 2])].position)
                if min(a.x, b.x, c.x) > hi.x || max(a.x, b.x, c.x) < lo.x || min(a.z, b.z, c.z) > hi.y || max(a.z, b.z, c.z) < lo.y { continue }
                near.append((a, b, c, item.name))
            }
        }
        var buried: Float = 0, over = "", gap: Float = .infinity
        for p in points {
            var top: Float = -.infinity, name = ""
            for t in near {
                let e1 = SIMD2(t.b.x - t.a.x, t.b.z - t.a.z), e2 = SIMD2(t.c.x - t.a.x, t.c.z - t.a.z), q = SIMD2(p.x - t.a.x, p.z - t.a.z)
                let det = e1.x * e2.y - e1.y * e2.x
                if abs(det) < 1e-9 { continue }                                            // a wall seen edge on
                let u = (q.x * e2.y - q.y * e2.x) / det, w = (e1.x * q.y - e1.y * q.x) / det
                if u < -1e-4 || w < -1e-4 || u + w > 1.0001 { continue }
                let y = t.a.y + u * (t.b.y - t.a.y) + w * (t.c.y - t.a.y)
                if y <= p.y + reach && y > top { top = y; name = t.item }
            }
            if top - p.y > buried { buried = top - p.y; over = name }
            gap = min(gap, p.y - top)
        }
        return (buried, over, gap)
    }

    /// The first shadow-casting thing between a sheet and the Archive's sun (nil: the whole sheet is in sunlight). A sheet in shade can lie on its floor and still not be seen.
    static func pageShader(_ scene: Scene, sheet: String) -> String? {
        guard let page = scene.items.first(where: { $0.name == sheet }) else { return nil }
        let w = WorldParams.make(.tideArchive, options: LaunchOptions())
        let sun = Renderer.sunDirection(elevationDeg: w.sunElevation, azimuthDeg: w.sunAzimuth)
        func world(_ m: float4x4, _ v: SIMD4<Float>) -> SIMD3<Float> { let q = m * SIMD4(v.x, v.y, v.z, 1); return SIMD3(q.x, q.y, q.z) }
        func vertices(_ mesh: Mesh) -> UnsafeMutablePointer<Vertex> { mesh.vertexBuffer.contents().bindMemory(to: Vertex.self, capacity: mesh.vertexBuffer.length / MemoryLayout<Vertex>.stride) }
        let count = page.mesh.vertexBuffer.length / MemoryLayout<Vertex>.stride
        let points = (0..<count).map { world(page.uniforms.model, vertices(page.mesh)[$0].position) + SIMD3(0, 0.01, 0) }
        for item in scene.items where !item.hidden && item.castsShadow && !item.name.hasPrefix("ti_page_") {
            let box = item.worldBounds
            // A slab test of the item's box against the ray from the sheet's middle, widened by the sheet's size, before its triangles are walked.
            let o = points[points.count / 2], inv = SIMD3<Float>(repeating: 1) / sun
            let t0 = (box.min - 0.3 - o) * inv, t1 = (box.max + 0.3 - o) * inv
            if simd_reduce_min(simd_max(t0, t1)) < max(0, simd_reduce_max(simd_min(t0, t1))) { continue }
            let v = vertices(item.mesh), idx = item.mesh.indexBuffer.contents().bindMemory(to: UInt32.self, capacity: item.mesh.indexCount)
            for t in stride(from: 0, to: item.mesh.indexCount, by: 3) {
                let a = world(item.uniforms.model, v[Int(idx[t])].position)
                let e1 = world(item.uniforms.model, v[Int(idx[t + 1])].position) - a, e2 = world(item.uniforms.model, v[Int(idx[t + 2])].position) - a
                let h = simd_cross(sun, e2), det = simd_dot(e1, h)
                if abs(det) < 1e-9 { continue }
                for p in points {
                    let s = p - a, u = simd_dot(s, h) / det
                    if u < 0 || u > 1 { continue }
                    let q = simd_cross(s, e1), k = simd_dot(sun, q) / det
                    if k < 0 || u + k > 1 { continue }
                    if simd_dot(e2, q) / det > 0.02 { return item.name }
                }
            }
        }
        return nil
    }

    func checkPageFloors(_ scene: Scene) {
        let shader = Self.pageShader(scene, sheet: ArchiveStory.pageName(14))
        check(shader == nil, "archivestory: page 14's sheet, beside the chain map, lies in the sun\(shader.map { " (shaded by \($0))" } ?? "")")
        for n in StoryPages.archiveIDs {
            guard let r = Self.pageAgainstDrawnFloor(scene, sheet: ArchiveStory.pageName(n)) else { check(false, "archivestory: page \(n) has a sheet"); continue }
            let detail = r.buried > 0.001 ? "\(String(format: "%.0f", r.buried * 1000)) mm under \(r.over)" : "\(String(format: "%.1f", r.gap * 1000)) mm over it"
            check(r.buried <= 0.001 && r.gap <= 0.02, "archivestory: page \(n)'s sheet lies on the drawn floor, not under it and not above it (\(detail))")
        }
    }
}
