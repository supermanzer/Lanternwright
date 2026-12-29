import Foundation
import simd

/// F13.3: the Two Lamps, played (docs/plans/F13-finale-world.md sections 5, 7, 8). The rule is `RippleLaw`, `LampPan` and `LampRules`; the picture is `TwoLamps.show`; this is what a touch does, what latches, and what is saved.
///  - Two verbs (lower or lift a lamp, slide it a notch) and a lantern to carry. Nothing resets, nothing is timed, every setting can be undone; the gate latches.
///  - The machines go on running after an ending, so nothing left on the pan is lost; the lantern stays where it ended.
final class TwoLampsPuzzle: WorldPuzzle {
    static let arrivedFlag = "tl_arrived", gateFlag = "tl_gate_open", takenFlag = "tl_lantern_taken", cradledFlag = "tl_lantern_set"
    static func endFlag(_ e: LampEnding) -> String { "tl_end_\(e.rawValue)" }

    static let basinWinch = "tl_basin_winch", lanternName = "tl_lantern", cradleName = "tl_cradle"
    static func winch(_ k: Int, _ i: Int) -> String { "tl_winch\(k)_\(i)" }
    static func slider(_ k: Int, _ i: Int) -> String { "tl_slider\(k)_\(i)" }
    static let pageIDs = [16, 17, 18, 19], closingPage = 20

    /// Seconds: a lamp's rings across the pan; two beats on a mark; the world's answer; how long the gate's float must leap before it catches; the gate's rise.
    static let ringSeconds: Float = 4, holdSeconds: Float = 6, answerSeconds: Float = 7, catchSeconds: Float = 1.5, gateSeconds: Float = 3
    /// F14.8: a lamp between the air and the water, and the basin's float: nothing jumps.
    static let lowerSeconds: Float = 1.8, basinLowerSeconds: Float = 1.4
    /// How near the hull a player must stand to read what lies in it: only a right road comes this close (1.7 m is the lantern's reach; the nearest wrong road passes 2 m off).
    static let hullReach: Float = 1.3

    var world: WorldKind { .twoLamps }
    private let state: PuzzleState
    private let emit: (GameEvent) -> Void
    private let scene: () -> Scene?
    private let route: () -> PageAuthor?
    /// The player is in this world and can see it.
    var here: () -> Bool = { false }
    var feet: () -> SIMD3<Float> = { .zero }
    /// Moves an interactable's box (the cradle rides on its lamp; a page lies on the route's side).
    var place: (String, SIMD3<Float>) -> Void = { _, _ in }
    var enable: (String, Bool) -> Void = { _, _ in }
    var onEnd: (LampEnding) -> Void = { _ in }

    private(set) var look = LampsLook()
    /// Nil until the player has moved a lamp: the pans are as found, and as found depends on the route.
    private var touched = false
    private var last: Float?
    /// The first of the two stages the water's force goes through on its way to a heavy thing (the gate's float, the bell).
    private var stir: [Float] = [0, 0]
    private var catching: Float = 0, holding: LampEnding?
    private var placedFor: PageAuthor?
    private var ended = false

    init(state: PuzzleState, emit: @escaping (GameEvent) -> Void, scene: @escaping () -> Scene?, route: @escaping () -> PageAuthor?) {
        self.state = state; self.emit = emit; self.scene = scene; self.route = route
    }
    var side: PageAuthor { route() == .oren ? .oren : .ilse }
    var own: Int { side == .oren ? 1 : 0 }
    var gateOpen: Bool { state.has(Self.gateFlag) }
    var ending: LampEnding? { LampEnding.allCases.first { state.has(Self.endFlag($0)) } }
    /// 0...1: how far the bell's tail swings now, for its toll.
    var swing: Float { look.swing }

