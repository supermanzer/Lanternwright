import Foundation
import simd

/// F14.4-F14.6: the shut doors answer a touch, the light leaves from the glass on the crown, and the chamber behind the dome holds the lens to the Two Lamps: on foot from the Chain Lamp on both routes, and from saves of every step
/// of the way, the new one and the old.
extension SelfTestRunner {
    func runDomeWay() {
        guard name == "all" || name == "domeway" else { return }
        let dome = ArchiveLayout.dome, room = ArchiveLayout.prismChamber
        func at(_ g: Game, _ p: SIMD3<Float>, yaw: Float = 0) { g.player = Player(position: SIMD3(p.x, g.scene.groundHeight(x: p.x, z: p.z), p.z), yaw: yaw) }
        func item(_ g: Game, _ n: String) -> DrawItem? { g.scenes[.tideArchive]!.items.first { $0.name == n } }
        func go(_ b: PlaythroughBot, _ p: SIMD3<Float>, _ r: Float = 0.3) -> Bool { b.walk(to: SIMD3(p.x, 0, p.z), within: r, timeout: 40, straight: true) }
        /// From inside the dome or the chamber to the lens, on foot, and through it. The widest the player strays from the line between the two is measured.
        func through(_ g: Game, _ b: PlaythroughBot) -> (ok: Bool, wide: Float, seen: [WorldKind]) {
            var ok = true, wide: Float = 0
            let inRoom = b.feet.z < room.z + 6, past = b.feet.z < dome.z - 9
            if !past && !inRoom { ok = go(b, dome + SIMD3(1.3, 0, 0)) && go(b, dome + SIMD3(0.6, 0, -5)) && go(b, dome + SIMD3(0, 0, -7)); wide = max(wide, abs(b.feet.x)); ok = ok && go(b, dome + SIMD3(0, 0, -12)) }
            if !inRoom { ok = ok && go(b, room + SIMD3(0, 0, 8.5)); wide = max(wide, abs(b.feet.x)) }
            ok = ok && go(b, room + SIMD3(0, 0, 0.3)) && b.click(Game.newLensName)
            let from = g.world; b.wait(Self.lampsCrossing)
            return (ok, wide, [from, g.world])
        }

        // ---- The chamber, before: shut on every side, and nothing of the way on is drawn or offered.
        for side in [PageAuthor.ilse, .oren] {
            let label = "domeway \(side)", g = lampsGame()
            var save = lampsSave(side, lamp: false); save.worldFlags["game"]!.removeAll { $0 == Game.routeSolvedFlag }
            g.restore(save); let bot = PlaythroughBot(g); bot.wait(0.3)
            let sc = g.scenes[.tideArchive]!
            func tries(_ k: Int, from p: SIMD3<Float>, yaw: Float) -> Bool {          // the crosshair has it, it says so, it answers with a rattle and the one line
                at(g, p, yaw: yaw); g.simulate(seconds: 9); _ = g.drainEvents(); let quiet = g.banner != Story.archiveDoorShut
                guard let it = bot.interactable(ShelfAndDome.doorNames[k]) else { return false }
                bot.aim(at: (it.min + it.max) / 2); bot.tick()
                let hover = g.hovered?.id == it.id && g.hoverPrompt == "Try the door"
                var click = InputState(); click.click = true; bot.tick(click)
                let rattles = g.drainEvents().contains { if case .doorTry = $0 { return true }; return false }
                return quiet && hover && rattles && g.banner == Story.archiveDoorShut
            }
            check(tries(0, from: dome + SIMD3(0, 0, 11.2), yaw: 0) && tries(1, from: dome + SIMD3(0, 0, -11.5), yaw: .pi) && tries(2, from: room + SIMD3(0, 0, 8.8), yaw: 0), "\(label): each of the three shut doors says 'Try the door' within reach, rattles and answers with one line")
            check(bot.walk(to: room, within: 6, timeout: 6, straight: true) == false && item(g, ChamberHall.coreName)?.hidden == true && !g.offers(Game.newLensName) && !g.newLensLit, "\(label): the chamber cannot be entered, and its lens is dark and not offered")

            // The two machines, on foot; then straight on to the lens.
            let q = TideSpots.quayReturn(side); at(g, SIMD3(q.x, 0, q.z + 3)); bot.wait(0.2)
            let did = playShelvesAndDome(g, bot, label: label)
            let shut = item(g, DomeHall.northDoorName)!.uniforms.model.columns.3.y
            check(did.lamp && sc.archive.domeNorthBlocking && sc.archive.chamberBlocking && !g.offers(ShelfAndDome.doorNames[0]) && g.offers(ShelfAndDome.doorNames[1]), "\(label): with the lamp just lit the open door is no longer tried, the north door still is, and the chamber is still shut")
            var saves: [(String, SaveData)] = [("the chain lighting", g.makeSave())]
            bot.wait(ShelfAndDome.endingSeconds - 2)
            check(item(g, Vessels.shaftName)?.hidden == false && (item(g, DomeHall.glassName)?.uniforms.emissive.w ?? 0) > 5 || g.shelves!.ending < 0.83, "\(label): the light goes up into the glass on the crown and lights it")
            bot.wait(3); let said = g.banner == Story.archiveEndLine; saves.append(("the doors opening", g.makeSave())); bot.wait(ShelfAndDome.doorSeconds)
            check(said && !sc.archive.domeNorthBlocking && !sc.archive.chamberBlocking && item(g, DomeHall.northDoorName)!.uniforms.model.columns.3.y < shut - 3, "\(label): then the line is said and both doors have sunk (said \(said))")
            check(ShelfAndDome.doorNames.allSatisfy { !g.offers($0) } && g.newLensLit && item(g, ChamberHall.coreName)?.hidden == false, "\(label): no open door is offered, and the lens is lit")
            // The light: from the glass, over the chamber's lintel, onto the lens, touching nothing on its way.
            let glass = DomeHall.glassPoint(sc), way = ChamberHall.lensCentre - glass, len = simd_length(way), dir = way / len
            let clear = InteractableAudit.cast(scene: sc, origin: glass + dir * (DomeHall.glassRadius + 0.6), dir: dir, maxT: len, includeHidden: false)
            let struck = [ChamberHall.coreName, ChamberHall.ringName, Vessels.skyName]
            check(clear.map { struck.contains($0.item) } == true && abs(glass.x - dome.x) < 0.01, "\(label): the beam from the crown's glass comes down onto the lens and through nothing else (\(clear?.item ?? "nothing"))")
            // In view from beside the lamp.
            let stand = dome + SIMD3(1.3, 0, 1.6); at(g, stand)
            let eye = g.player.position + SIMD3(0, Player.eyeHeight, 0), look = ChamberHall.lensCentre - eye
            let sight = InteractableAudit.cast(scene: sc, origin: eye, dir: simd_normalize(look), maxT: 60, includeHidden: false)
            check(sight.map { struck.contains($0.item) && $0.t > simd_length(look) - 1 } == true, "\(label): from beside the Chain Lamp the lens is in view through both doorways (\(sight?.item ?? "nothing") at \(sight?.t ?? 0) m of \(simd_length(look)))")
            _ = go(bot, dome + SIMD3(0.6, 0, -5)); _ = go(bot, dome + SIMD3(0, 0, -9)); saves.append(("the north doorway", g.makeSave()))
            _ = go(bot, dome + SIMD3(0, 0, -16)); saves.append(("between the two", g.makeSave()))
            _ = go(bot, room + SIMD3(0, 0, 6.3)); saves.append(("the chamber's doorway", g.makeSave()))
            _ = go(bot, room + SIMD3(0, 0, 0.3)); saves.append(("beside the lens", g.makeSave()))
            at(g, stand); bot.wait(0.2)
            let went = through(g, bot)
            check(went.ok && went.seen == [.tideArchive, .twoLamps] && went.wide < 1.5, "\(label): on foot from the Chain Lamp through the two doors to the lens, and by it to the Two Lamps, never more than \(went.wide) m off the straight way")
            saves.append(("the Two Lamps", g.makeSave()))
            var lost: [String] = []
            for (what, s) in saves {
                let h = lampsGame(); h.restore(try! JSONDecoder().decode(SaveData.self, from: try! JSONEncoder().encode(s))); let b = PlaythroughBot(h); b.wait(0.2)
                let was = SIMD3(s.position[0], s.position[1], s.position[2])
                if simd_length(h.player.position - was) > 0.4 { lost.append("\(what): at \(h.player.position), was \(was)") }
                b.wait(ShelfAndDome.endingSeconds + ShelfAndDome.doorSeconds + 1)
                if h.world == .tideArchive { let t = through(h, b); if !t.ok || h.world != .twoLamps { lost.append("\(what): stopped at \(b.feet)"); continue } }
                h.activate(TwoLamps.returnIDs[side == .oren ? 1 : 0]); b.wait(Self.lampsCrossing)
                if h.world != .tideArchive || !ChamberHall.holds(b.feet) { lost.append("\(what): back in \(h.world) at \(b.feet)"); continue }
                if !(go(b, room + SIMD3(0, 0, 9)) && go(b, dome + SIMD3(0, 0, -12)) && go(b, dome + SIMD3(0, 0, -6))) { lost.append("\(what): could not walk back to the lamp: \(b.feet)") }
            }
            check(saves.count == 7 && lost.isEmpty, "\(label): from a save at each of \(saves.count) steps the player stands where they stood, reaches the Two Lamps and comes back to the dome (\(lost))")
        }

        // ---- Saves of the old way (F13.3): nothing in them of the line, the light gone to the lighthouse.
        for side in [PageAuthor.ilse, .oren] {
            let r = TideSpots.quayReturn(side), lens = Layout.lighthouse + SIMD3(-1.25, LighthouseInterior.lensFloorY, 0.95)
            let steps: [(String, WorldKind, SIMD3<Float>, Bool)] = [
                ("beside the lamp", .tideArchive, dome + SIMD3(1.4, 0, 1.6), false), ("in the open chamber", .tideArchive, room + SIMD3(2, 0, 1), false), ("where the lens stands now", .tideArchive, ChamberHall.lensCentre, false), ("at the quay's lens", .tideArchive, SIMD3(r.x, 0, r.z + 3), false),
                ("on the islet", .varrow, Layout.isletCenter + SIMD3(0, 0, 5), false), ("on the dock", .varrow, Layout.dockEnd, false), ("in the lens room", .varrow, lens, false),
                ("in the lens room, back from the Two Lamps", .varrow, lens, true), ("in the Archive, back from the Two Lamps", .tideArchive, SIMD3(r.x, 0, r.z + 3), true), ("on the landing", .twoLamps, LampsLayout.landing(side), true)]
            var lost: [String] = []
            for (what, world, p, arrived) in steps {
                var s = lampsSave(side, lamp: true, world: world)
                if arrived { s.worldFlags["twoLamps"] = [TwoLampsPuzzle.arrivedFlag] }
                let g = lampsGame(), y = what.contains("lens room") ? p.y : g.scenes[world]!.groundHeight(x: p.x, z: p.z)
                s.position = [p.x, y, p.z]; g.restore(s); let b = PlaythroughBot(g)
                var told = 0, showing = false
                for _ in 0..<100 { b.wait(0.1); let now = g.banner == Story.archiveEndLine; if now && !showing { told += 1 }; showing = now }
                if simd_length(SIMD2(g.player.position.x - p.x, g.player.position.z - p.z)) > (what.contains("stands now") ? 1.2 : 0.6) || g.world != world { lost.append("\(what): at \(g.player.position)") }
                if told != (arrived ? 0 : 1) { lost.append("\(what): the line was said \(told) times") }
                if world == .twoLamps { g.activate(TwoLamps.returnIDs[side == .oren ? 1 : 0]); b.wait(Self.lampsCrossing) }
                if world == .varrow { g.reenterRoute(); b.wait(Self.lampsCrossing) }
                guard g.world == .tideArchive else { lost.append("\(what): no way into the Archive"); continue }
                if b.feet.z > dome.z + 9 {          // from the quay, up the terraces on foot
                    for _ in 0..<4 where !b.walk(to: dome + SIMD3(0, 0, 14.5), within: 0.8, timeout: 400) { b.wait(4) }
                    if !(go(b, dome + SIMD3(0, 0, 10.2)) && go(b, dome + SIMD3(0, 0, 5), 0.4) && go(b, dome + SIMD3(1.4, 0, 1.6))) { lost.append("\(what): could not walk to the lamp: \(b.feet)"); continue }
                }
                let t = through(g, b)
                if !t.ok || g.world != .twoLamps { lost.append("\(what): stopped at \(b.feet) in \(g.world)"); continue }
                g.activate(TwoLamps.returnIDs[side == .oren ? 1 : 0]); b.wait(Self.lampsCrossing)
                if g.world != .tideArchive || !ChamberHall.holds(b.feet) { lost.append("\(what): did not come back to the chamber") }
            }
            check(lost.isEmpty, "domeway \(side): an old save at each of \(steps.count) steps of the old way loads where it was, hears where the light went once if it has not been there, and reaches the Two Lamps and comes back (\(lost))")
            // Made in the chamber when it had no door, before the lamp was lit.
            var s = lampsSave(side, lamp: false); let g = lampsGame(); s.position = [room.x + 1, g.scenes[.tideArchive]!.groundHeight(x: room.x + 1, z: room.z), room.z]
            g.restore(s); let b = PlaythroughBot(g); b.wait(0.3)
            let out = !ChamberHall.holds(b.feet), home = b.walk(to: dome + SIMD3(0, 0, 14.5), within: 1, timeout: 200)
            check(out && home && g.scenes[.tideArchive]!.archive.chamberBlocking, "domeway \(side): an old save made inside the chamber before the lamp is lit is set down outside its door, and can walk to the dome's (\(b.feet))")
            // The Archive's own lens leads to the islet again.
            let h = lampsGame(); h.restore(lampsSave(side, lamp: true)); h.activate(TideSpots.returnIDs[side == .oren ? 1 : 0]); h.simulate(seconds: Self.lampsCrossing)
            check(h.world == .varrow && simd_length(h.player.position - Layout.isletCenter) < 12, "domeway \(side): with the chain lit the quay's lens leads to the islet, as it did before F13.3")
        }
    }

