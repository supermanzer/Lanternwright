import Foundation
import Metal
import simd

/// Self-tests: how the Two Lamps feel under the feet and to the eye (F14.8 - F14.11, playtest notes #171 - #175).
extension SelfTestRunner {
    func runTwoLampsFeel() {
        if ["all", "twolamps", "lamps-stairs"].contains(name) { lampsStairs() }
        if ["all", "twolamps", "lamps-motion"].contains(name) { lampsMotion() }
        if ["all", "twolamps", "lamps-reading"].contains(name) { lampsReading(); lampsUserSave() }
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
        // What only floats: the gate's, and the row before the far wall, while both lamps come down, their rings arrive and cross, one lamp slides and one is lifted again.
        for item in ["tl_gate_float", "tl_cork0", "tl_cork3", "tl_cork6", "tl_cork11"] {
            g.lamps!.load([0, 1, 0, 0, 1, 2, 0, 0, 0]); g.state.set(TwoLampsPuzzle.gateFlag, false); bot.wait(0.3)
            let r = worst(item, 1500, [10: { g.activate(TwoLampsPuzzle.winch(0, 0)) }, 200: { g.activate(TwoLampsPuzzle.winch(0, 1)) }, 600: { g.lamps!.slide(TwoLampsPuzzle.slider(0, 1), by: -1, click: false) }, 1100: { g.activate(TwoLampsPuzzle.winch(0, 0)) }])
            check(r.share <= 0.10 && r.top > 0.2, "lamps motion: \(item) rides the water through two lowerings, a slide and a lifting without a jerk (worst \(r.share * 100) %, top \(r.top) m/s)")
        }
        let s = worst("tl_carriage0_1", 100, [5: { g.lamps!.slide(TwoLampsPuzzle.slider(0, 1), by: 1, click: false) }])
        check(s.share <= 0.10 && s.top > 1, "lamps motion: a lamp slid one notch starts and stops softly (worst \(s.share * 100) %, top \(s.top) m/s)")
    }