    // MARK: Save
    var persistentFlags: [String] { [Self.arrivedFlag, Self.gateFlag, Self.takenFlag, Self.cradledFlag] + LampEnding.allCases.map(Self.endFlag) }
    func restore(from flags: Set<String>) { for f in persistentFlags { state.set(f, flags.contains(f)) }; load(nil) }
    /// Each pan's notches and which lamps are in the water, then the basin's float. Nil while nothing has been moved.
    var held: [Int]? { touched ? look.pans.flatMap { $0.notch + $0.down.map { $0 ? 1 : 0 } } + [look.basinDown ? 1 : 0] : nil }
    /// Everything settled at once: rings across, salt knit, the bell at its swing (so a player who saved on a road stands on it).
    func load(_ saved: [Int]?) {
        look = LampsLook(); look.side = side; look.pans = LampsLook.asFound(side); touched = false
        if let v = saved, v.count == 9, (0..<2).allSatisfy({ k in (0..<2).allSatisfy { (0..<LampPan.notches).contains(v[k * 4 + $0]) } }) {
            touched = true
            for k in 0..<2 { look.pans[k] = LampPan(shape: LampsLayout.shapes[k], notch: [v[k * 4], v[k * 4 + 1]], down: [v[k * 4 + 2] == 1, v[k * 4 + 3] == 1]) }
            look.basinDown = v[8] == 1
        }
        for k in 0..<2 { look.pans[k].settle(); look.rings[k] = look.pans[k].down.map { LampsLook.Rings(full: $0) }; look.raised[k] = look.pans[k].down.map { Glide($0 ? 0 : 1) } }
        if look.basinDown { look.basinRings[1] = .init(full: true); look.basinRaised = Glide(0); look.basinKnit = 1 }
        look.gate = gateOpen ? 1 : 0; look.bob = felt(0, LampsLayout.gateFloat); look.swing = felt(1, LampsLayout.bell); stir = [look.bob, look.swing]
        look.lantern = !state.has(Self.takenFlag) ? .hull : (state.has(Self.cradledFlag) ? .cradle : .hand)
        look.ending = ending
        ended = state.has("page_\(Self.closingPage)"); look.answer = ending != nil && ended ? 1 : 0; look.hold = ending != nil ? 1 : 0
        last = nil; catching = 0; holding = nil; placedFor = nil
        apply()
    }

    // MARK: What is offered, and in what words
    func handles(_ id: String) -> Bool { id == Self.basinWinch || id == Self.lanternName || id == Self.cradleName || parse(id) != nil }
    private func parse(_ id: String) -> (slide: Bool, pan: Int, lamp: Int)? {
        for k in 0..<2 { for i in 0..<2 { if id == Self.winch(k, i) { return (false, k, i) }; if id == Self.slider(k, i) { return (true, k, i) } } }
        return nil
    }
    private var cradled: Bool { look.lantern == .cradle }
    /// Lamps work only from the top of their own point (plan section 8): some roads run close under it, and a player on one could reach up and take it from under their own feet.
    private func onPoint(_ pan: Int) -> Bool { feet().y > LampsLayout.standTop[pan] - 0.3 }
    func offers(_ id: String) -> Bool {
        if id == Self.basinWinch { return true }
        if id == Self.lanternName { return look.lantern == .hull }
        if id == Self.cradleName { return onPoint(1) && look.pans[1].down[own] && (look.lantern == .hand || (cradled && ending == nil)) }          // lifted, it hangs out of reach
        if id == "page_19" { let p = feet(); return simd_length(SIMD2(p.x, p.z) - LampsLayout.hull) <= Self.hullReach }
        guard let c = parse(id) else { return true }
        guard onPoint(c.pan) else { return false }
        if c.slide { return (c.pan == 1 || c.lamp == own) && (look.pans[c.pan].canSlide(c.lamp, by: 1) || look.pans[c.pan].canSlide(c.lamp, by: -1)) }
        return !(c.pan == 1 && c.lamp == own && cradled && look.pans[1].down[own])          // the lamp that carries the lantern stays in the water
    }
    /// `right`: which way an arrow to the right of the player would slide a lamp (-1 north, +1 south).
    func prompt(_ id: String, right: Int) -> String? {
        if id == Self.basinWinch { return look.basinDown ? "Lift the float" : "Lower the float" }
        if id == Self.cradleName { return cradled ? "Lift the lantern out" : "Set Maren\u{2019}s lantern here" }
        guard let c = parse(id) else { return nil }
        guard c.slide else { return look.pans[c.pan].down[c.lamp] ? "Lift the lamp" : "Lower the lamp" }
        let l = look.pans[c.pan].canSlide(c.lamp, by: -right), r = look.pans[c.pan].canSlide(c.lamp, by: right)
        return "Slide the lamp " + (l ? " \u{2039}" : "") + (r ? " \u{203A}" : "")
    }

