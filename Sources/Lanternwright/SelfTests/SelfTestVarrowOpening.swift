import Foundation
import simd

/// F09.8: the Varrow opening (#112 the water to the lens is a barrier only the quay crosses; #113 the stones are off the main route; #114 what to do after the lighthouse is lit).
extension SelfTestRunner {
    func runVarrowOpening() {
        guard name == "all" || name == "varrow-opening" else { return }
        Player.sea = 0          // Varrow's sea; the global is left at the Archive's tide by whichever `Game` ticked last
        let scene = Scene.makeWorld(device: device)
        let t = scene.terrain!
        let a = SIMD2(Layout.causewayStart.x, Layout.causewayStart.z), b = SIMD2(Layout.isletCenter.x, Layout.isletCenter.z)
        // The channel: on the causeway's line the seabed between the shores is at least 1.4 m under the sea at its centre.
        var deepest: Float = 0, deepAt: Float = 0
        for i in 0...200 { let p = a + (b - a) * (Float(i) / 200); let h = t.sampleHeight(x: p.x, z: p.y); if h < deepest { deepest = h; deepAt = Float(i) / 200 * simd_length(b - a) } }
        check(deepest <= -1.4, "varrow opening: the strait is at least 1.4 m deep at its centre (\(String(format: "%.2f", deepest)) m at \(Int(deepAt)) m from the landing)")
        // No ford anywhere: flood the ground a player can wade (not deeper than 0.4 m under the sea) from the causeway's landing; the islet must stay out of reach.
        let lo = SIMD2<Float>(-260, -400), hi = SIMD2<Float>(200, -190), cell: Float = 3
        let nx = Int((hi.x - lo.x) / cell) + 1, nz = Int((hi.y - lo.y) / cell) + 1
        func wadeable(_ i: Int, _ j: Int) -> Bool { t.sampleHeight(x: lo.x + Float(i) * cell, z: lo.y + Float(j) * cell) > Player.sea + Player.minGround }
        func index(_ p: SIMD2<Float>) -> (Int, Int) { (Int(((p.x - lo.x) / cell).rounded()), Int(((p.y - lo.y) / cell).rounded())) }
        func flood(from start: SIMD2<Float>) -> (Set<Int>, Bool) {
            var seen = Set<Int>(), stack = [index(start)], reachedIslet = false
            let (ti, tj) = index(b)
            while let (i, j) = stack.popLast() {
                guard i >= 0, j >= 0, i < nx, j < nz, wadeable(i, j), seen.insert(j * nx + i).inserted else { continue }
                if abs(i - ti) <= 2 && abs(j - tj) <= 2 { reachedIslet = true }
                for di in -1...1 { for dj in -1...1 where di != 0 || dj != 0 { stack.append((i + di, j + dj)) } }
            }
            return (seen, reachedIslet)
        }
        let (reach, islet) = flood(from: a)
        check(reach.count > 500 && !islet, "varrow opening: no wadeable ford: from the north landing a player can wade over \(reach.count) cells of the shore (3 m grid) but never reaches the islet's lens (reached: \(islet))")
        // Mutation: with the strait left as it was (a 0.4 m wading limit lowered to a shoal), the same flood reaches the islet.
        let shoal = Player.minGround - 2.4
        func wadeShoal(_ i: Int, _ j: Int) -> Bool { t.sampleHeight(x: lo.x + Float(i) * cell, z: lo.y + Float(j) * cell) > shoal + Player.sea }
        var sSeen = Set<Int>(), sStack = [index(a)], sReached = false
        let (ti, tj) = index(b)
        while let (i, j) = sStack.popLast() {
            guard i >= 0, j >= 0, i < nx, j < nz, wadeShoal(i, j), sSeen.insert(j * nx + i).inserted else { continue }
            if abs(i - ti) <= 2 && abs(j - tj) <= 2 { sReached = true }
            for di in -1...1 { for dj in -1...1 where di != 0 || dj != 0 { sStack.append((i + di, j + dj)) } }
        }
        check(sReached, "varrow opening mutation: if a player could wade 2.8 m (the old shoal was under that) the flood WOULD reach the islet, so the check can fail")
        // The quay still crosses: with the causeway up a bot walks from the landing to the lens; before, it cannot.
        let g = Game(scenes: [.varrow: Scene.makeWorld(device: device)])
        g.restorePage(1); g.simulate(seconds: 0.2)
        let landing = SIMD3(Layout.causewayStart.x, 0, Layout.causewayStart.z), lens = SIMD3(Layout.isletCenter.x, 0, Layout.isletCenter.z + 6)
        g.player = Player(position: SIMD3(landing.x, g.scene.groundHeight(x: landing.x, z: landing.z), landing.z), yaw: 0)
        let bot = PlaythroughBot(g); bot.wait(0.3)
        let before = bot.walk(to: lens, within: 4, timeout: 60, straight: true)
        check(!before, "varrow opening: before the causeway is up the bot walking straight at the lens does not get there (ended \(Int(bot.feet.x)), \(Int(bot.feet.z)))")
        g.state.set("causewayUp"); g.scene.walkables[g.scene.causewayIndex!].enabled = true
        g.player = Player(position: SIMD3(landing.x, g.scene.groundHeight(x: landing.x, z: landing.z), landing.z), yaw: 0)
        bot.forgetStray(); bot.wait(0.3)
        let after = bot.walk(to: lens, within: 4, timeout: 120, straight: true)
        check(after, "varrow opening: with the causeway up the bot walks across to the lens (ended \(Int(bot.feet.x)), \(Int(bot.feet.z)))")
        // #113: the order is the quay, "it does not rise", then the search. A fresh game: the stones ring but do not wake; the quay's own lamp is dark and says the quay is not raised; standing at the quay
        // wakes the stones; solving them lights the quay's lamp.
        var clock = 50_000.0
        func item(_ g: Game, _ n: String) -> DrawItem? { g.scene.items.first { $0.name == n } }
        func adv(_ g: Game, _ seconds: Float) { for _ in 0..<Int(seconds * 60) { clock += 1.0 / 60; g.advance(now: clock, input: InputState()) } }          // render frames: the game's syncs (note, lamp, quay) run there
        let fresh = Game(scenes: [.varrow: Scene.makeWorld(device: device)])
        adv(fresh, 0.2)
        fresh.activate("stone_tide")
        check(!fresh.state.has("lit_tide") && fresh.state.has(Notebook.struckFlag(.tide)) && !fresh.state.has(Game.quaySeenFlag), "varrow opening: before the quay has been seen the tide stone rings (and the Notebook hears it) but does not wake")
        fresh.activate("stone_wind"); fresh.activate("stone_tide"); fresh.activate("stone_summit"); fresh.simulate(seconds: 3)
        check(!fresh.state.has("solved") && !fresh.state.has("lit_wind"), "varrow opening: the three stones struck in the right order from the start solve nothing")
        let lamp0 = fresh.scene.items.first { $0.name == QuayMarker.lampName }!.uniforms.emissive.w
        check(lamp0 > 0.3 && lamp0 < QuayMarker.lit * 0.75 && fresh.interactables.first { $0.id == QuayMarker.interactableName }?.enabled == true && fresh.interactables.first { $0.id == QuayMarker.interactableName }?.prompt == "The quay is not raised", "varrow opening: the quay's lamp holds an ember (not dark, not lit) and its prompt says the quay is not raised")
        let qs = Layout.causewayStart
        fresh.player = Player(position: SIMD3(qs.x, fresh.scene.groundHeight(x: qs.x, z: qs.z), qs.z + 6), yaw: 0)
        adv(fresh, 0.3)
        check(!fresh.state.has(Game.quaySeenFlag), "varrow opening: standing at the unfinished quay wakes nothing (F12.7)")
        fresh.activate(QuayMarker.interactableName)
        check(fresh.state.has(Game.quaySeenFlag) && fresh.banner == Story.quayLampAfterStrikeLine, "varrow opening: touching the quay's lamp wakes the stones: \"\(fresh.banner ?? "")\"")
        for id in LighthousePuzzle.order { fresh.activate("stone_\(id.name)"); fresh.simulate(seconds: 0.7) }
        adv(fresh, LighthousePuzzle.Timing.total + 1)
        check(fresh.state.has("solved") && fresh.state.has("causewayUp"), "varrow opening: after the quay, the stones solve the puzzle as before and the causeway rises")
        check((fresh.scene.items.first { $0.name == QuayMarker.lampName }?.uniforms.emissive.w ?? 0) > 1 && fresh.interactables.first { $0.id == QuayMarker.interactableName }?.enabled == false, "varrow opening: the quay's lamp is lit once the quay is up")
        let kept = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); kept.restore(fresh.makeSave()); adv(kept, 0.2)
        check(kept.state.has(Game.quaySeenFlag), "varrow opening: a save keeps that the quay has been seen")

