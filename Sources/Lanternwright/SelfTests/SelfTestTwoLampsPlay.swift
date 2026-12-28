import Foundation
import Metal
import simd

/// Self-tests: the Two Lamps played (F13.3): the way in, every ending on foot and by clicks from a save made at every step, every setting tried for a short cut, and saves from before this world.
extension SelfTestRunner {
    func lampsGame() -> Game { Game(scenes: Dictionary(uniqueKeysWithValues: WorldKind.allCases.map { ($0, Scene.make($0, device: device)) })) }
    /// A save made in the Archive after the Chain Lamp was lit (`lamp`), or as the user's stood before that puzzle: `route_solved` and nothing of the lamp.
    func lampsSave(_ side: PageAuthor, lamp: Bool, world: WorldKind = .tideArchive) -> SaveData {
        let drained = TideArchivePuzzle.sluiceFlags + [TideArchivePuzzle.drainedFlag]          // (that puzzle's flags are kept with the Glass Wood's, as in the user's own save)
        var archive: [String] = []
        if lamp { archive = [ShelfAndDome.liftFlag, ShelfAndDome.readFlag, ShelfAndDome.lampFlag, ShelfAndDome.endFlag] }
        let at = world == .varrow ? Layout.dockEnd : Game.routeEntry(side, in: .tideArchive).position
        return SaveData(worldFlags: ["varrow": ["solved", "lighthouseLit", "causewayUp"], "glassWood": ["gw_mirrors", "gw_chimes", "gw_altar", "gw_ilse_heard", "gw_oren_heard", "gw_end"] + drained, "tideArchive": archive,
                                     "game": ["lensTouched", Game.routeSolvedFlag, side == .oren ? Game.pathOrenFlag : Game.pathIlseFlag, Game.doorOpenFlag] + (side == .oren ? [Game.portalOpenFlag] : [])],
                        pages: [1, 2, 3, 5, 6, 7], position: [at.x, at.y, at.z], yaw: 0, pitch: 0, playTime: 3000, world: world.rawValue)
    }
    static let lampsCrossing = Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.6