    func activate(_ id: String) {
        guard offers(id) else { return }
        if id == Self.basinWinch { look.basinDown.toggle(); look.basinKnit = 0; touched = true; emit(.chime(.glassTick)) }
        else if id == Self.lanternName { state.set(Self.takenFlag); look.lantern = .hand; emit(.chime(.ignite)) }
        else if id == Self.cradleName {
            state.set(Self.cradledFlag, !cradled); look.lantern = cradled ? .hand : .cradle; look.hold = 0; holding = nil; emit(.chime(.ringTurn))
        } else if let c = parse(id) {
            guard !c.slide else { return }
            look.pans[c.pan].setDown(c.lamp, !look.pans[c.pan].down[c.lamp]); touched = true; emit(.chime(.ringTurn))
        }
        apply()
    }
    /// One notch: `by` is +1 south, -1 north. When the rail ends that way, a click goes the other (the prompt shows only that arrow); an arrow key does not.
    func slide(_ id: String, by: Int, click: Bool) {
        guard let c = parse(id), c.slide, offers(id) else { return }
        let step = look.pans[c.pan].canSlide(c.lamp, by: by) ? by : (click ? -by : 0)
        guard step != 0, look.pans[c.pan].slide(c.lamp, by: step) else { return }
        touched = true; emit(.chime(.ringTurn)); apply()
    }

    // MARK: The water's reach
    /// Have lamp `i`'s rings reached `p` (or, once it is lifted, has the last of them not yet passed)?
    private func reached(_ k: Int, _ i: Int, _ p: SIMD2<Float>) -> Bool {
        look.rings[k][i].amount(simd_length(p - look.pans[k].lamp(i)), PanShaders.reach) > 0.5
    }
    /// How hard the water moves at `p`, counting only the rings that have come so far.
    private func felt(_ k: Int, _ p: SIMD2<Float>) -> Float {
        let a = reached(k, 0, p), b = reached(k, 1, p)
        return a && b ? RippleLaw.strength(p, look.pans[k].lamp(0), look.pans[k].lamp(1)) : (a || b ? RippleLaw.alone : 0)
    }

    // MARK: Why not
    /// F14.10 (#173): said when a player keeps walking at the first pan's water from its stone foot or from a road's edge. It gives the cause, and nothing about what to do. Draft wording for the user to edit (Q188).
    static let deepLine = "Too deep to wade, and nothing here to stand on."
    static let deepAfter: Float = 0.4, deepGap: Float = 9
    private var pushed: Float = 0, saidDeep: Float = -100, stoodAt = SIMD3<Float>.zero
    /// The line, on the tick it should be said: forward held for `deepAfter` seconds, going nowhere, with open water right ahead. Not again within `deepGap` seconds.
    func refused(move: SIMD2<Float>, yaw: Float, dt: Float) -> String? {
        let p = feet(), way = SIMD2(cos(yaw), sin(yaw)) * move.x + SIMD2(sin(yaw), -cos(yaw)) * move.y
        let went = simd_length(p - stoodAt) / dt; stoodAt = p          // (the player's own speed is what they try for, not what they get)
        guard simd_length(way) > 0.1, went < 0.5, p.y < 0.2, let sc = scene() else { pushed = 0; return nil }
        let ahead = SIMD2(p.x, p.z) + simd_normalize(way) * 0.5, pan = LampsLayout.first
        guard abs(ahead.x) < pan.halfWidth, ahead.y > pan.north, ahead.y < pan.front, sc.groundHeight(x: ahead.x, z: ahead.y) < Player.minGround else { pushed = 0; return nil }
        pushed += dt
        guard pushed >= Self.deepAfter, look.time - saidDeep >= Self.deepGap else { return nil }
        saidDeep = look.time; return Self.deepLine
    }