        // F11 B2 (#121): one or two stones struck early light nothing; the same stone struck again and again lights nothing; the third DIFFERENT stone does.
        let rg = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(rg, 0.2)
        for _ in 0..<3 { rg.activate("stone_\(LighthousePuzzle.order[0].name)"); adv(rg, 0.3) }
        check(rg.varrowGuide == nil && rg.guideFlare == 1, "guide restraint: one stone struck three times lights nothing")
        rg.activate("stone_\(LighthousePuzzle.order[1].name)"); adv(rg, 0.3)
        check(rg.varrowGuide == nil && rg.guideFlare == 1, "guide restraint: the second stone lights nothing")
        rg.activate("stone_\(LighthousePuzzle.order[2].name)"); adv(rg, 0.3)
        check(rg.varrowGuide != nil && rg.banner == Story.earlyStrikeLightLine, "guide restraint: the third stone lights the way, and the line says so")
        // ...and neither the light's 60 s nor any other clock runs while the journal, the feedback box or a menu is open.
        for (what, stop) in [("journal", { (g: Game, on: Bool) in g.journal.isOpen = on }), ("feedback box or menu", { (g: Game, on: Bool) in g.uiPaused = on })] {
            let pg = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(pg, 0.2)
            for id in LighthousePuzzle.order { pg.activate("stone_\(id.name)"); adv(pg, 0.3) }
            var t = 9000.0
            func frames(_ seconds: Float) { for _ in 0..<Int(seconds * 20) { t += 0.05; pg.advance(now: t, input: InputState()) } }
            frames(0.2)
            let clock = pg.time, banner = pg.banner, light = pg.varrowGuide
            stop(pg, true); frames(Game.quayHintSeconds + 10)
            check(pg.time == clock && pg.banner == banner && light != nil && pg.varrowGuide == light, "clocks stopped (\(what)): \(Int(Game.quayHintSeconds) + 10) s pass and the game time, the banner and the guide light are as they were")
            stop(pg, false); frames(2)
            check(pg.time > clock + 1.5 && pg.varrowGuide != nil, "clocks stopped (\(what)): closed again, time runs on and the light is still there")
        }

