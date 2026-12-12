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
        func route(_ side: PageAuthor, _ then: (Game) -> Void = { _ in }) -> Game {
            let g = ready(); g.state.set(Game.doorOpenFlag); g.simulate(seconds: 0.1)
            _ = g.beginRoute(side); g.simulate(seconds: Game.fadeOutSeconds + Game.holdSeconds + Game.fadeInSeconds + 0.5)
            then(g); g.simulate(seconds: 0.1)
            return g
        }
        func glass(_ then: (Game) -> Void = { _ in }) -> Game { let g = world3(); g.travel(to: .glassWood); then(g); g.simulate(seconds: 0.1); return g }
        func marks(_ g: Game) { for f in IlseRoute.markFlags + [IlseRoute.marksFlag] { g.state.set(f) } }
        func gates(_ g: Game, _ n: Int) { for f in TideArchivePuzzle.sluiceFlags.prefix(n) { g.state.set(f) } }
        let states: [(String, () -> Game)] = [
            ("fresh", { let g = world3(); g.simulate(seconds: 0.1); return g }),
            ("stones solved", { let g = world3(); g.puzzle.forceSolved(); g.simulate(seconds: 0.1); return g }),
            ("glass wood", { glass() }),
            ("mirrors and chimes solved, altar awake", { glass { $0.glass?.forceMirrorsSolved(); $0.glass?.forceChimesSolved(); $0.glass?.forceAltar() } }),
            ("returned, door shut", { let g = ready(); g.simulate(seconds: 0.1); return g }),
            ("lighthouse open", { let g = ready(); g.state.set(Game.doorOpenFlag); g.simulate(seconds: 0.1); return g }),
            ("Ilse arrives", { route(.ilse) }),
            ("Ilse, marks counted", { route(.ilse) { marks($0) } }),
            ("Ilse, catalogue done", { route(.ilse) { marks($0); $0.state.set(IlseRoute.catalogueFlag) } }),
            ("Ilse, rod held, one gate", { route(.ilse) { marks($0); $0.state.set(IlseRoute.catalogueFlag); $0.state.set(IlseRoute.keyFlag); gates($0, 1) } }),
            ("Ilse, drained", { route(.ilse) { gates($0, 3); $0.state.set(Game.routeSolvedFlag); $0.state.set(TideArchivePuzzle.drainedFlag) } }),
            ("Oren arrives", { route(.oren) }),
            ("Oren, drained", { route(.oren) { gates($0, 3); $0.state.set(Game.routeSolvedFlag); $0.state.set(TideArchivePuzzle.drainedFlag) } }),
            ("back on Varrow, Ilse", { route(.ilse) { $0.travel(to: .varrow) } }),
            ("back on Varrow, Oren", { route(.oren) { $0.travel(to: .varrow) } }),
        ]
        var offered = 0, silent = 0, dead: [String] = [], worded: [String] = [], nouns: [String] = []
        var seen: [String: Set<String>] = [:]
        for (label, make) in states {
            let look = make()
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
                if words.contains("fork") && !(look.tideArchive?.hasFork == true || inSight(TideArchivePuzzle.findForkName)) { nouns.append("\(label): \(it.id) \"\(words)\"") }
                if words.hasPrefix("take the lens") && !inSight(TideArchivePuzzle.findLensName) { nouns.append("\(label): \(it.id) \"\(words)\"") }
                if words.hasPrefix("take the rod") && !inSight(LedgerRoom.keyName) { nouns.append("\(label): \(it.id) \"\(words)\"") }
                if it.id == Game.portalStepName { continue }          // its words say to walk into the light: walking is the action (SelfTestPortal, SelfTestFork)
                let g = make()
                _ = g.drainEvents()
                let flags = g.persistentFlags.filter { g.state.has($0) }, banner = g.banner, world = g.world
                g.activate(it.id)
                let events = g.drainEvents().filter { $0 != .dormant }
                if events.isEmpty && g.banner == banner && g.world == world && g.reading == nil && !g.journal.isOpen && flags == g.persistentFlags.filter({ g.state.has($0) }) { dead.append("\(label): \(it.id)") }
            }
        }
        check(offered > 60 && silent > 10, "honest: \(states.count) states walked, \(offered) prompts offered, \(silent) things left without one")
        check(dead.isEmpty, "honest: every offered action does something that can be seen or heard (dead: \(dead))")
        check(worded.isEmpty, "honest: what is not offered has no words (\(worded))")
        check(nouns.isEmpty, "honest: no words name a thing that is neither held nor in sight (\(nouns))")
        func none(_ label: String, _ ids: [String]) -> Bool { seen[label].map { s in ids.allSatisfy { !s.contains($0) } } ?? false }
        check(none("Ilse arrives", IlseRoute.pipeNames + [TideArchivePuzzle.ringName, OrenRoute.collarName]), "honest: #127, #136, #138: Ilse, without the rod, is offered no pipe, and never Oren's ring or collar")
        check(none("Oren arrives", IlseRoute.bayNames + IlseRoute.pipeNames + [IlseRoute.keyName]), "honest: Oren is offered none of Ilse's bays, pipes or rod")
        check(none("Ilse arrives", [TideArchivePuzzle.findForkName]) && none("Oren arrives", [TideArchivePuzzle.findLensName]), "honest: #134: the tool already held is not offered again")
        let took = route(.ilse)
        took.activate(TideArchivePuzzle.findLensName); for k in 1...3 { took.advance(now: 90_000 + Double(k) * 0.05, input: InputState()) }
        check(took.scene.items.first { $0.name == TideArchivePuzzle.findLensName }?.hidden == true && !took.offers(TideArchivePuzzle.findLensName), "honest: a taken lens is gone from the world and has no prompt")
    }
}