    // MARK: Each tick
    func updateVisuals(time: Float) {
        let dt = min(max(0, time - (last ?? time)), 0.25); last = time
        guard here() else { return }
        if !state.has(Self.arrivedFlag) { state.set(Self.arrivedFlag) }
        if !touched && look.side != side { load(nil); last = time }
        let before = look.time; look.time = time
        // A lamp makes rings once it is in the water, and none from the moment it is on its way out.
        for k in 0..<2 {
            for i in 0..<2 {
                let down = look.pans[k].down[i]
                look.raised[k][i].go(to: down ? 0 : 1, seconds: Self.lowerSeconds); look.raised[k][i].step(dt)
                look.rings[k][i].step(dt, on: down && look.raised[k][i].x < 0.05, seconds: Self.ringSeconds)
            }
            look.pans[k].step(dt)
        }
        look.basinRaised.go(to: look.basinDown ? 0 : 1, seconds: Self.basinLowerSeconds); look.basinRaised.step(dt)
        look.basinRings[1].step(dt, on: look.basinDown && look.basinRaised.x < 0.05, seconds: 1.5)
        look.basinKnit = look.basinDown ? min(1, look.basinKnit + dt / LampPan.knitSeconds) : max(0, look.basinKnit - dt)

        // Heavy things follow the water over a beat or so.
        for (k, at, tau) in [(0, LampsLayout.gateFloat, 0.3), (1, LampsLayout.bell, 0.65)] as [(Int, SIMD2<Float>, Float)] { stir[k] += (felt(k, at) - stir[k]) * (1 - exp(-dt / tau)) }
        look.bob += (stir[0] - look.bob) * (1 - exp(-dt / 0.3))
        look.swing += (stir[1] - look.swing) * (1 - exp(-dt / 0.65))
        if !gateOpen {
            catching = look.pans[0].bothDown && !look.pans[0].isSliding && look.bob >= LampRules.gateLift ? catching + dt : 0
            if catching >= Self.catchSeconds { state.set(Self.gateFlag); emit(.chime(.rumble)) }
        } else if look.gate < 1 { look.gate = min(1, look.gate + dt / Self.gateSeconds); if look.gate >= 1 { emit(.chime(.stone)) } }

        let beats = { (t: Float) in ((t / RippleLaw.beat) - 0.25).rounded(.down) }
        if beats(before) < beats(time), look.swing > 0.12 { emit(.chime(.buoy)) }          // the bell, at the end of its swing; its loudness is the swing's (`AudioEngine`)

        // The ending: the lantern in the cradle, that lamp in the water, the bell standing on a mark for two beats.
        if let e = ending {
            look.ending = e; look.hold = 1
            if look.answer < 1 { look.answer = min(1, look.answer + dt / Self.answerSeconds); if look.answer >= 1, !ended { ended = true; onEnd(e) } }
        } else if cradled, let e = LampRules.ending(route: side, pan: look.pans[1], bell: LampsLayout.bell), let m = LampRules.mark(look.swing), m == (e == .both ? LampRules.highMark : LampRules.lowMark) {
            if holding != e { holding = e; look.hold = 0 }
            look.hold += dt / Self.holdSeconds
            if look.hold >= 1 { state.set(Self.endFlag(e)); emit(.chime(.lens)); emit(.droneBloom) }
        } else { holding = nil; look.hold = max(0, look.hold - dt * 2) }
        apply()
    }

    private func apply() {
        guard let sc = scene() else { return }
        TwoLamps.show(sc, look)
        place(Self.cradleName, TwoLamps.cradle(own, pan: look.pans[1], raised: look.raised[1][own].x))
        if placedFor != side {
            placedFor = side
            for i in 0..<2 { enable(Self.slider(0, i), i == own) }          // the first pan's other lamp has no rail
            for n in Self.pageIDs { place("page_\(n)", TwoLamps.layPage(sc, n, side: side)) }
        }
    }

    // MARK: Where the hands go
    static func interactables() -> [Interactable] {
        func box(_ id: String, _ c: SIMD3<Float>, _ half: SIMD3<Float>, _ prompt: String, reach: Float = 3.2) -> Interactable { Interactable(id: id, min: c - half, max: c + half, prompt: prompt, reach: reach) }
        var l = [box(basinWinch, LampsLayout.basinWinch, SIMD3(0.35, 0.35, 0.25), "Lower the float")]
        for k in 0..<2 { for i in 0..<2 {
            l.append(box(winch(k, i), LampsLayout.winch(k, i), SIMD3(0.3, 0.3, 0.3), "Lower the lamp"))
            l.append(box(slider(k, i), LampsLayout.slider(k, i), SIMD3(0.25, 0.25, 0.6), "Slide the lamp  \u{2039} \u{203A}"))
        } }
        l.append(box(lanternName, LampsLayout.lantern, SIMD3(repeating: LampsLayout.lanternHalf), "Take Maren\u{2019}s lantern", reach: 1.7))
        l.append(box(cradleName, TwoLamps.cradle(0, pan: LampsLook.asFound(.ilse)[1]), SIMD3(repeating: 0.3), "Set Maren\u{2019}s lantern here"))
        for n in pageIDs { l.append(box("page_\(n)", .zero, SIMD3(0.4, 0.25, 0.4), "Read the page")) }
        for (i, s) in [PageAuthor.ilse, .oren].enumerated() { l.append(box(TwoLamps.returnIDs[i], LampsLayout.returnLens(s), SIMD3(repeating: 1.2), "Return through the lens", reach: 5)) }
        return l
    }
}
