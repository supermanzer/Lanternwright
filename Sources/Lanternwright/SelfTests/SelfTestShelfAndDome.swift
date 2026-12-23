import Foundation
import simd

/// Self-tests: F12.11 (the Ledger Lift), F12.12 (the Chain Lamp), F12.2 (what leads there and the line that ends it).
extension SelfTestRunner {
    /// Every vessel level that can be had with the sources' waters at `supply`, by breadth-first search over the cocks with `SharedWater` itself (each pour run to rest; `hasty`: the next cock turned at the first tick the game would offer it): (level come to rest, the cocks turned, fewest first).
    func vesselLevels(_ supply: [Float], turns: Int, hasty: Bool = false) -> [(level: Float, turned: [Int])] {
        var start = SharedWater(sources: supply.count)
        start.load([], supply: { supply[$0] })
        func key(_ w: SharedWater) -> String { w.shown.map { String(format: "%.4f", $0) }.joined(separator: " ") + "\(w.joined)" }
        var seen: Set<String> = [key(start)], queue: [(SharedWater, [Int])] = [(start, [])], out: [(level: Float, turned: [Int])] = [], head = 0
        while head < queue.count {
            let (w, path) = queue[head]; head += 1
            var rest = w; if hasty { for _ in 0..<40 { rest.step(dt: 0.1, supply: { supply[$0] }) } }
            out.append((rest.vessel, path))
            guard path.count < turns else { continue }
            for i in supply.indices {
                var n = w; n.turn(i, supply: { supply[$0] })
                if hasty { repeat { n.step(dt: Game.tick, supply: { supply[$0] }) } while !n.canTurn } else { for _ in 0..<40 { n.step(dt: 0.1, supply: { supply[$0] }) } }
                if seen.insert(key(n)).inserted { queue.append((n, path + [i])) }
            }
        }
        return out
    }

    /// Play both machines from the drained gallery as a player who has understood them would, on foot and by clicks: into the shelf room, two pours, the ledger; up to the dome, high, again, then tempered. Returns what was done.
    func playShelvesAndDome(_ g: Game, _ bot: PlaythroughBot, label: String) -> (lift: Bool, read: Bool, lamp: Bool) {
        guard let s = g.shelves else { return (false, false, false) }
        func go(_ p: SIMD3<Float>, _ within: Float, straight: Bool = false) -> Bool {
            for _ in 0..<8 { if bot.walk(to: SIMD3(p.x, 0, p.z), within: within, timeout: straight ? 20 : 400, straight: straight) { return true }; if straight { break }; bot.wait(8) }
            print("\(label): could not walk to \(p): at \(bot.feet)"); return false
        }
        func turn(_ id: String) -> Bool { let ok = bot.click(id); if !ok { print("\(label): could not click \(id) from \(bot.feet)") }; bot.wait(2.2); return ok }
        let room = ArchiveLayout.ledgerRoom, dome = ArchiveLayout.dome
        guard go(ArchiveLayout.ledgerDoor + SIMD3(0, 0, 3.2), 1.0), go(ArchiveLayout.ledgerDoor + SIMD3(0, 0, 0.6), 0.3, straight: true), go(room + SIMD3(0, 0, 0.2), 0.3, straight: true) else { return (false, false, false) }
        for _ in 0..<1200 where !(Tide.level(g.time) > 0.95 && Tide.rate(g.time) > 0) { bot.wait(0.1) }
        guard turn(Vessels.liftCocks[0]), turn(Vessels.liftCocks[0]), turn(Vessels.liftCocks[1]) else { return (false, false, false) }
        bot.wait(ShelfAndDome.settleSeconds + ShelfAndDome.homeSeconds + 1)
        guard s.liftDone else { print("\(label): the lift stands at \(s.lift.vessel)"); return (false, false, false) }
        let clicked = bot.click(Vessels.ledgerName)
        let read = clicked && g.reading == Story.ledgerHalf && s.ledgerRead
        g.putAwayReading()
        guard go(room + SIMD3(0, 0, 1.4), 0.3, straight: true), go(ArchiveLayout.ledgerDoor + SIMD3(0, 0, 2.5), 0.4, straight: true),
              go(dome + SIMD3(0, 0, 14.5), 0.8), go(dome + SIMD3(0, 0, 12.6), 0.3, straight: true), go(dome + SIMD3(0, 0, 10.2), 0.3, straight: true), go(dome + SIMD3(0, 0, 5), 0.4, straight: true), go(dome + SIMD3(-1.4, 0, 1.6), 0.3, straight: true) else { return (true, read, false) }
        let high = Vessels.lampCocks[0], middle = Vessels.lampCocks[2]
        guard turn(high), turn(high), turn(high), go(dome + SIMD3(1.4, 0, 1.6), 0.3, straight: true), turn(middle) else { return (true, read, false) }
        bot.wait(ShelfAndDome.settleSeconds + 0.5)
        return (true, read, s.lampLit)
    }

