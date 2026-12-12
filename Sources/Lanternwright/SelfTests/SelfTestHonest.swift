import Foundation
import simd

/// Self-tests: F11 B5, honest prompts (P03 rule 2; #127, #134, #136, #138). In each state a playthrough passes through, every interactable is walked: one that is offered must do something that can be seen or heard
/// when acted on (on a fresh game in that state); one that is not offered has no words. No words name a thing that is not held or lying in sight.
extension SelfTestRunner {
    func runHonest() {
        guard name == "all" || name == "honest" else { return }
        let flagWas = Game.tideArchiveEnabled
        Game.tideArchiveEnabled = true
        defer { Game.tideArchiveEnabled = flagWas }
        let archive = { TideArchive.build(device: self.device) }
        func world3() -> Game { Game(scenes: [.varrow: Scene.makeWorld(device: device), .glassWood: GlassWood.build(device: device), .tideArchive: archive()]) }
        func ready() -> Game {
            let g = world3()
            g.puzzle.forceSolved()
            for n in [1, 2, 3, 5, 6, 7] { g.restorePage(n) }
            g.state.set("gw_end"); g.story.contradictionsResolved = ["who-left"]
            return g
        }
        /// The enable flags follow the flags only in a frame (`advance`), not in `simulate`.
        func framed(_ g: Game) -> Game { g.advance(now: 0, input: InputState()); g.advance(now: 0.05, input: InputState()); return g }
        func route(_ side: PageAuthor, _ then: (Game) -> Void = { _ in }) -> Game {
            let g = ready(); g.state.set(Game.doorOpenFlag); if side == .oren { g.state.set(Game.portalOpenFlag) }          // Oren only ever leaves through an open portal
            g.simulate(seconds: 0.1)
            _ = g.beginRoute(side); g.simulate(seconds: Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.5)
            then(g); g.simulate(seconds: 0.1)
            return g
        }
        func glass(_ then: (Game) -> Void = { _ in }) -> Game { let g = world3(); g.travel(to: .glassWood); then(g); g.simulate(seconds: 0.1); return g }
        func gates(_ g: Game, _ n: Int) { for f in TideArchivePuzzle.sluiceFlags.prefix(n) { g.state.set(f) } }
        func drained(_ g: Game) { gates(g, 3); g.state.set(Game.routeSolvedFlag); g.state.set(TideArchivePuzzle.drainedFlag) }
        let states: [(String, () -> Game)] = [
            ("fresh", { let g = world3(); g.simulate(seconds: 0.1); return g }),
            ("stones solved", { let g = world3(); g.puzzle.forceSolved(); g.simulate(seconds: 0.1); return g }),
            ("glass wood", { glass() }),
            ("mirrors and chimes solved, altar awake", { glass { $0.glass?.forceMirrorsSolved(); $0.glass?.forceChimesSolved(); $0.glass?.forceAltar() } }),
            ("returned, door shut", { let g = ready(); g.simulate(seconds: 0.1); return g }),
            ("lighthouse open", { let g = ready(); g.state.set(Game.doorOpenFlag); g.simulate(seconds: 0.1); return g }),
            ("portal open, no route", { let g = ready(); g.state.set(Game.doorOpenFlag); g.state.set(Game.portalOpenFlag); g.simulate(seconds: 0.1); return g }),
            ("Ilse arrives", { route(.ilse) }),
            ("Ilse, one gate", { route(.ilse) { gates($0, 1) } }),
            ("Ilse, drained", { route(.ilse) { drained($0) } }),
            ("Oren arrives", { route(.oren) }),
            ("Oren, drained", { route(.oren) { drained($0) } }),
            ("back on Varrow, Ilse", { route(.ilse) { $0.travel(to: .varrow) } }),
            ("back on Varrow, Oren", { route(.oren) { $0.travel(to: .varrow) } }),
            ("back on Varrow, Ilse solved", { route(.ilse) { drained($0); $0.travel(to: .varrow) } }),
            ("back on Varrow, Oren solved", { route(.oren) { drained($0); $0.travel(to: .varrow) } }),
        ]
        var offered = 0, silent = 0, dead: [String] = [], worded: [String] = [], nouns: [String] = []
        var seen: [String: Set<String>] = [:]
        for (label, make) in states {
            let look = framed(make())
            for it in look.interactables where it.enabled {
                guard look.offers(it.id) else {
                    silent += 1
                    if look.displayPrompt(for: it) != nil { worded.append("\(label): \(it.id)") }
                    continue
                }
                offered += 1
                seen[label, default: []].insert(it.id)
                let words = (look.displayPrompt(for: it) ?? "").lowercased()
                func inSight(_ item: String) -> Bool { look.scene.items.contains { $0.name == item && !$0.hidden } }
                if words.contains("fork") && look.tideArchive?.hasFork != true && !inSight(TideArchivePuzzle.findForkName) { nouns.append("\(label): \(it.id) \"\(words)\"") }
                if look.world == .tideArchive && ["fork", "lens ring", "collar", "rod", "pipe", "take the lens", "turn the ring"].contains(where: words.contains) && !it.id.hasPrefix("ta_return") { nouns.append("\(label): \(it.id) \"\(words)\"") }
                if it.id == Game.portalStepName { continue }          // its words say to walk into the light: walking is the action (SelfTestPortal, SelfTestFork)
                let g = framed(make())
                _ = g.drainEvents()
                let flags = g.persistentFlags.filter { g.state.has($0) }, banner = g.banner, world = g.world
                g.activate(it.id)
                let events = g.drainEvents().filter { $0 != .dormant }
                if events.isEmpty && g.banner == banner && g.world == world && g.reading == nil && !g.journal.isOpen && flags == g.persistentFlags.filter({ g.state.has($0) }) { dead.append("\(label): \(it.id)") }
            }
        }
        let everywhere = seen.values.reduce(into: Set<String>()) { $0.formUnion($1) }
        let mustWalk = ["lens_ring", Game.lampLensName, Game.portalStepName, TideArchivePuzzle.tableauLightName(.ilse), "page_15", DoorNote.itemName]
        check(mustWalk.allSatisfy(everywhere.contains), "honest: the walk reaches the things that only a frame enables (missed: \(mustWalk.filter { !everywhere.contains($0) }))")
        check(seen["portal open, no route"]?.contains(Game.portalStepName) == true && seen["back on Varrow, Oren solved"]?.contains(Game.portalStepName) != true, "honest: the doorway of light is offered while it leads somewhere and not after Oren's route is solved")
        check(offered > 60 && silent > 10, "honest: \(states.count) states walked, \(offered) prompts offered, \(silent) things left without one")
        check(dead.isEmpty, "honest: every offered action does something that can be seen or heard (dead: \(dead))")
        check(worded.isEmpty, "honest: what is not offered has no words (\(worded))")
        check(nouns.isEmpty, "honest: no words name a thing that is neither held nor in sight (\(nouns))")
        let retired = Set(IlseRoute.bayNames + IlseRoute.pipeNames + [IlseRoute.keyName, OrenRoute.collarName, TideArchivePuzzle.ringName, TideArchivePuzzle.findForkName, TideArchivePuzzle.findLensName] + TideArchivePuzzle.sluiceNames)
        check(["Ilse arrives", "Oren arrives"].allSatisfy { seen[$0].map { $0.isDisjoint(with: retired) && $0.isSuperset(of: ColumnPuzzle.seaNames + ColumnPuzzle.linkNames) } == true }, "honest: #127, #134, #136, #138: the Archive offers its valves and nothing of the retired devices, on either route")
        let took = route(.ilse)
        let page = "page_10"
        check(took.offers(page) && took.interactables.contains { $0.id == page && $0.enabled }, "honest: a page lying in the Archive is offered")
        took.activate(page); took.simulate(seconds: 0.1)
        check(took.interactables.first { $0.id == page }?.enabled == false && took.scene.items.first { $0.name == "ti_page_10" }?.hidden == true, "honest: a taken page is gone from the world and has no prompt")
    }
}
