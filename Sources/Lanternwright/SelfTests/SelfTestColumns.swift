import Metal
import simd

/// P03 (A1): the water columns' places and readouts. Everything a player must work (the columns and their valves) is on dry ground at every tide, each gate can be seen from its column, the old devices are gone from
/// the world, and the readouts say what the plan says: the water's height follows the level, a shut valve's lever lies across its pipe, the light lands on the carved line exactly at the target, and the column's note
/// agrees with its gate's there.
extension SelfTestRunner {
    func runColumns(device: MTLDevice) {
        guard name == "all" || name == "columns" else { return }
        let sc = Scene.make(.tideArchive, device: device)
        let T = WaterColumns.targets
        check(T == [0, 0.90, 0.20, 0.45], "columns: the targets are the plan's: tide high 0.90, wind low 0.20, stone 0.45")
        // Dry at the highest tide, standing place included.
        let spots = (0..<4).map { ("column \($0)", ArchiveLayout.column($0)) } + (0..<3).map { ("sea valve \($0)", WaterColumns.seaValvePoint($0)) } + (0..<2).map { ("link valve \($0)", WaterColumns.linkValvePoint($0)) }
        var low = (name: "", y: Float.infinity)
        for (n, p) in spots { for k in 0..<9 {
            let a = Float(k) * .pi / 4, r: Float = k == 8 ? 0 : 1.5
            let y = sc.terrain.sampleHeight(x: p.x + cos(a) * r, z: p.z + sin(a) * r)
            if y < low.y { low = (n, y) }
        } }
        check(low.y > Tide.highSea + 0.2, "columns: every column and valve stands on ground at least 0.2 m above the highest tide within 1.5 m (lowest: \(low.name) at \(String(format: "%.2f", low.y)) m, high sea \(Tide.highSea) m)")
        // Each gate is in sight from where its column is worked (2 m north of it), over the rim: the carving's foot, its line and its top.
        for i in 1...3 {
            let c = ArchiveLayout.column(i), eye = SIMD3(c.x, sc.terrain.sampleHeight(x: c.x, z: c.z - 2) + Player.eyeHeight, c.z - 2)
            let seen = [0, T[i], 1].filter { Vantage.clear(sc.terrain, from: eye, to: WaterColumns.spotPoint(i, level: $0), margin: 0.05) }.count
            check(seen == 3, "columns: gate \(i)'s carving (foot, water line, top) is in sight from 2 m behind column \(i) (\(seen) of 3)")
        }
        // Readouts.
        func item(_ n: String) -> DrawItem { sc.items.first { $0.name == n }! }
        var readoutOK = true
        for i in 0..<4 {
            WaterColumns.set(sc, i, level: 0.2, shut: false, agree: 0); let h0 = item(WaterColumns.waterName(i)).uniforms.model.columns.1.y, f0 = item(WaterColumns.floatName(i)).uniforms.model.columns.3.y
            WaterColumns.set(sc, i, level: 0.9, shut: true, agree: 1); let h1 = item(WaterColumns.waterName(i)).uniforms.model.columns.1.y, f1 = item(WaterColumns.floatName(i)).uniforms.model.columns.3.y
            if !(abs((h1 - h0) - 0.7 * WaterColumns.waterHeight) < 1e-3 && abs((f1 - f0) - 0.7 * WaterColumns.waterHeight) < 1e-3) { readoutOK = false }
        }
        check(readoutOK, "columns: the water and its float rise by the level's share of \(WaterColumns.waterHeight) m in all four columns")
        func along(_ n: String) -> SIMD3<Float> { let c = item(n).uniforms.model.columns.0; return simd_normalize(SIMD3(c.x, c.y, c.z)) }
        WaterColumns.set(sc, 1, level: 0.5, shut: false, agree: 0); let open = along(WaterColumns.leverName(1))
        WaterColumns.set(sc, 1, level: 0.5, shut: true, agree: 0); let shut = along(WaterColumns.leverName(1))
        WaterColumns.setLink(sc, 0, open: false); let lshut = along(WaterColumns.linkName(0))
        WaterColumns.setLink(sc, 0, open: true); let lopen = along(WaterColumns.linkName(0))
        check(abs(open.x) > 0.99 && abs(shut.z) > 0.99 && abs(lopen.x) > 0.99 && abs(lshut.z) > 0.99, "columns: a lever lies along its pipe when open and across it when shut (sea and link valves)")
        var onLine = true
        for i in 1...3 {
            WaterColumns.set(sc, i, level: T[i], shut: true, agree: 1)
            let spot = item(WaterColumns.spotName(i)).uniforms.model.columns.3.y
            let line = ArchiveLayout.sluices[i - 1].y + WaterColumns.carveFoot + WaterColumns.carveHeight * T[i]
            if abs(spot - line) > 1e-3 || abs(WaterColumns.hz(i, level: T[i]) - ToneTable.stoneHz[i - 1]) > 0.01 { onLine = false }
        }
        check(onLine, "columns: at each target the ring of light sits on the carved line and the column's note is the gate's reed")
        // F11 C3: moving water is seen to move, still water is not.
        func rings() -> [DrawItem] { (0..<WaterColumns.flowRings).map { item(WaterColumns.flowName(1, $0)) }.filter { !$0.hidden } }
        WaterColumns.set(sc, 1, level: 0.6, shut: true, agree: 0); WaterColumns.set(sc, 1, level: 0.6, shut: true, agree: 0); let still = rings().count
        WaterColumns.set(sc, 1, level: 0.606, shut: true, agree: 0); let first = rings().map { $0.uniforms.model.columns.3.y }
        WaterColumns.set(sc, 1, level: 0.612, shut: true, agree: 0); let next = rings().map { $0.uniforms.model.columns.3.y }
        WaterColumns.set(sc, 1, level: 0.612, shut: true, agree: 0)
        check(still == 0 && first.count >= 3 && next.count >= 3 && zip(first, next).contains { $1 > $0 } && rings().isEmpty, "columns: rings travel up a filling column (\(first.count) seen) and vanish when the water is still")
        WaterColumns.set(sc, 1, level: 0.612, shut: false, agree: 0); WaterColumns.set(sc, 1, level: 0.61205, shut: false, agree: 0)
        check(rings().count >= 3, "columns: rings also show on the tide's slowest visible creep (5e-5 of the range in one tick), \(rings().count) seen")
        // F11 C2: off the notch is brass, with the light in it it is green, and it stays green once its gate is open whatever the water does.
        var shows = true
        for i in 1...3 {
            func glow(_ level: Float, holds: Bool = true) -> SIMD4<Float> { WaterColumns.set(sc, i, level: level, shut: true, agree: 0, holds: holds); return item(WaterColumns.notchName(i)).uniforms.emissive }
            let off = glow(T[i] + WaterColumns.tolerance + 0.02), on = glow(T[i] + WaterColumns.tolerance - 0.01)
            sc.update(ArchiveProps.gateName(i - 1)) { $0.uniforms.emissive = SIMD4(1, 1, 1, 1) }
            let latched = glow(T[i] + 0.3)
            sc.update(ArchiveProps.gateName(i - 1)) { $0.uniforms.emissive = .zero }
            if glow(T[i], holds: false) != off || off.y > 0.8 || on.y < 0.99 || on.w < 3 * off.w || latched != on || glow(T[i] + 0.3) != off { shows = false }
        }
        check(shows, "columns: a gate's notch turns green and bright when the light is in it, stays so once the gate has opened, and is dull brass otherwise (also on the line while the water still follows the sea)")
        // F11 C4: nothing crowds a column (a route lantern stood in front of column 3's pipework).
        let lamps = ArchiveProps.lanternSites(terrain: sc.terrain, solids: sc.colliders.cylinders)
        let nearest = lamps.flatMap { l in (0..<4).map { i in simd_length(l.centre - SIMD2(ArchiveLayout.column(i).x, ArchiveLayout.column(i).z)) } }.min() ?? 0
        check(!lamps.isEmpty && nearest >= ArchiveProps.lanternClear, "columns: no route lantern stands within \(ArchiveProps.lanternClear) m of a column (nearest \(String(format: "%.1f", nearest)) m of \(lamps.count))")
        // F11 C5 (#129, #130): standing AT a gate, on either side, the target is one look up away: nothing of the gate itself is between an eye 1.5 to 6 m off and the notch.
        var hidden: [String] = []
        for i in 1...3 {
            WaterColumns.set(sc, i, level: T[i], shut: true, agree: 1)
            let solids = [ArchiveProps.sluiceName(i - 1), ArchiveProps.gateName(i - 1), WaterColumns.plaqueName(i)].map { n -> (name: String, lo: SIMD3<Float>, hi: SIMD3<Float>, tris: [Coplanar.Tri]) in
                let it = item(n), w = it.worldBounds
                return (n, w.min, w.max, Coplanar.triangles(it))
            }
            let c = ArchiveLayout.sluices[i - 1]
            for side: Float in [-1, 1] {
                for d: Float in [1.5, 3, 6] {
                    let eye = SIMD3(c.x, sc.terrain.sampleHeight(x: c.x, z: c.z + side * d) + Player.eyeHeight, c.z + side * d)
                    let notch = c + SIMD3(-side * 0.19, WaterColumns.carveFoot + WaterColumns.carveHeight * T[i], WaterColumns.carveZ + side * (WaterColumns.boardHalf + 0.1))
                    if let (what, _) = BeamCast.blocker(eye, notch, trim: 0.01, solids: solids) { hidden.append("gate \(i) \(side > 0 ? "sea" : "column") side \(d) m: \(what)") }
                }
            }
        }
        check(hidden.isEmpty, "columns: from 1.5 to 6 m on either side of each gate the target notch is in sight (\(hidden.joined(separator: "; ")))")
        // F11 C6 (A10): both tableau lanterns (and the wall between them) stand outside the gallery court, whose water covered Oren's, on ground above the highest tide.
        let court = ArchiveTerrain.gallery
        let spotsOut = ArchiveLayout.tableauLantern + [ArchiveLayout.tableauWall + SIMD3(ArchiveLayout.tableauHalfWidth, 0, 0), ArchiveLayout.tableauWall - SIMD3(ArchiveLayout.tableauHalfWidth, 0, 0)]
        let wet = spotsOut.filter { p in let d = simd_abs(SIMD2(p.x, p.z) - court.centre); return (d.x < court.half.x + 1.5 && d.y < court.half.y + 1.5) || p.y < Tide.highSea + 0.2 }
        check(wet.isEmpty, "columns: both tableau lanterns and the wall's ends are outside the gallery court and dry at every water state (\(wet.map { String(format: "%.1f, %.1f, y %.2f", $0.x, $0.z, $0.y) }.joined(separator: "; ")))")
        // F11 C5: at 3 m, eyes level, the target and the light on it are both in an ordinary view (within 25 degrees of level), and the board sits inside the doorway.
        var unseen: [String] = []
        for i in 1...3 {
            let c = ArchiveLayout.sluices[i - 1], b = item(WaterColumns.plaqueName(i)).worldBounds
            WaterColumns.set(sc, i, level: T[i], shut: true, agree: 1)
            let y = item(WaterColumns.spotName(i)).uniforms.model.columns.3.y
            for side: Float in [-1, 1] {
                let eye = sc.terrain.sampleHeight(x: c.x, z: c.z + side * 3) + Player.eyeHeight
                if abs(atan2(y - eye, 3 - WaterColumns.boardHalf)) > 25 * .pi / 180 { unseen.append("gate \(i): \(String(format: "%.1f", y - eye)) m from eye height") }
            }
            if b.max.y > c.y + 3.37 || b.min.y < c.y || b.max.x - c.x > 1.1 || c.x - b.min.x > 1.1 { unseen.append("gate \(i): the board leaves the doorway") }
        }
        check(unseen.isEmpty, "columns: standing 3 m from any gate the target and the light are in view at eye level, on a board inside the doorway (\(unseen.joined(separator: "; ")))")
        // F11 C5: high tide floods the rooms, so each gate's target is also on its column's scale, always dry; and the opened door carries its notch clear above the spindle (top at 4.02 m).
        var drowned: [String] = []
        for i in 1...3 {
            let b = item(WaterColumns.columnNotchName(i)).worldBounds
            if b.min.y < Tide.highSea + 0.2 { drowned.append("column \(i) notch at \(b.min.y)") }
            let mid = item(WaterColumns.columnName(i)).uniforms.model.columns.3.y + WaterColumns.waterTop(level: T[i])
            if abs((b.min.y + b.max.y) / 2 - mid) > 0.005 { drowned.append("column \(i) notch off its level") }
            let lifted = item(WaterColumns.notchName(i)).mesh.boundsMin.y + ArchiveProps.gateLift
            if lifted < 4.05 { drowned.append("gate \(i) opened notch at \(lifted) m") }
        }
        check(drowned.isEmpty, "columns: each target is also on its column's scale above the highest tide, and an opened door shows its notch above the lintel and spindle (\(drowned.joined(separator: "; ")))")
        // F11 C1: one scale. The gate's notch is the tolerance window at the target's height on the column's own scale: the light is inside it exactly when the level would open the gate.
        var notchOK = WaterColumns.carveHeight == WaterColumns.waterHeight
        for i in 1...3 {
            let b = item(WaterColumns.notchName(i)).worldBounds, base = ArchiveLayout.sluices[i - 1].y + WaterColumns.carveFoot
            let half = WaterColumns.tolerance * WaterColumns.carveHeight, mid = base + WaterColumns.carveHeight * T[i]
            if abs((b.min.y + b.max.y) / 2 - mid) > 0.005 || abs((b.max.y - b.min.y) - (2 * half + 0.14)) > 0.005 { notchOK = false }
        }
        check(notchOK, "columns: each gate's notch is centred on its target and as tall inside as the tolerance, on the column's own scale (a tenth of the tide is \(String(format: "%.2f", WaterColumns.waterHeight / 10)) m on both)")
        let beat = { (i: Int, off: Float) in abs(WaterColumns.hz(i, level: T[i] + off) - ToneTable.stoneHz[i - 1]) }
        check((1...3).allSatisfy { beat($0, 0.02) < beat($0, 0.06) && beat($0, 0.06) < beat($0, 0.3) && WaterColumns.hz($0, level: 0.8) > WaterColumns.hz($0, level: 0.3) },
              "columns: the beat against the reed slows as the water nears the line, and higher water sings higher")
        check((0..<4).allSatisfy { i in let p = ArchiveLayout.column(i) + SIMD3(0, 0, -1.5); return WaterColumns.heard(at: p)?.column == i && WaterColumns.heard(at: p)!.gain > 0.99 } && WaterColumns.heard(at: ArchiveLayout.dome) == nil,
              "columns: standing at a column you hear that column, full; far off, none")
        // The pipes cross the quays' paths: away from their two ends, nothing of them stands higher than a boot steps over.
        var tallest: Float = 0
        for k in 0..<2 {
            let c = WaterColumns.pipeCourse(sc, k), ends = (c.first!, c.last!)
            for j in 0..<(c.count - 1) { for u: Float in [0, 0.25, 0.5, 0.75] {
                let q = c[j] + (c[j + 1] - c[j]) * u
                guard simd_length(SIMD2(q.x - ends.0.x, q.z - ends.0.z)) > 2.5, simd_length(SIMD2(q.x - ends.1.x, q.z - ends.1.z)) > 2.5 else { continue }
                tallest = max(tallest, q.y + WaterColumns.pipeRadius - sc.terrain.sampleHeight(x: q.x, z: q.z))
            } }
        }
        check(tallest < 0.25, "columns: the pipe runs are bedded flush: nowhere along them (past 2.5 m from their ends) does the brass stand more than \(String(format: "%.2f", tallest)) m above the ground (limit 0.25)")
        // Retired (P03 section 3): not drawn, and nothing of theirs blocks.
        sc.applyRetirement()
        let retired = ["ta_bay_", "ta_sluice_old", "ta_sluice_wheel", "ta_pipe_", "ta_orrery_", "ta_dome_window", "ta_tidemark_", "ta_tidegauge_", "ta_wade_lamp", "ta_sluice_line", "ta_sluice_lamp", "ti_prism_", "ta_prism", "ta_beam_in", "ta_vantage", "ta_ledger_key", "ti_find_", "ta_chamber_marks"]
        let drawn = sc.items.filter { it in !it.hidden && retired.contains { it.name.hasPrefix($0) } }.map(\.name)
        check(drawn.isEmpty, "columns: none of the retired devices is drawn (\(drawn.prefix(6)))")
        let ghosts = sc.archive.retiredColliders.filter { c in sc.colliders.cylinders.contains { $0.center == c.center && $0.radius == c.radius } }
        check(!sc.archive.retiredColliders.isEmpty && ghosts.isEmpty, "columns: none of their \(sc.archive.retiredColliders.count) colliders is left standing")
    }
}