    /// One player who has understood the law: everything on foot and by clicks. `step` is called after each thing done, with its name.
    final class LampsBot {
        let g: Game, bot: PlaythroughBot, label: String, side: PageAuthor
        var trouble: [String] = []
        init(_ g: Game, _ side: PageAuthor, _ label: String) { self.g = g; bot = PlaythroughBot(g); self.side = side; self.label = label }
        var s: Float { side == .oren ? 1 : -1 }
        var own: Int { side == .oren ? 1 : 0 }
        var l: TwoLampsPuzzle { g.lamps! }
        @discardableResult func go(_ x: Float, _ z: Float, _ within: Float = 0.35) -> Bool {
            let ok = bot.walk(to: SIMD3(x, 0, z), within: within, timeout: 60, straight: true)
            if !ok { trouble.append("could not walk to (\(x), \(z)): at \(bot.feet)") }
            return ok
        }
        /// Look at it, check that it is what the crosshair has and what it says, and click.
        @discardableResult func use(_ id: String, says: String? = nil) -> Bool {
            guard let it = bot.interactable(id) else { trouble.append("no \(id)"); return false }
            bot.aim(at: (it.min + it.max) / 2); bot.tick()
            guard g.hovered?.id == id else { trouble.append("\(id) is not under the crosshair from \(bot.feet) (\(g.hovered?.id ?? "nothing"))"); return false }
            if let says, g.hoverPrompt?.hasPrefix(says) != true { trouble.append("\(id) says '\(g.hoverPrompt ?? "-")', not '\(says)'") }
            bot.click(id); return true
        }
        /// Along the rail to where the lantern's lamp stands now.
        func beside() { go(s * 7.4, min(21, max(12.8, l.look.pans[1].lamp(own).y)), 0.25) }
        func toNotch(_ pan: Int, _ i: Int, _ want: Int) {
            for _ in 0..<8 where l.look.pans[pan].notch[i] != want {
                let id = TwoLampsPuzzle.slider(pan, i), dir = want > l.look.pans[pan].notch[i] ? 1 : -1
                guard let it = bot.interactable(id) else { return }
                bot.aim(at: (it.min + it.max) / 2); bot.tick()
                guard g.hovered?.id == id else { trouble.append("\(id) not under the crosshair from \(bot.feet)"); return }
                bot.pressArrows(on: id, steps: dir * g.slideRight); bot.wait(LampPan.slideSeconds + 0.1)
            }
        }
        func lower(_ pan: Int, _ i: Int, _ on: Bool) { if l.look.pans[pan].down[i] != on { use(TwoLampsPuzzle.winch(pan, i), says: on ? "Lower the lamp" : "Lift the lamp"); bot.wait(0.2) } }
        /// Along the road that is there now, from `z0` to `z1`, on the still line nearest the middle.
        func road(_ pan: Int, from z0: Float, to z1: Float) {
            let n = max(1, Int(abs(z1 - z0) / 2))
            for k in 0...n { let z = z0 + (z1 - z0) * Float(k) / Float(n); if let x = l.look.pans[pan].crossings(z: z).min(by: { abs($0) < abs($1) }) { go(x, z, 0.3) } }
        }
        func play(_ e: LampEnding, notchOrder: (Int, Int), step: (String) -> Void) {
            let own = own, other = 1 - own
            // The basin, then the lower point.
            go(1.0, 82.8); use(TwoLampsPuzzle.basinWinch, says: "Lower the float"); bot.wait(1); step("basin")
            go(s * 4.6, 80, 0.8); go(s * 4.4, 74, 0.8); go(0, 70); go(-s * 1.9, 64.2); lower(0, other, true); go(0, 66); go(s * 1.9, 64.2); lower(0, own, true); step("both lamps down")
            // The gate: a full leap; then the road: half a ring.
            toNotch(0, own, 0); bot.wait(9); if !l.gateOpen { trouble.append("the gate did not open") }; step("gate open")
            toNotch(0, own, 2); bot.wait(LampPan.knitSeconds + 0.5); step("first road")
            go(0, 66); go(0, 63.5); go(0, 59); road(0, from: 58, to: 36); go(0, 34.6); go(0, 26); go(0, 22); step("over the stair")
            // The fog pan: lower both, half a ring apart.
            func stand(_ i: Int) { let q: Float = i == 0 ? -1 : 1; go(q * 3, 21.6, 0.5); go(q * 7.2, 18.4) }
            stand(own); lower(1, own, true); toNotch(1, own, notchOrder.0); step("one fog lamp down")
            go(s * 3, 21.6, 0.5); stand(other); toNotch(1, other, notchOrder.1); lower(1, other, true); bot.wait(LampPan.knitSeconds + 0.5); step("fog road")
            go(-s * 3, 21.6, 0.5); go(0, 21.6); go(0, 13); road(1, from: 12, to: -7.8)
            use(TwoLampsPuzzle.lanternName, says: "Take Maren\u{2019}s lantern"); step("lantern taken")
            road(1, from: -7, to: 12); go(0, 13); go(0, 21.6); stand(own)
            beside(); use(TwoLampsPuzzle.cradleName, says: "Set Maren\u{2019}s lantern here"); go(s * 7.2, 18.4); bot.wait(8); if l.ending != nil { trouble.append("ended with the bell still") }; step("lantern set")
            // The ending: still the other lamp, or bring the two into step.
            if e == .both { toNotch(1, own, notchOrder.1) } else { go(s * 3, 21.6, 0.5); stand(other); lower(1, other, false) }
            bot.wait(5); step("holding")
            for _ in 0..<40 where !g.journal.isOpen { bot.wait(0.5) }
        }
    }

    /// In parts that need nothing of each other, so that shards can take them side by side: 0 the way in and old saves, 1 to 4 one ending each, 5 the short cuts. `--selftest lamps-play-3` runs one.
    func runTwoLampsPlay(_ part: Int) {
        guard name == "all" || name == "twolamps" || name == "lamps-play-\(part)" else { return }
        if part == 5 { lampsShortCuts(); return }
        if part == 0 { lampsWayIn(); return }
        lampsEnding(part - 1)
    }