    /// F14.9, F14.10 (#172, #173): what floats shows what the law says, at the stair above all; and water that stops a player says so.
    private func lampsReading() {
        for side in [PageAuthor.ilse, .oren] {
            let g = lampsGame(); g.restore(lampsSave(side, lamp: true)); g.travel(to: .twoLamps); g.simulate(seconds: 0.1)
            /// How far a thing rises and falls in one beat.
            func swing(_ item: String) -> Float { var lo = Float.infinity, hi = -Float.infinity; for _ in 0..<62 { g.simulate(seconds: 0.05); let y = g.scene.items.first { $0.name == item }!.uniforms.model.columns.3.y; lo = min(lo, y); hi = max(hi, y) }; return hi - lo }
            func at(_ n: Int, _ both: Bool) -> (gate: Float, stair: Float) {
                g.state.set(TwoLampsPuzzle.gateFlag); g.lamps!.load(side == .oren ? [0, n, 1, both ? 1 : 0, 1, 2, 0, 0, 0] : [n, 0, both ? 1 : 0, 1, 1, 2, 0, 0, 0])
                let stair = max(swing("tl_cork0"), swing("tl_cork6"))          // the two floats beside the stair
                g.state.set(TwoLampsPuzzle.gateFlag, false); g.lamps!.load(g.lamps!.held); return (swing("tl_gate_float"), stair)
            }
            let two = (0..<5).map { at($0, true) }, one = at(1, false), cm = { (v: Float) in "\(Int((v * 100).rounded()))" }
            check([0, 4].allSatisfy { two[$0].gate > 1.1 && two[$0].stair > 0.8 } && two[2].gate < 0.02 && two[2].stair < 0.2 && [1, 3].allSatisfy { (0.4...0.8).contains(two[$0].gate) } && (0.2...0.4).contains(one.gate) && (0.2...0.4).contains(one.stair),
                  "lamps \(side): the gate's float and the floats beside the stair rise and fall as the law says: full at 0 and 8 m, flat at 4 m, between at 2 and 6 m, little with one lamp (cm: gate \(two.map { cm($0.gate) }), stair \(two.map { cm($0.stair) }); one lamp \(cm(one.gate)), \(cm(one.stair)))")
        }
        let g = lampsGame(); g.restore(lampsSave(.oren, lamp: true)); g.travel(to: .twoLamps); g.state.set(TwoLampsPuzzle.gateFlag); let bot = PlaythroughBot(g)
        func push(_ x: Float, _ z: Float, _ yaw: Float, _ move: SIMD2<Float> = SIMD2(0, 1), _ seconds: Float = 1.2) -> String? {
            bot.wait(10); g.player.position = SIMD3(x, g.scene.groundHeight(x: x, z: z), z); g.player.yaw = yaw; g.player.pitch = 0
            var input = InputState(); input.move = move; for _ in 0..<Int(seconds * 60) { bot.tick(input) }
            return g.banner
        }
        g.lamps!.load([0, 4, 1, 1, 1, 2, 0, 0, 0])
        check(push(-0.3, 58.3, 0.08) == TwoLampsPuzzle.deepLine && push(-1.7, 59, 0, SIMD2(-1, 0)) == TwoLampsPuzzle.deepLine, "lamps: at the foot of the stair, gate open, walking on at the water says it is too deep, ahead and to the side (#173)")
        check(push(0, 66, .pi / 2) == nil && push(0, 59, .pi, SIMD2(0, 1), 0.8) == nil && push(-0.3, 58.1, 0.08, .zero) == nil, "lamps: and nothing is said on the point, on the stair, or to a player who stands still")
        g.lamps!.load([0, 2, 1, 1, 1, 2, 0, 0, 0]); let x = g.lamps!.look.pans[0].crossings(z: 57).min { abs($0) < abs($1) } ?? 0
        check(push(x, 57.5, 0, SIMD2(0, 1), 0.8) == nil, "lamps: nor to a player who walks out on a road")
    }

    /// The user's own save (2026-12-28, #175; its place, its lamps and its flags): it loads as it was left, and from there both of Oren's endings can still be had.
    private func lampsUserSave() {
        let archive = ["ti_shut_1", "ti_shut_2", "ti_link_0", "ti_turned_lift_0", "ti_turned_lift_1", "ti_turned_lamp_0", "ti_turned_lamp_2", "ti_lift_done", "ti_lamp_lit", "ti_end_said"]
        let wood = ["gw_mirrors", "gw_chimes", "gw_altar", "gw_ilse_heard", "gw_oren_heard", "gw_end", "ti_sluice_0", "ti_sluice_1", "ti_sluice_2", "ti_tableau_ilse", "ti_tableau_oren", "ti_tool_lens", "ti_drained"]
        let varrow = ["solved", "lighthouseLit", "causewayUp", "quay_seen", "seen_tide", "struck_tide", "seen_wind", "struck_wind", "seen_stone", "struck_stone"]
        var save = SaveData(worldFlags: ["varrow": varrow, "glassWood": wood, "tideArchive": archive, "twoLamps": [TwoLampsPuzzle.arrivedFlag, TwoLampsPuzzle.gateFlag], "game": ["lensTouched", Game.routeSolvedFlag, Game.pathOrenFlag, Game.doorOpenFlag, Game.portalOpenFlag]],
                            pages: Array(1...17), position: [-0.5273156, 1.5, 66.835], yaw: 0.03885031, pitch: -0.28992924, playTime: 1696.3129, world: WorldKind.twoLamps.rawValue)
        save.lamps = [0, 4, 1, 1, 1, 2, 0, 0, 1]
        for e in [LampEnding.oren, .both] {
            let g = lampsGame(); g.restore(try! JSONDecoder().decode(SaveData.self, from: try! JSONEncoder().encode(save))); g.simulate(seconds: 0.2)
            let there = simd_length(g.player.position - SIMD3(-0.5273156, 1.5, 66.835)) < 0.05 && g.lamps!.held == save.lamps && g.lamps!.gateOpen && g.lamps!.look.gate == 1 && g.lamps!.look.pans[0].hasRoads && Set(save.flags).isSubset(of: Set(g.makeSave().flags))
            let b = LampsBot(g, .oren, "user save"); finish(b, e, (1, 3))
            check(there && b.trouble.isEmpty && g.lamps!.ending == e, "lamps: the user's own save, in the first pan with the gate open, loads as it was and goes on to the ending \(e) (\(there), \(b.trouble.prefix(2)), \(g.lamps!.ending.map { "\($0)" } ?? "none"))")
        }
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
        lampsStairsAslant(g, names)
    }