    func runShelfAndDome() {
        guard name == "all" || name == "shelfdome" else { return }
        // ---- The heights, by calculation (F12.11/12 Accept): reachable, and not by shutting one column.
        let lift = Vessels.lift, lamp = Vessels.lamp
        func hits(_ s: Vessels.Site, _ l: Float) -> Bool { abs(l - s.target) <= s.tolerance }
        var oneShut: Float = 0, bothOnce: Float = 0, window: [Float] = [], fewest = 99
        for k in 0...20 {
            let x = Float(k) / 20, all = vesselLevels([x, x], turns: 5)
            oneShut = max(oneShut, all.filter { $0.turned.count == 1 }.map(\.level).max() ?? 0)
            bothOnce = max(bothOnce, all.filter { $0.turned.count == 2 && Set($0.turned).count == 2 }.map(\.level).max() ?? 0)
            if let f = all.filter({ hits(lift, $0.level) }).map(\.turned.count).min() { window.append(x); fewest = min(fewest, f) }
        }
        check(oneShut <= 0.501 && !hits(lift, oneShut) && bothOnce < lift.target - lift.tolerance - 0.02, "shelfdome: the lift's line (\(lift.target) ± \(lift.tolerance)) is out of reach of one column shut and poured at any tide (at most \(oneShut)), and of both poured once (at most \(bothOnce))")
        check(fewest == 3 && (window.first ?? 1) <= 0.80 && window.last == 1, "shelfdome: it is reached in \(fewest) turns at the best tide, and within 5 at every tide from \(window.first ?? -1) up")
        let gates = (0..<3).map(ShelfAndDome.gateWater)
        check(gates == [WaterColumns.targets[1], WaterColumns.targets[2], WaterColumns.targets[3]], "shelfdome: the dome's three waters are the gates' own lines (\(gates))")
        let all = vesselLevels(gates, turns: 7), good = all.filter { hits(lamp, $0.level) }
        let singles = all.filter { Set($0.turned).count <= 1 }, shortest = good.map(\.turned.count).min() ?? 99
        check(shortest == 4 && good.first.map { Set($0.turned).count >= 2 } == true, "shelfdome: the lamp's line (\(lamp.target) ± \(lamp.tolerance)) is reached in \(shortest) turns (\(good.prefix(2).map { "\($0.turned) -> \($0.level)" })), \(good.count) of \(all.count) states within 7 turns")
        check(singles.count > 12 && !singles.contains { hits(lamp, $0.level) }, "shelfdome: no single source reaches it, however often it is poured (\(singles.map { String(format: "%.3f", $0.level) }))")
        let near = all.filter { $0.turned.count <= 5 && !hits(lamp, $0.level) }.map { abs($0.level - lamp.target) - lamp.tolerance }.min() ?? 0
        let deep = good.filter { $0.turned.count == shortest }.map { lamp.tolerance - abs($0.level - lamp.target) }.max() ?? 0
        check(near * WaterColumns.waterHeight > 0.03 && deep * WaterColumns.waterHeight > 0.03, "shelfdome: no near miss: every wrong level within 5 turns stands at least \(String(format: "%.1f", near * WaterColumns.waterHeight * 100)) cm outside the notch, the shortest answer \(String(format: "%.1f", deep * WaterColumns.waterHeight * 100)) cm inside")
        // The same for the quickest hand (review of F12.12: a cock turned as soon as it was offered cut every pour a little short, and enough of them brought one source onto the line).
        let hasty = vesselLevels(gates, turns: 5, hasty: true), hastyNear = hasty.filter { !hits(lamp, $0.level) }.map { abs($0.level - lamp.target) - lamp.tolerance }.min() ?? 0
        check(hasty.count > 50 && abs(hastyNear - near) < 0.002 && !hasty.contains { Set($0.turned).count <= 1 && hits(lamp, $0.level) }, "shelfdome: turned at the first moment they are offered, the valves give the same levels (nearest wrong one \(hastyNear), unhurried \(near))")
        // The law itself: what one body loses the others gain, all the way through a pour.
        var w = SharedWater(sources: 3); w.load([], supply: { gates[$0] }); w.turn(0, supply: { gates[$0] })
        var worst: Float = 0; for _ in 0..<200 { w.step(dt: Game.tick, supply: { gates[$0] }); worst = max(worst, abs(w.shown[0] + w.shown[3] - gates[0])) }
        check(worst < 1e-3 && w.isStill && abs(w.vessel - gates[0] / 2) < 1e-3, "shelfdome: joined water is shared, none made or lost on the way (worst \(worst))")

        // ---- The shapes agree with the law.
        let flagWas = Game.tideArchiveEnabled; Game.tideArchiveEnabled = true; defer { Game.tideArchiveEnabled = flagWas }
        func world3() -> Game { Game(scenes: [.varrow: Scene.makeWorld(device: device), .glassWood: GlassWood.build(device: device), .tideArchive: TideArchive.build(device: device)]) }
        let last = ChainMap.pins.count - 1
        check(abs(Vessels.bayShelf - WaterColumns.waterTop(level: lift.target)) < 1e-4 && abs(Vessels.pinHeight(last) - WaterColumns.waterTop(level: lamp.target) - Vessels.lampAbove) < 1e-4, "shelfdome: the ledger's bay stands at the lift's line, and the last pin at the flame's height with the well on its line")
        check((0..<last).allSatisfy { Vessels.pinHeight($0) > 0.8 && Vessels.pinHeight($0) < ArchiveProps.domeDrumH }, "shelfdome: every pin of the chain is on the drum's wall")

        check(Vessels.darkLinks.count >= 3 && ChainMap.pins[ChainMap.reached - 1].x < Vessels.darkLinks[0].a.x && Vessels.darkLinks.count < ChainMap.strokes.count, "shelfdome: the dome's chain is the card's: a broken line of \(Vessels.darkLinks.count) links between the last stand reached and the empty ring, out of \(ChainMap.strokes.count) strokes")
        do {          // it lights link by link, the ring last
            let sc = world3().scenes[.tideArchive]!
            func alight(_ n: String) -> Bool { (sc.items.first { $0.name == n }?.uniforms.emissive.w ?? 0) > 1 }
            let names = Vessels.darkLinks.indices.map(Vessels.linkName) + [Vessels.pinName(last)]
            let counts = (0...20).map { k -> Int in Vessels.setLamp(sc, level: lamp.target, lit: Float(k) / 20 * 0.7, done: true); let on = names.map(alight); return on == on.sorted { $0 && !$1 } ? on.filter { $0 }.count : -1 }
            Vessels.setLamp(sc, level: 0, lit: 0, done: false)
            check(counts.first == 0 && counts.last == names.count && counts == counts.sorted() && Set(counts).count == names.count + 1 && (0..<ChainMap.reached).allSatisfy { alight(Vessels.pinName($0)) }, "shelfdome: the stands reached are alight from the start; the lamp lights the links in order and the ring last (\(counts))")
        }

        /// A save like the user's (2026-12-23): drained and `route_solved` already set by the third gate, in the lens room, nothing in it about these puzzles.
        func drainedSave(_ side: PageAuthor) -> SaveData {
            let g = world3()
            for n in [1, 2, 3, 5, 6, 7, 10, 11, 12, 14] { g.restorePage(n) }
            g.state.set("gw_end"); g.state.set(Game.doorOpenFlag); g.simulate(seconds: 0.1)
            _ = g.beginRoute(side); g.simulate(seconds: Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.5)
            for f in TideArchivePuzzle.sluiceFlags + [TideArchivePuzzle.drainedFlag, Game.routeSolvedFlag] { g.state.set(f) }
            var s = g.makeSave(); s.vessels = nil
            return s
        }
        for side in [PageAuthor.ilse, .oren] {
            let label = "shelfdome \(side)"
            let g = world3(); g.restore(drainedSave(side))
            let s = g.shelves!, sc = g.scenes[.tideArchive]!, bot = PlaythroughBot(g)
            func box(_ id: String) -> Interactable? { g.interactables(in: .tideArchive).first { $0.id == id } }
            bot.wait(0.5)
            check(s.shelvesOpen && !s.liftDone && !s.lampLit && !sc.archive.ledgerBlocking && sc.archive.domeBlocking, "\(label): an old save that drained the gallery finds the shelf room open, the dome shut, nothing solved")
            check(g.guideLightKey == "shelves", "\(label): and the guide light leads to the shelf room (\(g.guideLightKey ?? "-"))")
            check(Vessels.liftCocks.allSatisfy(g.offers) && !Vessels.lampCocks.contains(where: g.offers) && !g.offers(Vessels.ledgerName), "\(label): the lift's valves are offered; the dome's and the ledger are not yet")
            if side == .oren {          // wrong answers show and undo; the save keeps the water
                for _ in 0..<1200 where Tide.level(g.time) < 0.97 { bot.wait(0.1) }
                g.activate(Vessels.liftCocks[0]); g.simulate(seconds: 0.4)
                check(!g.offers(Vessels.liftCocks[0]) && s.lift.vessel > 0.1, "\(label): while a pour runs the valves are not offered, and the lift is already rising inside half a second (\(s.lift.vessel))")
                g.simulate(seconds: 3)
                let half = s.lift.vessel
                check(abs(half - 0.5) < 0.03 && !s.liftDone, "\(label): one column poured stops visibly short, at \(half)")
                let kept = world3(); kept.restore(g.makeSave())
                check(abs(kept.shelves!.lift.vessel - half) < 1e-3 && kept.shelves!.lift.joined == [true, false], "\(label): a save part way keeps the lift's water and its valves")
                // What the stranger test asked for: the open dome is marked from afar until its chain is lit, and a gate's line goes dark while its water is lent out.
                let k = kept.scenes[.tideArchive]!
                func item(_ n: String) -> DrawItem? { k.items.first { $0.name == n } }
                Vessels.setLamp(k, level: 0.2, lit: 0, done: false); let shut = item(Vessels.glowName)?.hidden
                DomeHall.setDoor(k, open: 1); Vessels.setLamp(k, level: 0.2, lit: 0, done: false); let open = item(Vessels.glowName)?.hidden
                Vessels.setLamp(k, level: 0.62, lit: 0.5, done: true)
                check(shut == true && open == false && item(Vessels.glowName)?.hidden == true, "\(label): a light stands over the dome's crown only while its door is open and its chain is dark")
                var w = kept.shelves!.lamp
                Vessels.set(k, Vessels.lamp, water: w, matched: false); let home = item("ta_lamp_known_0")?.uniforms.emissive.w ?? 0
                let own = { (i: Int) -> Float in Vessels.lamp.sources[i].notch! }; w.turn(0, supply: own); for _ in 0..<300 { w.step(dt: 0.02, supply: own) }
                Vessels.set(k, Vessels.lamp, water: w, matched: false)
                check(home > 0 && item("ta_lamp_known_0")?.uniforms.emissive.w == 0 && (item("ta_lamp_known_1")?.uniforms.emissive.w ?? 0) > 0, "\(label): in the dome a gate's line is green while its water stands on it and dark while that is lent out")
                // Past the line and back: whatever stands in the lift, a pour at a low enough tide brings it down onto the line again.
                var over = SharedWater(sources: 2); over.load([0, 0, 0.95], supply: { _ in 0.55 })
                over.turn(0, supply: { _ in 0.55 }); for _ in 0..<200 { over.step(dt: 0.02, supply: { _ in 0.55 }) }
                check(ShelfAndDome.onTheLine(over, Vessels.lift), "\(label): a lift overfilled to 0.95 comes back onto the line with one pour from a lower tide (\(over.vessel))")
                for _ in 0..<1200 where Tide.level(g.time) < 0.97 { bot.wait(0.1) }
                for i in [0, 1] { g.activate(Vessels.liftCocks[i]); g.simulate(seconds: 2) }          // (0 back to the sea, 1 poured) ... and once more, past the line, before the ledger settles
                check(s.lift.vessel > 0.68, "\(label): filled again and poured again it climbs on (\(s.lift.vessel))")
                g.restore(drainedSave(side)); bot.wait(0.5)
            }
            let did = playShelvesAndDome(g, bot, label: label)
            check(did.lift && did.read && g.story.notes.contains(Story.ledgerHalfID), "\(label): on foot and by clicks: in at the shelf room's door, two pours, the ledger comes home and is read (and kept in the Notebook)")
            check(!sc.archive.domeBlocking && did.lamp && g.routeSolved, "\(label): the dome's door has opened, and in it the high water twice and the middle one after light the Chain Lamp")
            check(g.guideLightKey != "gallery" && g.shelves!.ending < 1 && g.banner != Story.archiveEndLine, "\(label): the chain is lighting; nothing has been said yet")
            // A save made while the chain is lighting (the lamp's flag writes one at once): loaded, the ending plays again and the line is said, once.
            bot.wait(3)
            let midway = world3(); midway.behindTitle = true; midway.restore(g.makeSave()); midway.simulate(seconds: 20)          // the game loads and runs behind the title: the ending waits there
            check(midway.shelves!.ending == 0 && !midway.state.has(ShelfAndDome.endFlag) && midway.banner != Story.archiveEndLine, "\(label): behind the title a saved ending waits (\(midway.shelves!.ending))")
            midway.behindTitle = false
            var said = 0, showing = false
            for _ in 0..<200 { midway.simulate(seconds: 0.1); let now = midway.banner == Story.archiveEndLine; if now && !showing { said += 1 }; showing = now }
            let after = world3(); after.restore(midway.makeSave()); var repeated = false
            for _ in 0..<120 { after.simulate(seconds: 0.1); if after.banner == Story.archiveEndLine { repeated = true } }
            check(s.ending < 1 && said == 1 && midway.shelves!.ending == 1 && !repeated && after.shelves!.ending == 1, "\(label): a save made during the ending says the closing line once when loaded (\(said)), and a save after that not again")
            bot.wait(ShelfAndDome.endingSeconds - 2.5)
            let links = Vessels.darkLinks.indices.allSatisfy { k in (sc.items.first { $0.name == Vessels.linkName(k) }?.uniforms.emissive.w ?? 0) > 1 }
            let lit = links && (0...last).allSatisfy { k in (sc.items.first { $0.name == Vessels.pinName(k) }?.uniforms.emissive.w ?? 0) > 1 }
            check(lit && sc.items.first { $0.name == Vessels.skyName }?.hidden == false && g.banner == Story.archiveEndLine, "\(label): every pin is lit, the light has left the dome, and the one closing line is said (\(g.banner ?? "-"))")
            let stood = s.lift.vessel, was = s.lift.shown, free = (0..<2).filter { !s.lift.joined[$0] }
            bot.wait(20)
            check(!free.isEmpty && free.allSatisfy { abs(s.lift.shown[$0] - Tide.level(g.time)) < 0.02 && abs(s.lift.shown[$0] - was[$0]) > 0.05 } && abs(s.lift.vessel - stood) < 1e-3, "\(label): the lift solved, a column left open to the sea still goes with the tide, and the lift has not moved (\(s.lift.shown))")
            check((Vessels.liftCocks + Vessels.lampCocks).allSatisfy { !g.offers($0) } && box(Vessels.ledgerName).map { g.offers($0.id) } == true, "\(label): the finished machines offer nothing; the ledger can be read again")
            let again = world3(); again.restore(g.makeSave()); again.simulate(seconds: 0.5)
            check(again.shelves!.lampLit && again.shelves!.ending == 1 && again.banner == nil && again.routeSolved && !again.scenes[.tideArchive]!.archive.domeBlocking, "\(label): saved and loaded, the chain stays lit and the line is not said twice")
        }
        // And in the game itself: one valve tapped at the first tick it is offered, forty times over, never lights the lamp.
        for i in 0..<3 {
            let g = world3(); g.restore(drainedSave(.ilse)); g.state.set(ShelfAndDome.liftFlag); g.state.set(ShelfAndDome.readFlag); g.shelves!.load(nil); g.simulate(seconds: 4)
            var taps = 0, ticks = 0
            while taps < 40 && ticks < 12_000 { ticks += 1; if g.offers(Vessels.lampCocks[i]) { g.activate(Vessels.lampCocks[i]); taps += 1 }; g.simulate(seconds: Game.tick) }
            var lit = g.shelves!.lampLit
            for n in 1...8 where !lit {          // ... nor when the tapping stops after n turns
                let h = world3(); h.restore(drainedSave(.ilse)); h.state.set(ShelfAndDome.liftFlag); h.shelves!.load(nil); h.simulate(seconds: 4)
                var k = 0, t = 0
                while k < n && t < 3_000 { t += 1; if h.offers(Vessels.lampCocks[i]) { h.activate(Vessels.lampCocks[i]); k += 1 }; h.simulate(seconds: Game.tick) }
                h.simulate(seconds: 4); lit = h.shelves!.lampLit
            }
            check(taps == 40 && !lit, "shelfdome: the dome's valve \(i) alone, tapped as fast as it is offered (\(taps) times, and stopping after 1 to 8), never lights the lamp")
        }
        // A real save, on request (`SHELFDOME_SAVE=<a copy of save.json>`; read only): loaded where it was made, back into the Archive, and played to the end.
        if let path = ProcessInfo.processInfo.environment["SHELFDOME_SAVE"] {
            if let data = FileManager.default.contents(atPath: path), let save = try? JSONDecoder().decode(SaveData.self, from: data) {
                let g = world3(); g.restore(save); let bot = PlaythroughBot(g); bot.wait(0.5)
                let from = g.world, solved = g.routeSolved
                if g.world != .tideArchive { g.reenterRoute(); bot.wait(Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.8) }
                let key = g.guideLightKey, did = playShelvesAndDome(g, bot, label: "shelfdome save"); bot.wait(ShelfAndDome.endingSeconds + 0.5)
                check(g.world == .tideArchive && key == "shelves" && did.lift && did.read && did.lamp && g.banner == Story.archiveEndLine, "shelfdome: the save at SHELFDOME_SAVE (made on \(from), route_solved \(solved)) goes back in, is led to the shelves, and plays through to the closing line")
            } else { check(false, "shelfdome: could not read the save at \(path)") }
        }
        // A new game's drain opens the shelf room and does NOT solve the Archive; a save with the lamp half filled keeps it.
        let n = world3()
        for m in [1, 2, 3, 5, 6, 7] { n.restorePage(m) }
        n.state.set("gw_end"); n.state.set(Game.doorOpenFlag); n.simulate(seconds: 0.1)
        _ = n.beginRoute(.ilse); n.simulate(seconds: Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.5)
        check(!Vessels.liftCocks.contains(where: n.offers) && n.scenes[.tideArchive]!.archive.ledgerBlocking && n.guideLightKey == nil, "shelfdome: before the drain the shelf room is shut, silent, and nothing leads to it")
        for k in 0..<3 { n.tideArchive!.unlatch(k) }
        n.simulate(seconds: TideArchivePuzzle.Timing.drainDelay + ShelfAndDome.doorSeconds + 1)
        check(n.state.has(TideArchivePuzzle.drainedFlag) && !n.routeSolved && !n.scenes[.tideArchive]!.archive.ledgerBlocking, "shelfdome: the third gate drains the gallery and opens the shelf room; the Archive is not solved yet")
        n.state.set(ShelfAndDome.liftFlag); n.simulate(seconds: ShelfAndDome.doorSeconds + 0.5)
        n.activate(Vessels.lampCocks[0]); n.simulate(seconds: 3)
        let mid = world3(); mid.restore(n.makeSave())
        check(abs(mid.shelves!.lamp.vessel - 0.45) < 0.01 && mid.shelves!.lamp.joined == [true, false, false] && !mid.shelves!.lampLit, "shelfdome: a save with the lamp part way up keeps its water (\(mid.shelves!.lamp.vessel))")
        // The floor of the hall can be stepped onto from outside.
        let d = ArchiveLayout.dome, sc = n.scenes[.tideArchive]!
        var prev = sc.groundHeight(x: d.x, z: d.z + 15), step: Float = 0
        for k in 0...110 { let h = sc.groundHeight(x: d.x, z: d.z + 15 - Float(k) * 0.1); step = max(step, h - prev); prev = h }
        check(step < Player.maxStep - 0.1, "shelfdome: the way in at the dome's door has no step higher than \(String(format: "%.2f", step)) m")
    }
}