    private func lampsWayIn() {
        // ---- The way in (plan section 4), on both routes, from the Archive with the chain lit.
        for side in [PageAuthor.ilse, .oren] {
            let label = "lamps \(side)", g = lampsGame(); g.restore(lampsSave(side, lamp: true))
            let b = LampsBot(g, side, label), at = ChamberHall.arrival          // F14.6: the lens is in the chamber behind the dome (`domeway` walks there)
            b.bot.wait(0.3); g.player.position = SIMD3(at.x, g.scene.groundHeight(x: at.x, z: at.z), at.z)
            b.use(Game.newLensName, says: "Touch the new lens"); b.bot.wait(Self.lampsCrossing)
            check(g.world == .twoLamps && simd_length(b.bot.feet - LampsLayout.landing(side)) < 0.1 && b.trouble.isEmpty, "\(label): touching the lens behind the dome leads to that sibling's landing (\(b.trouble))")
            check(g.interactables.filter { g.offers($0.id) && $0.id.hasPrefix("tl_slider0") && $0.enabled }.count == 1 && g.journal.lampsShown, "\(label): in the first pan only the near sibling's lamp slides, and the journal shows this world's slots")
            // And back again, to the same chamber, and back in with everything kept.
            g.player.position = LampsLayout.returnLens(side) + SIMD3(0, -1.6, -2.4); b.use(TwoLamps.returnIDs[b.own], says: "Return through the lens"); b.bot.wait(Self.lampsCrossing)
            let c = g.camera, d = simd_normalize(ChamberHall.lensCentre - c.position)
            check(g.world == .tideArchive && ChamberHall.holds(g.player.position) && simd_dot(d, c.forward) > 0.99 && g.hovered?.id == Game.newLensName && b.trouble.isEmpty, "\(label): the landing's lens leads back to the chamber, facing the lens (\(g.hovered?.id ?? "-")) \(b.trouble)")
        }
        // ---- Saves from before this world.
        for side in [PageAuthor.ilse, .oren] {
            let old = lampsSave(side, lamp: false, world: .varrow), json = try! JSONEncoder().encode(old)
            let g = lampsGame(); g.restore(try! JSONDecoder().decode(SaveData.self, from: json)); let bot = PlaythroughBot(g); bot.wait(0.5)
            check(!String(decoding: json, as: UTF8.self).contains("lamps") && g.routeSolved && !g.newLensLit && !g.offers(Game.newLensName) && g.scenes[.tideArchive]!.archive.chamberBlocking,
                  "lamps old save (\(side)): route_solved without the Chain Lamp loads; the chamber behind the dome is shut and its lens offers nothing")
            check(g.makeSave().lamps == nil && Set(old.flags).isSubset(of: Set(g.makeSave().flags)) && !g.makeSave().flags.contains { $0.hasPrefix("tl_") } && g.makeSave().pages == old.pages, "lamps old save (\(side)): and is written back with nothing lost and nothing of this world in it (lost \(Set(old.flags).subtracting(g.makeSave().flags)), pages \(g.makeSave().pages))")
            g.travel(to: .tideArchive); g.travel(to: .varrow)
            check(simd_length(g.player.position - Layout.isletCenter) < 12, "lamps old save (\(side)): the Archive's lens leads to the islet as it did")
            // The same save, the Chain Lamp lit since, loaded on the dock: the lanterns no longer run to the lighthouse (F14.6).
            let h = lampsGame(); h.restore(lampsSave(side, lamp: true, world: .varrow)); let hb = PlaythroughBot(h); hb.wait(0.2)
            var flared = false
            for _ in 0..<120 { hb.wait(0.1); if (h.scenes[.varrow]!.items.first { $0.name == "\(LanternChain.coreName)1" }?.uniforms.emissive.w ?? 0) > PlantedClues.baseGlow(lantern: 1) + 0.5 { flared = true } }
            check(h.newLensLit && !flared, "lamps old save (\(side)): with the chain lit, on the island, the lens behind the dome is lit and the path lanterns do not lead to the lighthouse")
        }
    }

