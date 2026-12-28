import Foundation
import Metal
import simd

/// Self-tests: how the Two Lamps feel under the feet and to the eye (F14.8 - F14.11, playtest notes #171 - #175).
extension SelfTestRunner {
    func runTwoLampsFeel() {
        if ["all", "twolamps", "lamps-stairs"].contains(name) { lampsStairs() }
        if ["all", "twolamps", "lamps-motion"].contains(name) { lampsMotion() }
    }

    /// F14.8 (#171): the height a float or a lamp is drawn at, frame by frame at 60 Hz, from the scene itself: through whole dips, a lowering, a lifting, and a change of mind half way, begun at eight moments of the beat.
    /// Between two frames the speed never changes by more than a tenth of the fastest it goes, and nothing jumps when an action starts.
    private func lampsMotion() {
        let g = lampsGame(); g.restore(lampsSave(.oren, lamp: true)); g.travel(to: .twoLamps); g.simulate(seconds: 0.1); let bot = PlaythroughBot(g); bot.wait(0.2)
        func y(_ item: String) -> SIMD3<Float> { let c = g.scene.items.first { $0.name == item }!.uniforms.model.columns.3; return SIMD3(c.x, c.y, c.z) }
        /// The largest change of velocity between frames as a share of the top speed, over `frames` frames; and that speed.
        func worst(_ item: String, _ frames: Int, _ at: [Int: () -> Void]) -> (share: Float, top: Float) {
            var p = [y(item)]; for k in 0..<frames { at[k]?(); bot.tick(); p.append(y(item)) }
            let v = zip(p, p.dropFirst()).map { $1 - $0 }, top = v.map { simd_length($0) }.max() ?? 0
            return (top > 0 ? (zip(v, v.dropFirst()).map { simd_length($1 - $0) }.max() ?? 0) / top : 0, top * 60)
        }
        for (what, item, id, still, beat) in [("the basin's float", "tl_basin_float1", TwoLampsPuzzle.basinWinch, "tl_basin_float0", RippleLaw.basinBeat), ("a lamp", "tl_lamp0_1", TwoLampsPuzzle.winch(0, 1), "tl_lamp0_1", RippleLaw.beat)] {
            g.player.position = id == TwoLampsPuzzle.basinWinch ? SIMD3(1, LampsLayout.lowerTop, 82.8) : SIMD3(1.9, LampsLayout.lowerTop, 64.2)
            var share: Float = 0, top: Float = 0
            for phase in 0..<8 {
                bot.wait(beat * Float(phase) / 8 + 0.02)
                let press = { g.activate(id) }
                for r in [worst(item, 150, [10: press]), worst(item, 150, [10: press]), worst(item, 240, [10: press, 50: press, 85: press, 130: press])] { share = max(share, r.share); top = max(top, r.top) }
            }
            check(share <= 0.10 && top > 0.5, "lamps motion: \(what) lowered, lifted, and turned back half way, at eight moments of the beat: no change of speed between two frames over 10 % of the top speed (worst \(share * 100) %, top \(top) m/s)")
            if item == still { g.activate(id); bot.wait(3) }
            let d = worst(still, Int(beat * 120), [:])
            check(d.share <= 0.10 && d.top > 0.01, "lamps motion: \(what), dipping, through two whole dips (worst \(d.share * 100) %, top \(d.top) m/s)")
        }
        let s = worst("tl_carriage0_1", 100, [5: { g.lamps!.slide(TwoLampsPuzzle.slider(0, 1), by: 1, click: false) }])
        check(s.share <= 0.10 && s.top > 1, "lamps motion: a lamp slid one notch starts and stops softly (worst \(s.share * 100) %, top \(s.top) m/s)")
    }

    /// F14.11 (#174): up and down every stair, in three lanes, at both speeds, pausing on every step: the player is never stopped where nothing is drawn. Each run starts and ends on the level ground beyond the stair.
    private func lampsStairs() {
        let g = lampsGame(); g.restore(lampsSave(.oren, lamp: true)); g.travel(to: .twoLamps); g.state.set(TwoLampsPuzzle.gateFlag); g.lamps!.load(nil); g.simulate(seconds: 0.1)
        let names = ["the lower point's", "the gate's", "the upper point's"], bot = PlaythroughBot(g)
        for (n, st) in LampsLayout.stairs.enumerated() {
            let dir: Float = st.z1 > st.z0 ? 1 : -1, tread = abs(st.z1 - st.z0) / Float(LampsLayout.steps(st).count)
            var stops: [String] = [], runs = 0
            for down in [true, false] { for run in [false, true] { for lane in [-1, 0, 1] as [Float] { for pausing in [false, true] {
                // The body's middle 0.2 m inside the drawn edge of the treads: as far over as anyone walks.
                let x = lane * (st.half - 0.2), from = down ? st.z0 - dir * 1 : st.z1 + dir * 0.9, to = down ? st.z1 + dir * 0.9 : st.z0 - dir * 1, way: Float = to > from ? 1 : -1
                g.player.position = SIMD3(x, g.scene.groundHeight(x: x, z: from), from); g.player.yaw = way < 0 ? 0 : .pi; g.player.pitch = 0; bot.wait(0.5); runs += 1
                var held: Float = 0, mark = bot.feet.z, next = from + way * tread, t: Float = 0, stuck = false
                while (to - bot.feet.z) * way > 0.05, t < 30, !stuck {
                    var input = InputState(); input.move = SIMD2(0, 1); input.run = run
                    bot.tick(input); held += 1 / 60; t += 1 / 60
                    if held >= 0.5 { if abs(bot.feet.z - mark) < 0.2 { stuck = true }; held = 0; mark = bot.feet.z }
                    if pausing, (bot.feet.z - next) * way >= 0 { bot.wait(0.4); next = bot.feet.z + way * tread; held = 0; mark = bot.feet.z }
                }
                if stuck || t >= 30 { stops.append("\(down ? "down" : "up")\(run ? " running" : "") lane \(Int(lane))\(pausing ? " pausing" : "") at x \(bot.feet.x), z \(bot.feet.z)") }
            } } } }
            check(stops.isEmpty, "lamps stairs: \(names[n]) stair is walked up and down in three lanes, at both speeds, stopping on every step or not, and nobody is stopped (\(runs - stops.count) of \(runs) runs; \(stops.prefix(4)))")
        }
    }
}