    /// F14.7 (#169): the scratched fork stands beside the first valve, in plain sight from both quays' paths, before any gate.
    func runForkMark() {
        guard name == "all" || name == "forkmark" else { return }
        let sc = TideArchive.build(device: device), mark = sc.items.first { $0.name == WaterColumns.forkMarkName }!, (lo, hi) = mark.worldBounds, mid = (lo + hi) / 2
        for (who, p) in [("the lamp end", SIMD2<Float>(-9, 102)), ("the open end", SIMD2(9, 99)), ("the landing", SIMD2(-1.5, 96))] {
            let eye = SIMD3(p.x, sc.groundHeight(x: p.x, z: p.y) + Player.eyeHeight, p.y), d = mid - eye, len = simd_length(d)
            var seen = 0, shown = 0
            for k in 0..<20 { let q = SIMD3(mid.x, lo.y + (hi.y - lo.y) * (Float(k) + 0.5) / 20, mid.z), v = q - eye, l = simd_length(v); shown += 1
                let h = InteractableAudit.cast(scene: sc, origin: eye, dir: v / l, maxT: l + 1, includeHidden: false); if h == nil || h!.item == WaterColumns.forkMarkName || h!.item == WaterColumns.forkPostName { seen += 1 } }
            check(seen == shown && (hi.y - lo.y) / len > 0.06, "forkmark: on the way from \(who), \(Int(len)) m off, nothing stands before the mark (\(seen) of \(shown)) and it is \(String(format: "%.1f", (hi.y - lo.y) / len * 180 / .pi)) degrees tall")
        }
        let valve = WaterColumns.seaValvePoint(0), firstGate = ArchiveLayout.sluices.map { simd_length($0 - ArchiveLayout.landing) }.min() ?? 0
        check(simd_length(SIMD2(mid.x - valve.x, mid.z - valve.z)) < 3 && simd_length(mid - ArchiveLayout.landing) < firstGate / 2, "forkmark: it is beside a valve, as page 13 says (\(String(format: "%.1f", simd_length(SIMD2(mid.x - valve.x, mid.z - valve.z)))) m), and near the landing, before any gate (the nearest is \(Int(firstGate)) m from there)")
    }
}