    private func lampsEnding(_ which: Int) {
        // ---- Every ending, on foot; a save at every step, loaded into a fresh game, stands where it stood.
        let answers = [(0, 2), (1, 3), (2, 0), (2, 4), (3, 1), (4, 2)]
        for (n, plan) in [(PageAuthor.ilse, LampEnding.ilse), (.ilse, .both), (.oren, .oren), (.oren, .both)].enumerated() where n == which {
            let (side, e) = plan, label = "lamps \(side) to \(e)", g = lampsGame()
            g.restore(lampsSave(side, lamp: true)); g.travel(to: .twoLamps)
            let b = LampsBot(g, side, label); b.bot.wait(0.2)
            var saves: [(String, SaveData)] = []
            b.play(e, notchOrder: answers[n]) { saves.append(($0, g.makeSave())) }
            check(b.trouble.isEmpty && b.l.ending == e, "\(label): played on foot and by clicks to its ending in \(Int(b.bot.elapsed)) s (\(b.l.ending.map { "\($0)" } ?? "none"); \(b.trouble.prefix(3)))")
            let page = StoryPages.closing(e)
            check(g.journal.isOpen && g.journal.tabPages.indices.contains(g.journal.current) && g.journal.tabPages[g.journal.current].text == page.text && g.journal.collectedPages.contains { $0.number == 20 }, "\(label): the journal opens on that ending's closing page")
            b.bot.closeJournal(); b.bot.wait(2)
            check(g.banner == Story.closingLine, "\(label): and once it is put away, one quiet line (\(g.banner ?? "-"))")
            let done = g.makeSave(), after = lampsGame(); after.restore(done); after.simulate(seconds: 20)
            check(after.lamps!.ending == e && after.lamps!.look.answer == 1 && !after.journal.isOpen && after.banner == nil && after.journal.collectedPages.contains { $0.number == 20 && $0.text == page.text } && !after.offers(TwoLampsPuzzle.cradleName), "\(label): saved and loaded, the ending stands and is not told again")
            // From every step's save the game goes on: same place, same water, and the ending still to be had.
            var lost: [String] = []
            for (what, save) in saves {
                let data = try! JSONDecoder().decode(SaveData.self, from: try! JSONEncoder().encode(save)), h = lampsGame(); h.restore(data); h.simulate(seconds: 0.2)
                let was = SIMD3(save.position[0], save.position[1], save.position[2])
                if simd_length(h.player.position - was) > 0.3 || h.lamps!.held != save.lamps || Set(h.makeSave().flags) != Set(save.flags) { lost.append("\(what): at \(h.player.position), was \(was)") }
                let c = LampsBot(h, side, label); finish(c, e, answers[n])
                if h.lamps!.ending != e || !c.trouble.isEmpty { lost.append("\(what): \(c.trouble.prefix(2)) ending \(h.lamps!.ending.map { "\($0)" } ?? "none")") }
            }
            check(saves.count == 10 && lost.isEmpty, "\(label): from a save at each of \(saves.count) steps a player stands where they stood and can still finish (\(lost.prefix(3)))")
        }
    }

    /// Play on from wherever a save left off, doing only what is still to be done.
    private func finish(_ b: LampsBot, _ e: LampEnding, _ order: (Int, Int)) {
        let l = b.l, own = b.own, other = 1 - own
        func z() -> Float { b.bot.feet.z }
        if z() > 72 { b.go(b.s * 4.6, 82, 0.8); b.go(b.s * 4.6, 74, 0.8); b.go(0, 70) }
        if z() > 50 {
            if z() < 63 { b.go(0, 63.6) }; b.go(0, 66); b.go(-b.s * 1.9, 64.2); b.lower(0, other, true); b.go(0, 66); b.go(b.s * 1.9, 64.2); b.lower(0, own, true)
            if !l.gateOpen { b.toNotch(0, own, 0); b.bot.wait(9) }
            b.toNotch(0, own, 2); b.bot.wait(LampPan.knitSeconds + 0.5); b.go(0, 66); b.go(0, 63.5); b.go(0, 59); b.road(0, from: 58, to: 36); b.go(0, 34.6); b.go(0, 26); b.go(0, 22)
        }
        func stand(_ i: Int) { let q: Float = i == 0 ? -1 : 1; if z() < 13.9 { b.go(0, 13) }; if z() < 20.6, abs(b.bot.feet.x) < 2.2 { b.go(0, 21.6) }; b.go((b.bot.feet.x < 0 ? -1 : 1) * 3, 21.6, 0.5); b.go(q * 3, 21.6, 0.5); b.go(q * 7.2, 18.4) }
        if l.look.lantern == .hull {
            stand(own); b.lower(1, own, true); b.toNotch(1, own, order.0); stand(other); b.toNotch(1, other, order.1); b.lower(1, other, true); b.bot.wait(LampPan.knitSeconds + 0.5)
            b.go((other == 0 ? -1 : 1) * 3, 21.6, 0.5); b.go(0, 21.6); b.go(0, 13); b.road(1, from: 12, to: -7.8); b.use(TwoLampsPuzzle.lanternName)
        }
        if z() < 11 { b.road(1, from: z(), to: 12); b.go(0, 13) }
        if l.look.lantern == .hand { stand(own); b.beside(); b.use(TwoLampsPuzzle.cradleName) }
        if e == .both { if l.ending == nil { stand(own); b.toNotch(1, own, l.look.pans[1].notch[other]) } } else if l.look.pans[1].down[other] { stand(other); b.lower(1, other, false) }
        for _ in 0..<50 where !b.g.journal.isOpen { b.bot.wait(0.5) }
    }