    /// Nobody walks a stair straight: every stair up and down at a slant, 15 to 75 degrees off its line to either side, from three places, at both speeds, until the far end or the side is left. And wherever a wandering walker gets to,
    /// the eye (bob and sway and all) stays off the stone: nearer than the near plane's corners it would look through it.
    private func lampsStairsAslant(_ g: Game, _ names: [String]) {
        let dt: Float = 1.0 / 120; var nearest: Float = 9, at = SIMD3<Float>()
        for (n, st) in LampsLayout.stairs.enumerated() {
            var stops: [String] = [], runs = 0
            for down in [true, false] { for run in [false, true] { for deg in stride(from: Float(-75), through: 75, by: 10) { for x0 in [-0.5, 0, 0.5] as [Float] {
                let z = down ? st.z0 : st.z1, to = down ? st.z1 : st.z0, way: Float = to > z ? 1 : -1, r = deg * .pi / 180
                var p = Player(position: SIMD3(x0, g.scene.groundHeight(x: x0, z: z), z), yaw: atan2(sin(r), -way * cos(r))), i = InputState(), t: Float = 0, held: Float = 0, mark = p.position, stuck = false
                i.move = SIMD2(0, 1); i.run = run; runs += 1
                while (to - p.position.z) * way > 0.02, abs(p.position.x) < st.half + 0.01, t < 40, !stuck {
                    p.step(dt: dt, input: i, scene: g.scene); t += dt; held += dt
                    if held > 1 { stuck = simd_distance(p.position, mark) < 0.03; mark = p.position; held = 0 }
                }
                if stuck || t >= 40 { stops.append("\(down ? "down" : "up")\(run ? " running" : "") at \(Int(deg)) degrees from x \(x0): \(p.position)") }
            } } } }
            check(stops.isEmpty, "lamps stairs: \(names[n]) stair is walked aslant, up and down, at both speeds, and nobody is stopped (\(runs - stops.count) of \(runs) runs; \(stops.prefix(3)))")
            var seed: UInt64 = 7
            func chance() -> Float { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Float(seed >> 40) / Float(1 << 24) }
            for _ in 0..<200 {
                let z = (st.z0 + st.z1) / 2; var p = Player(position: SIMD3(0, g.scene.groundHeight(x: 0, z: z), z), yaw: 0)
                for _ in 0..<30 {
                    p.yaw = (st.z1 > st.z0 ? .pi : 0) + (chance() - 0.5) * 4.4
                    var i = InputState(); i.move = SIMD2(0, 1); i.run = chance() < 0.5
                    for _ in 0..<60 {
                        p.step(dt: dt, input: i, scene: g.scene); let e = p.camera.position
                        for s in LampsLayout.slabs where s.top > e.y {
                            let d = simd_length(SIMD2(max(s.x0 - e.x, e.x - s.x1, 0), max(s.z0 - e.z, e.z - s.z1, 0)))
                            if d < nearest { nearest = d; at = e }
                        }
                    }
                }
            }
        }
        check(nearest > 0.25, "lamps stairs: a wanderer's eye never comes within 0.25 m of a wall that stands over it (nearest \(nearest) m, at \(at))")
    }
}
