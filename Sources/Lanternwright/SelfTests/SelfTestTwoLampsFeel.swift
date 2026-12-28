import Foundation
import Metal
import simd

/// Self-tests: how the Two Lamps feel under the feet and to the eye (F14.8 - F14.11, playtest notes #171 - #175).
extension SelfTestRunner {
    func runTwoLampsFeel() {
        if ["all", "twolamps", "lamps-stairs"].contains(name) { lampsStairs() }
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
