import Metal
import simd

/// F11 A3 (#133, #135, "a pedestal appears to float"): every placed prop in all three worlds meets the ground.
///
/// Each mesh is split into its connected parts (triangles that share a vertex position). A part is SUPPORTED if its underside reaches the built terrain somewhere under its footprint,
/// or if its box touches the box of a supported part (of the same or another item): a lamp head on its post, a note on a door. What is left over hangs in the air.
enum Support {
    struct Part { var item: String; var lo: SIMD3<Float>; var hi: SIMD3<Float>; var supported = false }

    static let groundSlack: Float = 0.12, touchSlack: Float = 0.06

    static func parts(of item: DrawItem) -> [Part] {
        let mesh = item.mesh
        let vn = mesh.vertexBuffer.length / MemoryLayout<Vertex>.stride
        let verts = mesh.vertexBuffer.contents().bindMemory(to: Vertex.self, capacity: vn)
        let idx = mesh.indexBuffer.contents().bindMemory(to: UInt32.self, capacity: mesh.indexCount)
        var parent = Array(0..<vn)
        func find(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        func join(_ a: Int, _ b: Int) { parent[find(a)] = find(b) }
        var welded: [SIMD3<Int32>: Int] = [:]
        for i in 0..<vn {
            let p = verts[i].position
            let key = SIMD3<Int32>(Int32((p.x * 500).rounded()), Int32((p.y * 500).rounded()), Int32((p.z * 500).rounded()))
            if let j = welded[key] { join(i, j) } else { welded[key] = i }
        }
        for t in stride(from: 0, to: mesh.indexCount, by: 3) { join(Int(idx[t]), Int(idx[t + 1])); join(Int(idx[t]), Int(idx[t + 2])) }
        var boxes: [Int: Part] = [:]
        for t in 0..<mesh.indexCount {
            let i = Int(idx[t]), r = find(i), p = verts[i].position
            let w4 = item.uniforms.model * SIMD4(p.x, p.y, p.z, 1), w = SIMD3(w4.x, w4.y, w4.z)
            if boxes[r] == nil { boxes[r] = Part(item: item.name, lo: w, hi: w) }
            else { boxes[r]!.lo = simd_min(boxes[r]!.lo, w); boxes[r]!.hi = simd_max(boxes[r]!.hi, w) }
        }
        return Array(boxes.values)
    }

    /// The parts of the scene's items (those `include` accepts) that nothing holds up.
    static func floating(_ scene: Scene, include: (DrawItem) -> Bool) -> [Part] {
        var all: [Part] = []
        for item in scene.items where include(item) && !item.name.hasPrefix("terrain") { all += parts(of: item) }
        let terrain = scene.terrain!
        var queue: [Int] = []
        for i in all.indices {
            let a = all[i].lo, b = all[i].hi
            var top: Float = -.infinity
            for fx: Float in [0, 0.25, 0.5, 0.75, 1] { for fz: Float in [0, 0.25, 0.5, 0.75, 1] { top = max(top, terrain.sampleHeight(x: a.x + (b.x - a.x) * fx, z: a.z + (b.z - a.z) * fz)) } }
            if a.y <= top + groundSlack { all[i].supported = true; queue.append(i) }
        }
        let cell: Float = 3
        var grid: [SIMD2<Int32>: [Int]] = [:]
        func cells(_ p: Part) -> [SIMD2<Int32>] {
            let x0 = Int32(((p.lo.x - touchSlack) / cell).rounded(.down)), x1 = Int32(((p.hi.x + touchSlack) / cell).rounded(.down))
            let z0 = Int32(((p.lo.z - touchSlack) / cell).rounded(.down)), z1 = Int32(((p.hi.z + touchSlack) / cell).rounded(.down))
            return (x0...x1).flatMap { x in (z0...z1).map { SIMD2(x, $0) } }
        }
        for i in all.indices where !all[i].supported { for c in cells(all[i]) { grid[c, default: []].append(i) } }
        while let s = queue.popLast() {
            let lo = all[s].lo - SIMD3(repeating: touchSlack), hi = all[s].hi + SIMD3(repeating: touchSlack)
            for c in cells(all[s]) {
                for j in grid[c] ?? [] where !all[j].supported {
                    if all[j].lo.x <= hi.x && all[j].hi.x >= lo.x && all[j].lo.y <= hi.y && all[j].hi.y >= lo.y && all[j].lo.z <= hi.z && all[j].hi.z >= lo.z {
                        all[j].supported = true; queue.append(j)
                    }
                }
            }
        }
        return all.filter { !$0.supported }
    }
}

extension SelfTestRunner {
    func runGrounded(device: MTLDevice) {
        guard name == "all" || name == "grounded" else { return }
        let worlds: [(String, Scene)] = [("Varrow", Scene.makeWorld(device: device)), ("Glass Wood", GlassWood.build(device: device)), ("Archive", TideArchive.build(device: device))]
        for (world, scene) in worlds {
            // What is meant to hang: the gulls, the buoys (on the water), the cut stones over Varrow's resonance stones and over the court's pedestals. And the bay fittings and pipe
            // pipes and answer lines of the old sluice rooms, which P03 retired (F11 A1: hidden once `ArchiveRetired.live`, B6).
            let hangs = ["bird_", "buoy", "cap_", "gw_crystal_"] + ["ta_bay_", "ta_pipe_", "ta_sluice_line_"]
            let loose = Support.floating(scene) { it in !it.hidden && !it.lightOnly && !it.refractive && it.uniforms.emissive.w < 3 && !hangs.contains { it.name.hasPrefix($0) } }
            var byItem: [String: (n: Int, gap: Float, at: SIMD3<Float>)] = [:]
            for p in loose {
                let c = (p.lo + p.hi) / 2, gap = p.lo.y - scene.terrain!.sampleHeight(x: c.x, z: c.z)
                if let old = byItem[p.item] { byItem[p.item] = gap < old.gap ? (old.n + 1, gap, c) : (old.n + 1, old.gap, old.at) } else { byItem[p.item] = (1, gap, c) }
            }
            let list = byItem.sorted { $0.key < $1.key }.map { "\($0.key) x\($0.value.n) lowest \(String(format: "%.2f", $0.value.gap)) m at (\(String(format: "%.1f, %.1f, %.1f", $0.value.at.x, $0.value.at.y, $0.value.at.z)))" }
            check(list.isEmpty, "grounded: \(world): every visible solid part rests on the ground or on something that does (floating: \(list.joined(separator: "; ")))")
        }
    }
}