    /// Everywhere a player can stand in the fog pan's half of the world, by a flood over the ground the player code allows (10 cm steps, walking pace), from the upper point.
    private func lampsGround(_ g: Game, from start: SIMD2<Float>) -> [SIMD2<Float>] {
        let sc = g.scene, step: Float = 0.1
        var seen = Set<SIMD2<Int32>>(), out: [SIMD2<Float>] = [], queue = [SIMD2<Int32>(Int32((start.x / step).rounded()), Int32((start.y / step).rounded()))]
        seen.insert(queue[0]); var head = 0
        func h(_ k: SIMD2<Int32>) -> Float { sc.groundHeight(x: Float(k.x) * step, z: Float(k.y) * step) }
        while head < queue.count {
            let k = queue[head]; head += 1; out.append(SIMD2(Float(k.x) * step, Float(k.y) * step))
            let here = h(k)
            for d in [SIMD2<Int32>(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] {
                let n = k &+ d; guard !seen.contains(n) else { continue }
                let y = h(n); guard y > Player.minGround, y - here <= Player.maxStep, here - y <= LampsLayout.maxDrop else { continue }
                seen.insert(n); queue.append(n)
            }
        }
        return out
    }

    /// How many low places (a road, a stair's foot) have one of the pan's lamps within arm's reach and, if `asked`, offered there.
    private func lampsWithinReach(_ g: Game, _ pan: Int, _ ground: [SIMD2<Float>], asked: Bool = true) -> Int {
        let was = g.player.position; defer { g.player.position = was }
        let controls = (0..<2).flatMap { i in [TwoLampsPuzzle.winch(pan, i), TwoLampsPuzzle.slider(pan, i)] }.compactMap { id in g.interactables.first { $0.id == id } }
        var n = 0
        for p in ground {
            let y = g.scene.groundHeight(x: p.x, z: p.y); guard y < 0.2, p.y < LampsLayout.shapes[pan].front + 1 else { continue }
            let eye = SIMD3(p.x, y + Player.eyeHeight, p.y)
            for c in controls where simd_length(eye - simd_clamp(eye, c.min, c.max)) <= c.reach {
                if asked { g.player.position = SIMD3(p.x, y, p.y); if !g.offers(c.id) { continue } }
                n += 1
            }
        }
        return n
    }

    private func lampsShortCuts() {
        // Every page lies on what is drawn under it (F12.15's fault, #159: a sheet under its paving), on both landings.
        if let sc = Optional(Scene.make(.twoLamps, device: device)) {
            for side in [PageAuthor.ilse, .oren] { for n in TwoLampsPuzzle.pageIDs {
                _ = TwoLamps.layPage(sc, n, side: side)
                let r = Self.pageAgainstDrawnFloor(sc, sheet: "page_\(n)")
                check(r.map { $0.buried <= 0.001 && $0.gap <= 0.021 } == true, "lamps \(side): page \(n)'s sheet lies on the drawn floor (\(r.map { "\(Int(($0.buried * 1000).rounded())) mm under \($0.over.isEmpty ? "nothing" : $0.over), \(Int(($0.gap * 1000).rounded())) mm over" } ?? "no sheet"))")
            } }
        }
        // All 25 settings of the fog pan with both lamps in, and the pan with one lamp or none: from every place that can be stood on, can the lantern be had?
        let g = lampsGame(); g.restore(lampsSave(.ilse, lamp: true)); g.travel(to: .twoLamps); g.simulate(seconds: 0.1)
        g.state.set(TwoLampsPuzzle.gateFlag)
        var can: [String] = [], best = Float.infinity, wrongBest = Float.infinity, places = 0, reach19: [String] = [], stranded: [String] = [], controls = 0
        for a in 0..<5 { for b in 0..<5 { for d in [[1, 1], [1, 0], [0, 0]] where d == [1, 1] || a == b {
            g.lamps!.load([2, 0, 1, 1, a, b, d[0], d[1], 0]); g.simulate(seconds: 0.05)
            let ground = lampsGround(g, from: SIMD2(0, 22)), box = g.interactables.first { $0.id == TwoLampsPuzzle.lanternName }!; places += ground.count
            var near = Float.infinity, page = false
            controls += lampsWithinReach(g, 1, ground)
            for p in ground where p.y < 13 {
                let eye = SIMD3(p.x, g.scene.groundHeight(x: p.x, z: p.y) + Player.eyeHeight, p.y)
                near = min(near, simd_length(eye - simd_clamp(eye, box.min, box.max))); if simd_length(p - LampsLayout.hull) <= TwoLampsPuzzle.hullReach { page = true }
            }
            let name = "\(a * 2)/\(b * 2)\(d == [1, 1] ? "" : " (\(d[0] + d[1]) lamps in)")"
            if near <= box.reach { can.append(name); best = max(best == .infinity ? 0 : best, near) } else { wrongBest = min(wrongBest, near) }
            if page { reach19.append(name) }
            // Nobody is stranded: the ground reached from the upper point holds both stands, and the foot of each stair.
            for q in [SIMD2<Float>(-7.2, 18), SIMD2(7.2, 18), SIMD2(0, 13), SIMD2(0, 34.5)] where !ground.contains(where: { simd_length($0 - q) < 0.2 }) { stranded.append("\(name): \(q)") }
        } } }
        let right = ["0/4", "2/6", "4/0", "4/8", "6/2", "8/4"]
        check(can.sorted() == right, "lamps: of 35 states of the fog pan, only the six right settings bring anyone within reach of the lantern, from any of the \(places) places tried (\(can.sorted()); a right road comes within \(best) m, any other ground no nearer than \(wrongBest) m; the reach is 1.7)")
        check(reach19.sorted() == right, "lamps: and only they lead to the page in the hull (\(reach19.sorted()))")
        check(stranded.isEmpty && controls == 0, "lamps: no setting cuts off a stand or a stair, and no lamp of the fog pan is offered from a road or a stair's foot (\(stranded.prefix(3)), \(controls))")

        // The first pan: with the gate shut the far stone cannot be left northward; every setting but one ends its road elsewhere.
        var over: [String] = []
        for open in [false, true] { for a in 0..<5 {
            g.state.set(TwoLampsPuzzle.gateFlag, open); g.lamps!.load([a, 0, 1, 1, 1, 2, 0, 0, 0]); g.simulate(seconds: 0.05)
            if lampsGround(g, from: SIMD2(0, 66)).contains(where: { $0.y < 34 }) { over.append("\(a * 2)\(open ? "" : " shut")") }          // (the flood ignores the gate's bars: they are colliders)
        } }
        check(over == ["4 shut", "4"], "lamps: in the first pan only the 4 m road reaches the stair (\(over))")
        // Nobody takes a road from under their own feet: in the first pan some run right beside the point's foot, within reach of the winch.
        for side in [PageAuthor.ilse, .oren] {
            let h = lampsGame(); h.restore(lampsSave(side, lamp: true)); h.travel(to: .twoLamps); h.simulate(seconds: 0.1)
            var offered = 0, close = 0
            for a in 0..<5 {
                h.lamps!.load(side == .oren ? [0, a, 1, 1, 1, 2, 0, 0, 0] : [a, 0, 1, 1, 1, 2, 0, 0, 0]); h.simulate(seconds: 0.05)
                let ground = lampsGround(h, from: SIMD2(0, 66)); offered += lampsWithinReach(h, 0, ground); close += lampsWithinReach(h, 0, ground, asked: false)
            }
            check(offered == 0 && close > 0, "lamps \(side): at all five notches of the first pan no lamp is offered from a road or the stair's foot (\(close) such places have one within arm's reach)")
            // Walked: as found, both lamps in, from the foot onto the road beside it, and a hand put out for the winch.
            h.lamps!.load(side == .oren ? [0, 1, 1, 1, 1, 2, 0, 0, 0] : [1, 0, 1, 1, 1, 2, 0, 0, 0]); h.simulate(seconds: 0.1)
            let s: Float = side == .oren ? 1 : -1, own = side == .oren ? 1 : 0, bot = PlaythroughBot(h)
            h.player.position = SIMD3(0, LampsLayout.foot, 59)
            let on = bot.walk(to: SIMD3(s * 2.4, 0, 59.9), within: 0.4, timeout: 6, straight: true), c = LampsLayout.winch(0, own)
            bot.aim(at: c); bot.tick(); let hovered = h.hovered?.id; h.activate(TwoLampsPuzzle.winch(0, own)); h.simulate(seconds: 0.5)
            let back = bot.walk(to: SIMD3(0, 0, 66), within: 0.6, timeout: 12, straight: false) || { _ = bot.walk(to: SIMD3(0, 0, 59), within: 0.4, timeout: 6, straight: true); return bot.walk(to: SIMD3(0, 0, 66), within: 0.6, timeout: 12, straight: true) }()
            check(on && hovered == nil && h.lamps!.look.pans[0].bothDown && back, "lamps \(side): on the road beside the point the winch offers nothing, the road stays, and the player walks back up (\(on), \(hovered ?? "nothing"), \(back))")
        }
        g.state.set(TwoLampsPuzzle.gateFlag, false); g.lamps!.load([2, 0, 1, 1, 1, 2, 0, 0, 0]); g.simulate(seconds: 0.1)
        let shut = PlaythroughBot(g); g.player.position = SIMD3(0, LampsLayout.foot, 34.9); _ = shut.walk(to: SIMD3(0, 0, 30), within: 0.5, timeout: 6, straight: true)
        check(shut.feet.z > 33.8, "lamps: and there the shut gate stops them (z \(shut.feet.z))")

        // Nothing but a mark ends it: every state of the fog pan with the lantern in the cradle, held for longer than an ending takes.
        for side in [PageAuthor.ilse, .oren] {
            var wrong: [String] = []
            for a in 0..<5 { for b in 0..<5 { for d in [[1, 1], [1, 0], [0, 1]] where d == [1, 1] || a == b {
                let own = side == .oren ? 1 : 0; guard d[own] == 1 else { continue }          // the lamp under the lantern stays in the water
                let h = g; h.state.set(Game.pathOrenFlag, side == .oren); h.state.set(Game.pathIlseFlag, side == .ilse)
                for e in LampEnding.allCases { h.state.set(TwoLampsPuzzle.endFlag(e), false) }
                h.state.set("page_20", false); h.state.set(TwoLampsPuzzle.takenFlag); h.state.set(TwoLampsPuzzle.cradledFlag); h.lamps!.load([2, 0, 1, 1, a, b, d[0], d[1], 0])
                h.player.position = SIMD3(0, LampsLayout.upperTop, 21.6); h.simulate(seconds: 9)
                let want: LampEnding? = d == [1, 1] ? (abs(a - b) % 4 == 0 ? .both : nil) : (side == .oren ? .oren : .ilse)
                if h.lamps!.ending != want { wrong.append("\(a * 2)/\(b * 2) \(d): \(h.lamps!.ending.map { "\($0)" } ?? "none")") }
                if h.offers(TwoLampsPuzzle.winch(1, own)) { wrong.append("the lantern's lamp can be lifted") }
            } } }
            check(wrong.isEmpty, "lamps \(side): with the lantern in the cradle only a swing on a mark ends the game (\(wrong.prefix(4)))")
        }
        // The lantern can be set in the cradle, and lifted out, wherever on its rail that lamp stands.
        for side in [PageAuthor.ilse, .oren] {
            let h = lampsGame(); h.restore(lampsSave(side, lamp: true)); h.travel(to: .twoLamps); let b = LampsBot(h, side, "cradle"); h.state.set(TwoLampsPuzzle.takenFlag)
            for n in 0..<5 {
                h.lamps!.load(side == .oren ? [0, 2, 1, 1, (n + 1) % 5, n, 1, 1, 0] : [2, 0, 1, 1, n, (n + 1) % 5, 1, 1, 0]); h.player.position = SIMD3(b.s * 6.5, LampsLayout.upperTop, 18.4); b.beside()
                b.use(TwoLampsPuzzle.cradleName, says: "Set Maren"); b.use(TwoLampsPuzzle.cradleName, says: "Lift the lantern out")
                if h.lamps!.look.lantern != .hand { b.trouble.append("notch \(n)") }
            }
            check(b.trouble.isEmpty, "lamps \(side): the lantern goes into the cradle and out again at each of the five notches (\(b.trouble.prefix(2)))")
        }
        // Six seconds, not less; and a change before then stops it.
        let h = lampsGame(); h.restore(lampsSave(.oren, lamp: true)); h.travel(to: .twoLamps); h.state.set(TwoLampsPuzzle.takenFlag); h.lamps!.load([0, 2, 1, 1, 1, 1, 1, 1, 0]); h.player.position = SIMD3(0, LampsLayout.upperTop, 21.6); h.simulate(seconds: 0.1)
        h.activate(TwoLampsPuzzle.cradleName); h.simulate(seconds: 5.5); let early = h.lamps!.ending == nil && h.lamps!.look.hold > 0.8
        h.activate(TwoLampsPuzzle.winch(1, 0)); h.simulate(seconds: 0.2); h.activate(TwoLampsPuzzle.cradleName); h.simulate(seconds: 12)
        check(early && h.lamps!.ending == nil && h.lamps!.look.lantern == .hand && h.lamps!.look.hold == 0, "lamps: an ending takes six seconds on the mark, and lifting the lantern out before then stops it")
        // As the player finds it, touching nothing, nothing happens; and the bell tolls only as the water moves it.
        let q = lampsGame(); q.restore(lampsSave(.ilse, lamp: true)); q.travel(to: .twoLamps); q.player.position = SIMD3(0, LampsLayout.upperTop, 21.6); _ = q.drainEvents(); q.simulate(seconds: 20)
        func tolls(_ e: [GameEvent]) -> Int { e.filter { if case .chime(.buoy) = $0 { return true }; return false }.count }
        let quiet = tolls(q.drainEvents()); q.activate(TwoLampsPuzzle.winch(1, 1)); q.simulate(seconds: 20); let soft = tolls(q.drainEvents()), half = q.lamps!.swing
        q.activate(TwoLampsPuzzle.winch(1, 0)); q.lamps!.slide(TwoLampsPuzzle.slider(1, 0), by: -1, click: false); q.simulate(seconds: 12); _ = q.drainEvents(); q.simulate(seconds: 12)
        check(quiet == 0 && soft >= 4 && abs(half - 0.5) < 0.01 && tolls(q.drainEvents()) == 0 && q.lamps!.swing < 0.06, "lamps: the bell is silent untouched, tolls softly with one lamp (\(soft) times in 20 s), and falls silent when two lamps cancel there")
        // A real save, on request (`LAMPS_SAVE=<a copy of save.json>`; read only): it loads, keeps what it had, and with the Chain Lamp lit it can be played to an ending.
        if let path = ProcessInfo.processInfo.environment["LAMPS_SAVE"] {
            guard let data = FileManager.default.contents(atPath: path), let save = try? JSONDecoder().decode(SaveData.self, from: data) else { check(false, "lamps: could not read the save at \(path)"); return }
            let r = lampsGame(); r.restore(save); r.simulate(seconds: 0.5); let side = r.chosenPath ?? .ilse, kept = Set(save.flags).isSubset(of: Set(r.makeSave().flags)), dull = !r.newLensLit
            for f in [ShelfAndDome.liftFlag, ShelfAndDome.readFlag, ShelfAndDome.lampFlag, ShelfAndDome.endFlag] { r.state.set(f) }
            r.shelves?.load(nil); if r.world != .varrow { r.travel(to: .varrow) }; let bot = PlaythroughBot(r); bot.wait(0.3)
            let offered = r.offers(Game.newLensName); r.travel(to: .twoLamps); let b = LampsBot(r, side, "lamps save"); b.play(.both, notchOrder: (1, 3)) { _ in }
            check(kept && dull && offered && r.lamps!.ending == .both && b.trouble.isEmpty, "lamps: the save at LAMPS_SAVE loads with all it had (\(side)'s route), and with the chain lit plays through to an ending (\(b.trouble.prefix(2)))")
        }
    }
}