        // ...but a lens crossing under way when a panel opens still finishes (a frozen fade would leave a white screen over the panel).
        for (what, stop) in [("journal", { (g: Game, on: Bool) in g.journal.isOpen = on }), ("feedback box or menu", { (g: Game, on: Bool) in g.uiPaused = on })] {
            let fg = Game(scenes: [.varrow: Scene.makeWorld(device: device), .glassWood: GlassWood.build(device: device)]); adv(fg, 0.2)
            var t = 12000.0
            func frames(_ seconds: Float) { for _ in 0..<Int(seconds * 20) { t += 0.05; fg.advance(now: t, input: InputState()) } }
            frames(0.1); fg.fadeThrough(to: .glassWood); frames(Game.fadeOutSeconds - 0.1)
            let white = fg.whiteout
            stop(fg, true); frames(Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 1)
            check(white > 0.8 && fg.whiteout == 0 && !fg.isTraveling && fg.world == .glassWood, "clocks stopped (\(what)) mid-crossing: the fade from white \(white) finishes and the player arrives (whiteout \(fg.whiteout))")
            let after = fg.time; frames(2)
            check(fg.time == after, "clocks stopped (\(what)): once arrived, the clocks are stopped")
        }

        // B7 (Q106): a stone struck before the quay was seen lights a guide light toward the quay (and flares it); it keeps ahead of the player, parks at the quay's start and is gone once the quay is seen.
        let qh = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(qh, 0.2)
        let hill = SIMD2(Layout.lighthouse.x, Layout.lighthouse.z + 8)
        qh.player = Player(position: SIMD3(hill.x, qh.scene.groundHeight(x: hill.x, z: hill.y), hill.y), yaw: 0); adv(qh, 0.3)
        let quayXZ = SIMD2(Layout.causewayStart.x, Layout.causewayStart.z)
        check(qh.varrowGuide == nil, "quay hint: with no stone struck there is no light on Varrow")
        for id in LighthousePuzzle.order { qh.activate("stone_\(id.name)") }; adv(qh, 0.3)
        check(qh.varrowGuide != nil && qh.guideFlare > 1 && !qh.state.has(Game.quaySeenFlag), "quay hint: all three stones struck before the quay light a guide light and flare it")
        let qnet = Layout.Navigation.active(for: .varrow)!, qwalk = qnet.route(from: hill, to: quayXZ), qpath = GuidePath(qwalk + [quayXZ])
        var qprev: Float = 0, qok = true
        for q in qwalk { qh.player.position = SIMD3(q.x, qh.scene.groundHeight(x: q.x, z: q.y), q.y); adv(qh, 0.6); if let v = qh.varrowGuide { let s2 = qpath.progress(of: v); qok = qok && s2 >= qprev - 0.05; qprev = s2 } else if !qh.state.has(Game.quaySeenFlag) { qok = false } }
        check(qok, "quay hint: walking the way the light only ever goes forward")
        adv(qh, 12)
        check(!qh.state.has(Game.quaySeenFlag) && qh.varrowGuide != nil, "quay hint: at the quay, lamp untouched, the stones still sleep and the light waits")
        qh.activate(QuayMarker.interactableName); adv(qh, 0.3)
        check(qh.state.has(Game.quaySeenFlag) && qh.varrowGuide == nil, "quay hint: the lamp touched, the light is gone")

