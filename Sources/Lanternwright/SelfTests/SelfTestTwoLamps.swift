import Foundation
import Metal
import simd

/// Self-tests: the Two Lamps world (F13).
extension SelfTestRunner {
    func runTwoLamps() {
        guard name == "all" || name == "twolamps" || name == "lamps-law" else { return }
        lampsLaw()
    }

    /// F13.1: the rule alone reproduces the plan's two tables (5.1, 5.2) for every setting, on both routes.
    private func lampsLaw() {
        func f2(_ v: Float) -> String { String(format: "%.2f", v) }
        let first = LampPan.Shape(lampX: 4, front: 60, north: 35.2, halfWidth: 14), fog = LampPan.Shape(lampX: 10, front: 14, north: -32, halfWidth: 22)
        let gate = SIMD2<Float>(0, 36), hull = SIMD2<Float>(0, -8), bell = SIMD2<Float>(0, -30)
        func pan(_ s: LampPan.Shape, _ a: Int, _ b: Int) -> LampPan { LampPan(shape: s, notch: [a, b], down: [true, true]) }

        check(first == LampsLayout.first && fog == LampsLayout.fog && gate == LampsLayout.gateFloat && hull == LampsLayout.hull && bell == LampsLayout.bell, "lamps: the plan's places, written out here, are the world's")

        // Table 5.1: the near lamp set back 0...8 m, the other fixed at the front; Oren's is the mirror image.
        let leap: [Float] = [1.00, 0.72, 0.02, 0.69, 1.00], ends: [Float] = [14, 6.8, 0.2, -6.2, -12.5]
        for side in 0..<2 {
            let sign: Float = side == 0 ? 1 : -1
            var ok = true, seen: [String] = []
            for k in 0..<5 {
                let p = pan(first, side == 0 ? k : 0, side == 0 ? 0 : k), s = p.strength(gate)
                let end = p.crossings(z: 36, within: 14.5).min { abs($0 * sign - ends[k]) < abs($1 * sign - ends[k]) } ?? .infinity
                seen.append("\(k * 2) m: \(f2(s)), road at \(f2(end * sign))")
                ok = ok && abs(s - leap[k]) < 0.015 && abs(end * sign - ends[k]) < 0.15 && (s >= LampRules.gateLift) == (k == 0 || k == 4)
            }
            check(ok, "lamps: table 5.1 for \(side == 0 ? "Ilse" : "Oren")'s lamp (\(seen.joined(separator: "; ")))")
            let right = (0..<5).filter { k in pan(first, side == 0 ? k : 0, side == 0 ? 0 : k).crossings(z: 36).contains { abs($0) < 2 } }
            check(right == [2], "lamps: only the 4 m notch brings a road to the stair, 4 m wide (\(right))")
        }

        // Table 5.2: all 25 settings.
        let rows: [Int: (hull: ClosedRange<Float>, bell: ClosedRange<Float>, miss: ClosedRange<Float>)] = [
            0: (0.995...1, 0.995...1, 4.8...6.4), 2: (0.735...0.755, 0.715...0.725, 2.65...3.3), 4: (0.085...0.125, 0.025...0.045, 0.3...0.42), 6: (0.575...0.595, 0.665...0.675, 2.05...2.35), 8: (0.975...0.985, 0.995...1, 4.5...4.75)]
        var bad: [String] = [], good: [String] = [], foot: [Float] = [], marks: [String: Int] = [:]
        for a in 0..<5 { for b in 0..<5 {
            let p = pan(fog, a, b), row = rows[abs(a - b) * 2]!
            var miss = Float.infinity
            for k in 0...120 { let z = -14 + Float(k) * 0.1; for x in p.crossings(z: z) { miss = min(miss, simd_length(SIMD2(x, z) - hull)) } }
            if !row.hull.contains(p.strength(hull)) || !row.bell.contains(p.strength(bell)) || !row.miss.contains(miss) { bad.append("\(a * 2)/\(b * 2): hull \(f2(p.strength(hull))) bell \(f2(p.strength(bell))) road \(f2(miss))") }
            if p.strength(bell) < 0.05 { good.append("\(a * 2)/\(b * 2)"); foot += p.crossings(z: 12, within: 2).map(abs) }
            marks[LampRules.mark(p.strength(bell)).map(f2) ?? "none", default: 0] += 1
        } }
        check(bad.isEmpty, "lamps: table 5.2 holds for all 25 settings (\(bad.isEmpty ? "all" : bad.joined(separator: "; ")))")
        check(good.count == 6 && foot.count == 6 && foot.allSatisfy { (0.9...1.45).contains($0) }, "lamps: six settings still the bell (\(good.joined(separator: ", "))), and each one's road starts on the stone foot, \(f2(foot.min() ?? 0)) to \(f2(foot.max() ?? 0)) m off centre")
        check(marks == ["1.00": 7, "none": 18], "lamps: with both lamps down the bell stands on the high mark in step and on no mark otherwise (\(marks))")

        // One lamp: half everywhere, and no road, however long it burns.
        var one = LampPan(shape: fog, notch: [1, 2], down: [true, false])
        for _ in 0..<2000 { one.step(0.02) }
        check(one.strength(bell) == 0.5 && one.strength(hull) == 0.5 && one.knit == 0 && !one.hasRoads, "lamps: one lamp gives 0.5 everywhere and never gathers salt")
        check(LampPan(shape: fog, notch: [1, 2]).strength(bell) == 0, "lamps: both lifted, the water is still")

        // The salt: gathers in 8 s of steady water, breaks at once when a lamp moves, and only the settled road carries anyone.
        var p = LampPan(shape: first, notch: [1, 0]); p.setDown(0, true); p.setDown(1, true)
        for _ in 0..<100 { p.step(0.02) }
        let early = p.hasRoads; for _ in 0..<310 { p.step(0.02) }
        let knit = p.hasRoads; p.slide(0, by: 1); let broken = !p.hasRoads
        check(!early && knit && broken && !p.canSlide(0, by: 1), "lamps: a road knits in \(LampPan.knitSeconds) s of steady water, not in 2, and is gone the moment a lamp moves; a sliding lamp is not slid again")
        for _ in 0..<500 { p.step(0.02) }
        let x = p.crossings(z: 45).first ?? 99
        check(p.onRoad(SIMD2(x, 45)) && p.onRoad(SIMD2(x + 0.45, 45)) && !p.onRoad(SIMD2(x + 0.6, 45)) && !p.onRoad(SIMD2(x - 0.6, 45)), "lamps: a road is a metre wide (centre x \(f2(x)) at z 45)")
        // The quick distance rule against the lines themselves, everywhere a player could stand on salt.
        var worst: Float = 0
        for a in 0..<5 { for b in 0..<5 { let q = pan(fog, a, b); for k in 0..<22 { let z = 12 - Float(k) * 2
            for c in q.crossings(z: z) { worst = max(worst, RippleLaw.stillDistance(SIMD2(c, z), q.lamp(0), q.lamp(1))) } } } }
        check(worst < 0.05, "lamps: the distance to a still line is nothing on the line itself (worst \(f2(worst)) m)")
        var loaded = LampPan(shape: fog, notch: [0, 2], down: [true, true]); loaded.settle()
        check(loaded.hasRoads, "lamps: a loaded pan has its road at once")

        // The endings, over every state the fog pan can be in, on both routes.
        for route in [PageAuthor.ilse, .oren] {
            var found: [LampEnding: Int] = [:], wrong = 0
            for a in 0..<5 { for b in 0..<5 { for d in [[false, false], [true, false], [false, true], [true, true]] {
                let q = LampPan(shape: fog, notch: [a, b], down: d), e = LampRules.ending(route: route, pan: q, bell: bell)
                if let e { found[e, default: 0] += 1 }
                let own = route == .oren ? 1 : 0
                let want: LampEnding? = !d[own] ? nil : (d[1 - own] ? (abs(a - b) % 4 == 0 ? .both : nil) : (route == .oren ? .oren : .ilse))
                if e != want { wrong += 1 }
            } } }
            check(wrong == 0 && found[.both] == 7 && found.count == 2, "lamps: on \(route)'s route a mark is reached only by that lamp alone or by both in step (\(found.map { "\($0.key) \($0.value)" }.sorted()))")
        }
    }
}
