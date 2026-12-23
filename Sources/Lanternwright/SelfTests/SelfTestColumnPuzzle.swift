import Foundation
import simd

/// Self-tests: F11 B6, the water columns' rules (P03 section 3) in the real Archive.
extension SelfTestRunner {
    /// Stand at the tide's level `want` (within 0.01) by ticking the game, at most one and a half tides.
    @discardableResult
    func awaitTide(_ g: Game, _ want: Float) -> Bool {
        for _ in 0..<Int(Tide.period * 1.5 / Game.tick) {
            if abs(Tide.level(g.time) - want) < 0.01 { return true }
            g.fixedStep(input: InputState())
        }
        return false
    }
    func runColumnPuzzle() {
        guard name == "all" || name == "columnpuzzle" else { return }
        let flagWas = Game.tideArchiveEnabled
        Game.tideArchiveEnabled = true
        defer { Game.tideArchiveEnabled = flagWas }
        func world3() -> Game { Game(scenes: [.varrow: Scene.makeWorld(device: device), .glassWood: GlassWood.build(device: device), .tideArchive: TideArchive.build(device: device)]) }
        func arrived(_ side: PageAuthor) -> Game {
            let g = world3()
            for n in [1, 2, 3, 5, 6, 7] { g.restorePage(n) }
            g.state.set("gw_end"); g.state.set(Game.doorOpenFlag); g.simulate(seconds: 0.1)
            _ = g.beginRoute(side); g.simulate(seconds: Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.5)
            _ = g.drainEvents()
            return g
        }
        let sea = ColumnPuzzle.seaNames, link = ColumnPuzzle.linkNames
        // F11 C8: holding forward from either quay, with nothing else, brings the player to the teaching column.
        let reach = [PageAuthor.ilse, .oren].map { side -> Float in
            let a = arrived(side), c = ArchiveLayout.column(0)
            var forward = InputState(); forward.move = SIMD2(0, 1)
            var best = Float.infinity
            for _ in 0..<80 { a.simulate(seconds: 0.5, input: forward); best = min(best, simd_length(SIMD2(a.player.position.x - c.x, a.player.position.z - c.z))) }
            return best
        }
        check(reach.allSatisfy { $0 < 4 }, "columnpuzzle: C8: walking straight on from either quay reaches the teaching column (\(reach))")
        func open(_ g: Game, _ k: Int) -> Bool { g.state.has(TideArchivePuzzle.sluiceFlags[k]) }
        func run(_ g: Game, _ s: Float) { g.simulate(seconds: s); _ = g.drainEvents() }

        let g = arrived(.ilse), c = g.columns!
        let ids = Set(g.interactables.map(\.id))
        check(ids.isSuperset(of: sea + link) && ids.isDisjoint(with: TideArchivePuzzle.sluiceNames + [TideArchivePuzzle.ringName, TideArchivePuzzle.findForkName, TideArchivePuzzle.findLensName, IlseRoute.keyName, OrenRoute.collarName] + IlseRoute.bayNames + IlseRoute.pipeNames), "columnpuzzle: the Archive offers its five valves and none of the retired devices")
        check(sea.allSatisfy { id in g.interactables.first { $0.id == id }.flatMap { g.displayPrompt(for: $0) } == "Shut the valve" } && link.allSatisfy { id in g.interactables.first { $0.id == id }.flatMap { g.displayPrompt(for: $0) } == "Open the valve" }, "columnpuzzle: C7: fresh, the sea valves offer to shut and the link valves to open")
        func says(_ id: String) -> String? { g.interactables.first { $0.id == id }.flatMap { g.displayPrompt(for: $0) } }
        check(c.followsSea(0) && c.followsSea(1) && c.followsSea(2) && !c.followsSea(3) && c.shown[3] == 0, "columnpuzzle: the piped columns stand in the tide; column 3 is dry")
        awaitTide(g, 0.6); run(g, 0.2)
        check(abs(c.shown[1] - Tide.level(g.time)) < 0.01 && c.shown[3] == 0, "columnpuzzle: an open column moves with the sea (\(c.shown[1]) at tide \(Tide.level(g.time)))")
        // Wrong level: the column holds, the gate stays shut; turned again it rejoins the sea.
        g.activate(sea[0]); let held = c.shown[0]
        g.activate(link[0]); let joinedWords = says(link[0]); g.activate(link[0])
        check(says(sea[0]) == "Open the valve" && joinedWords == "Shut the valve" && says(link[0]) == "Open the valve", "columnpuzzle: C7: the words follow the valve, sea and link, both ways")
        run(g, 20)
        check(abs(c.shown[0] - held) < 1e-4 && abs(Tide.level(g.time) - held) > 0.1, "columnpuzzle: a shut column keeps its water while the sea moves on")
        g.activate(sea[0]); run(g, 3)
        check(abs(c.shown[0] - Tide.level(g.time)) < 0.01, "columnpuzzle: opened again it rejoins the sea")
        awaitTide(g, 0.6); g.activate(sea[1]); run(g, 3)
        check(!open(g, 0) && abs(c.shown[1] - 0.6) < 0.03, "columnpuzzle: held at the wrong level the gate stays shut (\(c.shown[1]))")
        g.activate(sea[1]); run(g, 3)
        // The line passed with the column open does not answer: still water is what is asked for.
        awaitTide(g, 0.90); run(g, 0.5)
        check(!open(g, 0), "columnpuzzle: water passing the line with the valve open opens nothing")
        func notch(_ i: Int) -> Float { g.scenes[.tideArchive]!.items.first { $0.name == WaterColumns.notchName(i) }!.uniforms.emissive.w }
        awaitTide(g, 0.90); run(g, 0.1)
        check(abs(c.shown[1] - 0.90) <= WaterColumns.tolerance && notch(1) == WaterColumns.notchIdleGlow, "columnpuzzle: in the window but still following the sea, the notch stays brass (\(c.shown[1]))")
        awaitTide(g, 0.90); g.activate(sea[1]); run(g, 3)
        check(open(g, 0) && !open(g, 1) && !open(g, 2), "columnpuzzle: held on the line, the tide gate latches")
        g.activate(sea[1]); run(g, 3)
        check(open(g, 0), "columnpuzzle: a latched gate stays open when its valve is turned again")

        // The wrong link: the low column gives a tenth, visibly too low. Then the right one halves a full column.
        let h = arrived(.oren), d = h.columns!
        awaitTide(h, 0.20); h.activate(sea[2]); run(h, 3)
        check(open(h, 1) && !open(h, 0), "columnpuzzle: any gate may be answered first (Oren, the wind gate)")
        h.activate(link[1]); run(h, 4)
        check(abs(d.shown[3] - 0.10) < 0.03 && abs(d.shown[2] - d.shown[3]) < 0.01 && !open(h, 2), "columnpuzzle: joined to the low column both stand at a tenth and the stone gate stays shut (\(d.shown[3]))")
        h.activate(link[1]); run(h, 1)
        awaitTide(h, 0.90); h.activate(sea[1]); run(h, 1)
        h.activate(link[0]); run(h, 0.5)
        check(!open(h, 2), "columnpuzzle: the water is seen on its way, not there at once")
        run(h, 5)
        check(abs(d.shown[3] - (0.90 + 0.10) / 2) < 0.03 && open(h, 2), "columnpuzzle: a full column joined to one holding a tenth gives a half, within the stone gate's reach, and it opens (\(d.shown[3]))")

        // Shut while flowing: the water stays where it is seen, on a sea valve and on a link.
        let w = arrived(.ilse), v = w.columns!
        awaitTide(w, 0.2); w.activate(sea[1]); run(w, 1)
        awaitTide(w, 0.9); w.activate(sea[1]); run(w, 0.2); w.activate(sea[1]); let caught = v.shown[1]; run(w, 6)
        check(caught < 0.4 && abs(v.shown[1] - caught) < 0.01 && !open(w, 0), "columnpuzzle: a sea valve shut while the water rises holds it where it was seen (\(caught) then \(v.shown[1]))")
        w.activate(sea[1]); run(w, 4)
        w.activate(sea[1]); w.activate(link[0]); run(w, 0.3); w.activate(link[0]); let part = (v.shown[1], v.shown[3]); run(w, 6)
        check(part.0 - part.1 > 0.3 && abs(v.shown[1] - part.0) < 0.01 && abs(v.shown[3] - part.1) < 0.01 && !open(w, 2), "columnpuzzle: a link shut while the water flows leaves each column where it was seen (\(part), then \(v.shown[1]), \(v.shown[3]))")
        // Water only passing through a gate's line, shut and opened again at once, opens nothing.
        let q = arrived(.oren)
        awaitTide(q, 0.9); q.activate(sea[1]); run(q, 1); q.activate(sea[1]); run(q, 1)
        check(!open(q, 0), "columnpuzzle: still for a second on the line is not enough (the gate asks \(ColumnPuzzle.settleSeconds) s)")

        // Both link choices from dry: a full column into a dry one gives 0.45.
        let j = arrived(.ilse), e = j.columns!
        awaitTide(j, 0.90); j.activate(sea[1]); run(j, 3)
        j.activate(link[0]); run(j, 4)
        check(abs(e.shown[3] - 0.45) < 0.03 && open(j, 2), "columnpuzzle: the full column joined to the dry one halves to 0.45 and the stone gate opens (\(e.shown[3]))")
        // The other way to the same level: fill column 3 through an open neighbour and shut the link at the line.
        let k = arrived(.oren), f = k.columns!
        awaitTide(k, 0.2); k.activate(link[0]); run(k, 3)
        check(f.followsSea(3) && !open(k, 2), "columnpuzzle: joined to an open column the dry one follows the sea, and nothing opens")
        awaitTide(k, 0.45); k.activate(link[0]); run(k, 2)
        check(open(k, 2), "columnpuzzle: shutting the link with the water on the line opens the stone gate too (\(f.shown[3]))")

        // Save and load part way: the valves, the held water and the open gate come back.
        let m = arrived(.ilse)
        awaitTide(m, 0.90); m.activate(sea[1]); run(m, 1)
        awaitTide(m, 0.5); m.activate(sea[2]); run(m, 1)
        let save = m.makeSave()
        let back = world3(); back.restore(save)
        let b = back.columns!
        check(back.world == .tideArchive && b.isShut(1) && b.isShut(2) && !b.isShut(0) && abs(b.shown[1] - m.columns!.shown[1]) < 1e-3 && abs(b.shown[2] - m.columns!.shown[2]) < 1e-3 && open(back, 0) && !open(back, 1), "columnpuzzle: a save part way brings back the valves, the held water and the open gate (\(b.shown))")
        // All three, to the drained gallery.
        awaitTide(back, 0.2); back.activate(sea[2]); run(back, 3)          // (turned open first)
        awaitTide(back, 0.2); back.activate(sea[2]); run(back, 3)
        back.activate(link[0]); run(back, 4)
        run(back, TideArchivePuzzle.Timing.drainDelay + 1)
        check(open(back, 1) && open(back, 2) && back.state.has(TideArchivePuzzle.drainedFlag) && !back.routeSolved, "columnpuzzle: the third gate drains the gallery, and does not yet solve the Archive (F12.12) (\(b.shown))")
        // Old saves: a drained one stays drained; a half opened one starts again.
        var old = m.makeSave(); old.columns = nil
        for (k, v) in old.worldFlags { old.worldFlags[k] = v.filter { !ColumnPuzzle.seaFlags.contains($0) && !ColumnPuzzle.linkFlags.contains($0) } }          // a save that old has no valve flags
        check(old.flags.contains(TideArchivePuzzle.sluiceFlags[0]), "columnpuzzle: (the old save has a gate open)")
        let redo = world3(); redo.restore(old)
        let r = redo.columns!
        check((0..<3).allSatisfy { !open(redo, $0) && !r.isShut($0) } && !r.isLinked(0) && !r.isLinked(1) && r.shown[3] == 0, "columnpuzzle: a half solved save from before the columns starts again: gates shut, sea valves open, column 3 dry")
        var done = back.makeSave(); done.columns = nil
        let kept = world3(); kept.restore(done)
        check(kept.state.has(TideArchivePuzzle.drainedFlag) && (0..<3).allSatisfy { open(kept, $0) }, "columnpuzzle: a drained save from before the columns stays drained")
    }
}