        // B8 (Q132, Q133): a stone struck too early says so once (first strike, third strike, and after a long gap), in words that name neither the quay nor a stone; the lamp holds an ember that is above dark and below lit;
        // the shore's edge counts as having seen the quay; the lamp's prompt shows from where the guide light parks.
        let eh = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(eh, 0.2)
        for line in [Story.earlyStrikeLine, Story.earlyStrikeLightLine] {
            let w = line.lowercased()
            check(!w.contains("quay") && StoneID.allCases.allSatisfy { !w.contains("\($0)") } && line.count < 200, "quay hint: an early-strike line names neither the quay nor a stone and is short (\(line))")
        }
        check(!Story.earlyStrikeLine.lowercased().contains("a light") && Story.earlyStrikeLightLine.lowercased().contains("a light"), "quay hint: only the line said with the light up speaks of a light")
        let order = LighthousePuzzle.order.map { "stone_\($0.name)" }
        eh.activate(order[0]); check(eh.banner == Story.earlyStrikeLine, "quay hint: the first early strike says it rang and did not take")
        adv(eh, 13); eh.activate(order[1])
        check(eh.banner == nil, "quay hint: the second early strike, soon after, is quiet")
        eh.activate(order[2]); check(eh.banner == Story.earlyStrikeLightLine && eh.earlyStrikes == 3, "quay hint: the third stone says it again, now with the light")
        adv(eh, 13); eh.activate(order[0]); check(eh.banner == nil, "quay hint: a fourth strike within the gap is quiet")
        adv(eh, Game.earlyLineGap + 1); eh.activate(order[0]); check(eh.banner == Story.earlyStrikeLightLine, "quay hint: after a long gap the line is said again")
        func lampGlow(_ g: Game) -> Float { g.scene.items.first { $0.name == QuayMarker.lampName }?.uniforms.emissive.w ?? -1 }
        var lo2: Float = 99, hi2: Float = -99
        for _ in 0..<(8 * 60) { adv(eh, 1.0 / 60); let w = lampGlow(eh); lo2 = min(lo2, w); hi2 = max(hi2, w) }
        check(lo2 > 0.3 && hi2 < QuayMarker.lit * 0.75 && hi2 - lo2 > 0.2, "quay hint: before the quay is up the lamp holds a slow ember, above dark and well below lit (\(lo2)...\(hi2) of \(QuayMarker.lit))")
        let shore = SIMD2<Float>(-35, -247)
        eh.player = Player(position: SIMD3(shore.x, eh.scene.groundHeight(x: shore.x, z: shore.y), shore.y), yaw: 0); adv(eh, 0.3)
        check(eh.banner == Story.quayShoreLine && !eh.state.has(Game.quaySeenFlag), "quay hint: a player at the nearest water's edge (\(String(format: "%.1f", simd_length(shore - quayXZ))) m from the quay's start) is told of the lamp, and nothing wakes")
        let lampBox = eh.interactables.first { $0.id == QuayMarker.interactableName }!
        let parkEye = SIMD3(quayXZ.x, eh.scene.groundHeight(x: quayXZ.x, z: quayXZ.y) + Player.eyeHeight, quayXZ.y), lampMid = (lampBox.min + lampBox.max) * 0.5
        check(Interaction.pick(origin: parkEye, dir: simd_normalize(lampMid - parkEye), in: eh.interactables)?.id == QuayMarker.interactableName, "quay hint: the lamp's prompt shows from where the guide light parks (\(String(format: "%.1f", simd_length(lampMid - parkEye))) m from the eye)")
        eh.state.set("causewayUp"); adv(eh, 0.3)
        check(abs(lampGlow(eh) - QuayMarker.lit) < 0.01, "quay hint: once the quay is up the lamp is lit")

        // B9 (Q135), F12.7 (#142): walking up to the quay says, once, where to look, and wakes nothing; touching the lamp wakes the stones. Not said on a restore that has already woken them.
        let shoreWords = Story.quayShoreLine.lowercased()
        check(!shoreWords.contains("stone") && !shoreWords.contains("order") && shoreWords.contains("lamp") && Story.quayShoreLine.count < 120 && Story.quayLampAfterStrikeLine.count < 150 && Story.quayLampAfterStrikeLine.hasPrefix(Story.quayLampLine) && Story.quayLampAfterStrikeLine.contains("listening") && !Story.quayLampLine.lowercased().contains("stone"), "quay: the shore line points at the lamp and names no stone; only the after-a-strike lamp line says the stones are listening")
        func atQuay(_ g: Game) { g.player = Player(position: SIMD3(shore.x, g.scene.groundHeight(x: shore.x, z: shore.y), shore.y), yaw: 0) }          // at the water's edge (F14.2)
        // F14.2 (#161): walked down from the lighthouse, the line waits for the water: not at the note's place, and first within 6 m of water that cannot be waded.
        let wk = Game(scenes: [.varrow: Scene.makeWorld(device: device)]), wb = PlaythroughBot(wk); atHill(wk)
        let noted = SIMD3<Float>(-33.7, 0, -201.4), reachedNote = wb.walk(to: noted, within: 0.6, timeout: 200), quietThere = wk.banner == nil
        var saidAt: SIMD2<Float>?
        for _ in 0..<(60 * 60) where saidAt == nil { let d = shore - SIMD2(wb.feet.x, wb.feet.z); if simd_length(d) < 0.4 { break }; wk.player.yaw = atan2(d.x, -d.y); var i = InputState(); i.move = SIMD2(0, 1); wb.tick(i); if wk.banner == Story.quayShoreLine { saidAt = SIMD2(wb.feet.x, wb.feet.z) } }
        var deep: Float = 99
        if let s = saidAt { for k in 0..<720 { let a = Float(k) / 360 * .pi; var r: Float = 0; while r < deep { if wk.scene.groundHeight(x: s.x + cos(a) * r, z: s.y + sin(a) * r) - Player.sea < Player.minGround { deep = r }; r += 0.1 } } }
        check(reachedNote && quietThere && saidAt != nil && deep <= 6, "quay: on the walk down nothing is said at #161's place, and the water is called too deep only \(String(format: "%.1f", deep)) m from water that cannot be waded (at \(saidAt.map { "\($0)" } ?? "never"))")
        // F14.1 (#160, #162): until it is touched the mooring lamp is the brightest on the island and is seen from the top of the path; touched, it rests.
        let call = Game(scenes: [.varrow: Scene.makeWorld(device: device)])
        func post(_ g: Game) -> DrawItem { g.scene.items.first { $0.name == QuayMarker.postLampName }! }
        let crest = SIMD2<Float>(-30.3, -59), eyeUp = SIMD3(crest.x, call.scene.groundHeight(x: crest.x, z: crest.y) + Player.eyeHeight, crest.y), lampAt = QuayMarker.postLanternPosition(terrain: t), toLamp = lampAt - eyeUp
        call.player = Player(position: eyeUp - SIMD3(0, Player.eyeHeight, 0), yaw: 0); adv(call, 0.3)
        let others = call.scene.items.filter { $0.name.hasPrefix(LanternChain.coreName) || $0.name == QuayMarker.lampName }.map(\.uniforms.emissive.w).max() ?? 99
        let across = post(call).uniforms.model.columns.0.x * QuayMarker.glassRadius * 2 / simd_length(toLamp), sightLine = InteractableAudit.cast(scene: call.scene, origin: eyeUp, dir: simd_normalize(toLamp), maxT: simd_length(toLamp) - 4, includeHidden: false)
        check(post(call).uniforms.emissive.w > others * 1.5 && across > 0.012 && sightLine == nil, "quay: from the crest of the path the untouched mooring lamp is in plain sight, \(String(format: "%.1f", post(call).uniforms.emissive.w)) against the next brightest lamp's \(others), and \(String(format: "%.1f", across * 180 / .pi)) degrees across (\(sightLine?.item ?? "clear"))")
        call.player = Player(position: SIMD3(shore.x, 0, shore.y), yaw: 0); adv(call, 0.3)
        let near = post(call).uniforms.model.columns.0.x
        call.activate(QuayMarker.postInteractableName); adv(call, 0.3)
        let woken = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); woken.restore(call.makeSave()); adv(woken, 0.3)
        check(near < 1.3 && call.state.has(Game.quaySeenFlag) && post(call).uniforms.emissive.w == QuayMarker.postLampGlow && woken.state.has(Game.quaySeenFlag) && post(woken).uniforms.emissive.w == QuayMarker.postLampGlow, "quay: at the shore it is the glass in its cage (\(near) x); touched, it wakes the stones and rests, and a save of that stays so")
        func atHill(_ g: Game) { g.player = Player(position: SIMD3(hill.x, g.scene.groundHeight(x: hill.x, z: hill.y), hill.y), yaw: 0) }
        let w1 = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(w1, 0.2); atHill(w1); adv(w1, 0.3)
        let s0 = w1.bannerSerial
        check(w1.banner == nil && !w1.state.has(Game.quaySeenFlag), "quay: away from the quay nothing is said")
        atQuay(w1); adv(w1, 0.3)
        check(w1.banner == Story.quayShoreLine && w1.bannerSerial == s0 + 1 && !w1.state.has(Game.quaySeenFlag), "quay: walking up says where to look, and wakes nothing (\"\(w1.banner ?? "")\")")
        adv(w1, 30); atHill(w1); adv(w1, 0.3); atQuay(w1); adv(w1, 0.3)
        check(w1.banner == nil && w1.bannerSerial == s0 + 1, "quay: the line fades, and going away and coming back says nothing more")
        w1.activate(order[0]); w1.simulate(seconds: 0.7)
        check(!w1.state.has("lit_tide") && w1.earlyStrikes == 1, "quay: a stone struck after only walking up does not wake")
        adv(w1, 30); let s1 = w1.bannerSerial
        w1.activate(QuayMarker.interactableName)
        check(w1.state.has(Game.quaySeenFlag) && w1.banner == Story.quayLampAfterStrikeLine && w1.bannerSerial == s1 + 1, "quay: after an early strike, the lamp wakes the stones and says they are listening")
        w1.activate(QuayMarker.interactableName)
        check(w1.banner == Story.quayLampLine, "quay: touched again, the lamp says only its own line")
        w1.activate(order[0]); w1.simulate(seconds: 0.7)
        check(w1.state.has("lit_tide") && w1.earlyStrikes == 1, "quay: and a stone struck now wakes")
        let w2 = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(w2, 0.2); atHill(w2); adv(w2, 0.3)
        w2.activate(QuayMarker.interactableName)
        check(w2.state.has(Game.quaySeenFlag) && w2.banner == Story.quayLampLine, "quay: the lamp touched with no early strike names no stone")
        atQuay(w2); adv(w2, 0.3)
        check(w2.banner == Story.quayLampLine, "quay: and walking about the quay afterwards adds nothing")
        var sawEarly = false
        for o in order { w2.activate(o); w2.simulate(seconds: 0.7); sawEarly = sawEarly || w2.banner == Story.earlyStrikeLine }
        check(w2.state.has("lit_tide") && w2.state.has("lit_wind") && w2.earlyStrikes == 0 && !sawEarly, "quay: the stones struck after the lamp wake, and the early-strike line never appears")
        let r1 = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(r1, 0.2); r1.activate(order[0])
        let r2 = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); r2.restore(r1.makeSave()); atQuay(r2); adv(r2, 0.3)
        r2.activate(QuayMarker.postInteractableName)
        check(r2.state.has(Game.quaySeenFlag) && r2.banner == Story.quayLampAfterStrikeLine, "quay: struck early, quit and resumed, the post lantern wakes the stones and still says they are listening")
        check(!r2.offers(QuayMarker.interactableName) && !r2.offers(QuayMarker.postInteractableName), "quay: once the stones are awake neither lamp offers a prompt")
        let post = r2.interactables.first { $0.id == QuayMarker.postInteractableName }!, mid = (post.min + post.max) * 0.5
        let edge = SIMD2(mid.x + 0.5, mid.z + 3), eye = SIMD3(edge.x, r2.scene.groundHeight(x: edge.x, z: edge.y) + Player.eyeHeight, edge.y)
        check(Interaction.pick(origin: eye, dir: simd_normalize(mid - eye), in: r2.interactables)?.id == QuayMarker.postInteractableName, "quay: the post lantern's prompt shows to a player at the water's edge")
        let w3 = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); w3.restore(w2.makeSave()); atHill(w3); adv(w3, 0.5)
        check(w3.state.has(Game.quaySeenFlag) && w3.banner == nil && w3.bannerSerial == 0, "quay: a save that has woken the stones stays woken, even far from the quay")
        atQuay(w3); adv(w3, 0.5)
        check(w3.banner == nil && w3.bannerSerial == 0, "quay: and says nothing at load or when it then walks up (banner \(w3.banner ?? "nil"))")
        // Q135: where the 28 m radius can fire. Along the walking route (dock, dock shore, tide, wind, summit stones, lighthouse) the nearest approach to the quay's start, then the three stones and the dock themselves.
        let rt = Layout.lanternPath.map { SIMD2($0.x, $0.z) }
        func segDist(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { let ab = b - a, t = max(0, min(1, simd_dot(p - a, ab) / simd_dot(ab, ab))); return simd_length(p - (a + ab * t)) }
        let routeMin = zip(rt, rt.dropFirst()).map { segDist(quayXZ, $0, $1) }.min() ?? 0
        let landmarks: [(String, SIMD3<Float>)] = [("dock end", Layout.dockEnd), ("tide stone", Layout.tideStone), ("wind stone", Layout.windStone), ("summit stone", Layout.summitStone), ("lighthouse", Layout.lighthouse)]
        let nearest = landmarks.map { (n: $0.0, d: simd_length(SIMD2($0.1.x, $0.1.z) - quayXZ)) }.min { $0.d < $1.d }!
        check(routeMin > Game.quayShoreRadius * 5 && nearest.d > Game.quayShoreRadius * 5, "quay: the radius (\(Int(Game.quayShoreRadius)) m) cannot fire from the dock, the stones or the lighthouse: the walking route comes no nearer than \(String(format: "%.1f", routeMin)) m to the quay's start, the nearest landmark is the \(nearest.n) at \(String(format: "%.1f", nearest.d)) m")
        // A12 (Q140, Q141, Q142): the quay is findable from the water's edge (the piles), the screenshot state for the early strike runs the game's own sync, and Varrow's guide light is big enough to find by day.
        let piles = QuayMarker.piles(terrain: t), planA = PuzzleProps.causewayPlan(terrain: t), acrossA = SIMD2(planA.dir.y, -planA.dir.x)
        let offAxis = piles.map { abs(simd_dot($0.pos - planA.start, acrossA)) }
        check(piles.count == 2 * QuayMarker.pileTops.count && offAxis.min()! > 2.0 && offAxis.max()! < 2.9, "quay marker: \(piles.count) piles in two rows flanking the causeway, \(String(format: "%.2f", offAxis.min()!))-\(String(format: "%.2f", offAxis.max()!)) m off its axis (the slabs are 3.7 m wide, so the raised causeway runs between them)")
        var clear = true
        for k in 0..<PuzzleProps.slabCount { for q in piles { clear = clear && simd_length(q.pos - planA.center(k)) > 2.0 } }
        check(clear, "quay marker: no pile stands within 2 m of a slab's centre")
        let shoreD = QuayMarker.shoreDistance(terrain: t)
        check(abs(shoreD - 22.0) < 3 && piles.filter { $0.pair == 0 }.allSatisfy { simd_length($0.pos - shore) < 9 }, "quay marker: the waterline meets the causeway axis \(String(format: "%.1f", shoreD)) m from its start and the first pair is within 9 m of the nearest wadeable shore point")
        let heights = (0..<QuayMarker.pileTops.count).map { QuayMarker.pileTops[$0] }
        check(heights == heights.sorted(by: >) && heights.first! >= 2.4 && heights.last! < 1.0, "quay marker: the piles step down into the water from \(heights.first!) m to \(heights.last!) m over the sea (unfinished, not a finished quay)")
        let ahead = piles.filter { $0.pair >= 1 }, toward = ahead.map { atan2($0.pos.x - shore.x, -($0.pos.y - shore.y)) }, pileDist = piles.map { simd_length($0.pos - shore) }
        check(toward.allSatisfy { abs($0) < 0.75 } && pileDist.max()! > 22 && pileDist.max()! < 40, "quay marker: from the shore point facing north every pile past the first pair is within \(String(format: "%.0f", (toward.map { abs($0) }.max()!) * 180 / .pi)) degrees of the view's centre (the first pair, 3 m off, is at the frame's edges) and the farthest is \(String(format: "%.0f", pileDist.max()!)) m away")
        check(piles.filter { $0.mooring }.count == 1 && item(eh, QuayMarker.pilesName) != nil && (item(eh, QuayMarker.postLampName)?.uniforms.emissive.w ?? 0) > 0.5 && (item(eh, QuayMarker.postLampName)?.uniforms.emissive.w ?? 9) < QuayMarker.lit, "quay marker: one mooring post carries a caged lantern that burns below the lit lamp, beside the piles")
        check(QuayMarker.interactable(scene: eh.scene).id == "quay_lamp" && QuayMarker.interactable(scene: eh.scene).prompt == "The quay is not raised", "quay marker: the lamp keeps its interactable and its prompt")
        let early = Screenshot.applyState("earlystrike", scenes: [.varrow: Scene.makeWorld(device: device)])!
        check(early.earlyStrikes == 3 && early.varrowGuide != nil && !early.state.has(Game.quaySeenFlag) && early.banner != nil, "screenshot state earlystrike: all three stones struck, the game's own sync has the guide light up, the quay still unseen and the banner showing")
        let earlyLamp = early.scene.items.first { $0.name == QuayMarker.lampName }!.uniforms.emissive.w
        check(earlyLamp > 0.3 && earlyLamp < QuayMarker.lit * 0.75, "screenshot state earlystrike: the lamp is on its ember (\(earlyLamp))")
        let laterG = Screenshot.applyState("earlystrikelater", scenes: [.varrow: Scene.makeWorld(device: device)])!
        check(laterG.varrowGuide != nil && laterG.guideFlare == 1, "screenshot state earlystrikelater: six seconds on, the guide light is still up and its flare is over")
        check(GuideLanterns.varrowOrb * 2 >= 0.4 && GuideLanterns.varrowRing * 2 >= 0.9 && GuideLanterns.varrowRing * 2 / 0.26 > 3, "guide light: Varrow's is an orb \(GuideLanterns.varrowOrb * 2) m across with rings \(GuideLanterns.varrowRing * 2) m across, over 3 times the old 0.26 m lantern")

        // #114: with the quay up, a guide light leads to Oren's lens and parks there; it stays when the player turns round, and goes when the lens has been touched.
        let vg = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(vg, 0.2)
        check(vg.varrowGuide == nil && item(vg, GuideLanterns.lanternName)?.hidden == true, "varrow guide: before the quay is up there is no guide light on Varrow")
        vg.state.set("causewayUp"); vg.state.set("solved")
        let lensXZ = SIMD2(PuzzleProps.lensRestPosition.x, PuzzleProps.lensRestPosition.z + 2.5)
        let net = Layout.Navigation.active(for: .varrow)!
        let spot = SIMD2(Layout.lighthouse.x, Layout.lighthouse.z)
        vg.player = Player(position: SIMD3(spot.x, vg.scene.groundHeight(x: spot.x, z: spot.y), spot.y + 8), yaw: 0); adv(vg, 0.3)
        check(vg.varrowGuide != nil && item(vg, GuideLanterns.lanternName)?.hidden == false, "varrow guide: with the quay up the light appears ahead of the player")
        let walk = net.route(from: SIMD2(vg.player.position.x, vg.player.position.z), to: lensXZ)
        var guideOK = true, prevS: Float = 0; let along = GuidePath(walk)
        for q in walk { vg.player.position = SIMD3(q.x, vg.scene.groundHeight(x: q.x, z: q.y), q.y); adv(vg, 0.6); let s2 = along.progress(of: vg.varrowGuide!); guideOK = guideOK && s2 >= prevS - 0.05; prevS = s2 }
        adv(vg, 25)
        check(guideOK && simd_length(vg.varrowGuide! - lensXZ) < 0.6, "varrow guide: walking the route it only ever goes forward and parks at the lens (\(String(format: "%.1f", simd_length(vg.varrowGuide! - lensXZ))) m off)")
        let parkedAt = vg.varrowGuide!; var drift: Float = 0
        for k in 0..<20 { let q = k % 2 == 0 ? spot : lensXZ + SIMD2(0, 4); vg.player.position = SIMD3(q.x, vg.scene.groundHeight(x: q.x, z: q.y), q.y); adv(vg, 1); drift = max(drift, simd_length(vg.varrowGuide! - parkedAt)) }
        check(drift < 0.1, "varrow guide: the player turns round and walks away and back for 20 s: the light stays within 0.1 m of the lens (\(String(format: "%.3f", drift)) m)")
        // B10 (Q142): the slow bob. Heights are read off the drawn lantern over 20 s (two and a half periods) and held to fixed numbers, not to the constants.
        var bobLo = Float.infinity, bobHi = -Float.infinity, ups: [Float] = [], above: Bool?          // nil: the first sample is no crossing
        for _ in 0..<1200 {
            adv(vg, 1.0 / 60)
            let at = item(vg, GuideLanterns.lanternName)!.uniforms.model.columns.3
            let h = at.y - vg.scene.groundHeight(x: at.x, z: at.z)
            bobLo = min(bobLo, h); bobHi = max(bobHi, h)
            if h > 1.5 && above == false { ups.append(vg.time) }
            above = h > 1.5
        }
        let period = ups.count > 1 ? (ups.last! - ups.first!) / Float(ups.count - 1) : 0
        check(abs(bobLo - 1.25) < 0.01 && abs(bobHi - 1.75) < 0.01 && abs(period - 7.85) < 0.1, "varrow guide: the light bobs between \(String(format: "%.2f", bobLo)) and \(String(format: "%.2f", bobHi)) m over the ground, once in \(String(format: "%.2f", period)) s")
        // At the bottom of that bob, nothing of the orb and rings reaches the ground, a slab or the sea on any walk it takes (to the lens over the raised causeway, and to the quay).
        let mesh = item(vg, GuideLanterns.lanternName)!.mesh
        let half = max(mesh.boundsMax.x, mesh.boundsMax.z, -mesh.boundsMin.x, -mesh.boundsMin.z)
        let ground = Scene.makeWorld(device: device)
        let quayStart = SIMD2(Layout.causewayStart.x, Layout.causewayStart.z)
        var clearance = Float.infinity, clearAt = SIMD2<Float>.zero
        for (to, causeway) in [(lensXZ, true), (quayStart, false)] {
            ground.walkables[ground.causewayIndex!].enabled = causeway
            for from in Layout.route.map({ SIMD2($0.x, $0.z) }) + [spot + SIMD2(0, 8)] {
                let path = GuidePath(net.route(from: from, to: to) + [to])
                for s in stride(from: Float(0), through: path.length, by: 0.25) {
                    let p = path.point(at: s)
                    var floor: Float = 0          // the sea's still level
                    for i in -2...2 { for j in -2...2 { let q = p + SIMD2(Float(i), Float(j)) * (half / 2); floor = max(floor, ground.groundHeight(x: q.x, z: q.y)) } }
                    let c = ground.groundHeight(x: p.x, z: p.y) + bobLo + mesh.boundsMin.y - floor
                    if c < clearance { clearance = c; clearAt = p }
                }
            }
        }
        check(clearance > 0.1, "varrow guide: at the bottom of the bob the underside stays \(String(format: "%.2f", clearance)) m clear of ground, slab and sea on both walks (closest at \(Int(clearAt.x)), \(Int(clearAt.y)))")
        vg.state.set("lensTouched"); adv(vg, 0.3)
        check(vg.varrowGuide == nil && item(vg, GuideLanterns.lanternName)?.hidden == true, "varrow guide: the lens touched, the light is gone")

        // #114: the first note on the door, Ilse's two lines; the return note takes over once the player is back through the lens.
        let nf = Game(scenes: [.varrow: Scene.makeWorld(device: device)]); adv(nf, 0.2)
        check(item(nf, DoorNote.firstItemName)?.hidden == false && nf.interactables.first { $0.id == DoorNote.firstItemName }?.enabled == true && item(nf, DoorNote.itemName)?.hidden == true, "varrow opening: in a new game the first note is on the door and the return note is not")
        nf.activate(DoorNote.firstItemName)
        check(nf.reading == Story.doorNoteFirst && Story.doorNoteFirst.split(separator: "\n").count == 2 && !Story.doorNoteFirst.lowercased().contains("stone") && nf.story.notes == ["door_note_first"], "varrow opening: reading it shows Ilse's two lines on the card (no stone named) and logs it: \"\(Story.doorNoteFirst.replacingOccurrences(of: "\n", with: " / "))\"")
        nf.putAwayReading(); nf.state.set("gw_end"); adv(nf, 0.3)
        check(item(nf, DoorNote.firstItemName)?.hidden == true && nf.interactables.first { $0.id == DoorNote.firstItemName }?.enabled == false && item(nf, DoorNote.itemName)?.hidden == false, "varrow opening: back through the lens the first note is gone and the return note is there")
    }
}
