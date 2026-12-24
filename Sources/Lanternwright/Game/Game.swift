import Foundation
import simd

/// Owns the player, the puzzle and the simulation clock, and advances them at a fixed rate independent of the
/// display's frame rate.
final class Game {
    static let tick: Float = 1.0 / 120.0

    /// Every world's scene. The player is in exactly one of them (`world`).
    let scenes: [WorldKind: Scene]
    private(set) var world: WorldKind = .varrow
    var scene: Scene { scenes[world]! }
    var player: Player
    let state = PuzzleState()
    let animator = Animator()
    private(set) var puzzle: LighthousePuzzle!
    private(set) var glass: GlassWoodLogic?
    /// Every world's puzzle, in restore order. Saving, restoring, click routing and visuals all go through this list.
    private(set) var puzzles: [WorldPuzzle] = []
    /// S03.6: the plates beside the lighthouse door.
    private(set) var tonePlates: TonePlatePuzzle!
    /// S03.7: the lens ring and Oren's portal in the lens room.
    private(set) var lensPortal: LensPortalPuzzle!
    /// S03.8: the route whose entry the next arrival in the Glass Wood is (set by `beginRoute`, used once by `travel`).
    var pendingEntry: PageAuthor?
    private var worldInteractables: [WorldKind: [Interactable]] = [:]
    var interactables: [Interactable] { worldInteractables[world] ?? [] }
    /// P02.0: the boxes of a world other than the one the player is in (the puzzle graph reads where machines and pages stand from them).
    func interactables(in kind: WorldKind) -> [Interactable] { worldInteractables[kind] ?? [] }
    private(set) var hovered: Interactable?
    var journal = JournalState()
    /// The story beyond the flags (S03.1): glyphs understood, contradictions resolved. The route flags are in `state`.
    var story = StoryState()
    /// 0...1 white fade used when stepping through a lens to another world.
    private(set) var whiteout: Float = 0
    /// Text shown over the white (nil = none).
    private(set) var whiteCaption: String?
    /// True while a world change is in progress: the player stands still and nothing is hoverable.
    private(set) var isTraveling = false
    /// A line of text shown over the world for a few seconds (nil = none).
    private(set) var banner: String?
    /// F05 S1: a small card of text being read in the world (the door note). Not modal: movement goes on, a click or the pause key puts it away, and so does walking away from it.
    private(set) var reading: String?
    private var readingFrom = SIMD3<Float>(0, 0, 0)
    private(set) var bannerSerial = 0

    private var accumulator: Float = 0
    private var lastTime: Double?
    private(set) var time: Float = 0
    private var pending: [GameEvent] = []
    private var doorTries = 0
    /// The resting model matrix of each uncollected page (the gust flutter is applied on top of it).
    private var pageModels: [Int: float4x4] = [:]
    private var lastDoorTry: Float = -100
    /// Footfalls since start; audio compares against the last value it saw.
    private(set) var footfalls = 0
    private(set) var lastFootWasRun = false

    init(scenes: [WorldKind: Scene]) {
        precondition(scenes[.varrow] != nil, "the game always has Varrow")
        self.scenes = scenes
        player = Player(position: Layout.dockEnd, yaw: Layout.spawnYaw)
        puzzle = LighthousePuzzle(scene: scenes[.varrow]!, state: state, animator: animator) { [weak self] in self?.pending.append($0) }
        if let gw = scenes[.glassWood] {
            glass = GlassWoodLogic(scene: gw, state: state, animator: animator, emit: { [weak self] in self?.pending.append($0) },
                                   revealPage: { [weak self] n, announce in self?.revealPage(n, announce: announce) },
                                   showBanner: { [weak self] t in self?.showBanner(t) },
                                   setEnabled: { [weak self] id, on in self?.setInteractable(id, enabled: on) })
        }
        tonePlates = TonePlatePuzzle(state: state, animator: animator, emit: { [weak self] in self?.pending.append($0) },
                                     gateReady: { [weak self] in self?.gate.ready ?? false }, gateCue: { [weak self] in self?.gate.cue }, say: { [weak self] in self?.showBanner($0) },
                                     sealed: { [weak self] in self?.platesSealed ?? false })
        lensPortal = LensPortalPuzzle(scene: scenes[.varrow]!, state: state, emit: { [weak self] in self?.pending.append($0) }, gate: { [weak self] in self?.gate ?? GateState.evaluate(altarSolved: false, pages: [], resolved: []) }, say: { [weak self] in self?.showBanner($0) },
                                     sealed: { [weak self] in self?.portalSealed ?? false })
        tonePlates.hint = { [weak self] in self?.logNote("plates_hint") }
        tonePlates.struck = { [weak self] in if let self { self.lastPlateStrike = self.time } }
        puzzles = [puzzle] + [tonePlates as WorldPuzzle, lensPortal as WorldPuzzle] + (glass.map { [$0] } ?? [])
        if Game.tideArchiveEnabled {
            let t = TideArchivePuzzle(state: state, animator: animator, emit: { [weak self] in self?.pending.append($0) }, level: { [weak self] in Tide.level(self?.time ?? 0) },
                                      scene: { [weak self] in self.flatMap { $0.scenes[$0.routeWorld] } }, solved: { [weak self] in self.map { $0.shelves == nil ? $0.routeSolved : $0.state.has(TideArchivePuzzle.drainedFlag) } ?? false })
            tideArchive = t
            puzzles.append(t)
            let r = IlseRoute(state: state, animator: animator, emit: { [weak self] in self?.pending.append($0) }, scene: { [weak self] in self?.scenes[.tideArchive] }, tide: t,
                              route: { [weak self] in self?.chosenPath }, level: { [weak self] in Tide.level(self?.time ?? 0) }, player: { [weak self] in self?.player.position ?? .zero },
                              inArchive: { [weak self] in self.map { $0.realArchive && $0.chosenPath != nil } ?? false })
            ilseRoute = r
            r.nudge = { [weak self] in self?.nudgeGuide() }
            let o = OrenRoute(state: state, animator: animator, emit: { [weak self] in self?.pending.append($0) }, scene: { [weak self] in self?.scenes[.tideArchive] }, route: { [weak self] in self?.chosenPath },
                              clock: { [weak self] in self?.time ?? 0 }, nudge: { [weak self] in self?.nudgeGuide() })
            orenRoute = o
            t.componentLit = { [weak self] k in !(OrenRoute.windowsFeedRing && self?.chosenPath == .oren) || (self?.orenRoute?.lit(k) ?? true) }
            t.touchHolds = { [weak self] in !(IlseRoute.pipesReplaceTouch && self?.chosenPath == .ilse) }
            t.ringWorks = { [weak self] in !(IlseRoute.pipesReplaceTouch && self?.chosenPath == .ilse) }
            if ColumnPuzzle.enabled && scenes[.tideArchive] != nil {                        // F11 B6: the water columns replace the fork, the pipes, the orrery and the ring
                ilseRoute = nil; orenRoute = nil
                let c = ColumnPuzzle(state: state, emit: { [weak self] in self?.pending.append($0) }, scene: { [weak self] in self?.scenes[.tideArchive] }, tide: t,
                                     sea: { [weak self] in Tide.level(self?.time ?? 0) }, clock: { [weak self] in self?.time ?? 0 })
                c.load([])
                columns = c; puzzles.append(c)
                let d = ShelfAndDome(state: state, emit: { [weak self] in self?.pending.append($0) }, scene: { [weak self] in self?.scenes[.tideArchive] }, sea: { [weak self] in Tide.level(self?.time ?? 0) })
                d.onRead = { [weak self] in self?.readNote(Story.ledgerHalfID) }
                d.watched = { [weak self] in self.map { $0.world == .tideArchive && !$0.isTraveling && !$0.behindTitle } ?? false }
                d.onEnd = { [weak self] in self?.showBanner(Story.archiveEndLine) }
                d.load(nil)
                t.drainSolvesRoute = false
                shelves = d; puzzles.append(d)
            } else { puzzles.append(r); puzzles.append(o) }
        }
        if tideArchive != nil, scenes[.tideArchive] == nil { scenes[.glassWood]?.update(ChainMap.interactableName) { $0.hidden = false } }          // S04.9: with no Archive built the Glass Wood's own chain map stands in
        buildInteractables()
        if scenes[.twoLamps] != nil {                                                   // F13: the finale
            let l = TwoLampsPuzzle(state: state, emit: { [weak self] in self?.pending.append($0) }, scene: { [weak self] in self?.scenes[.twoLamps] }, route: { [weak self] in self?.chosenPath })
            l.here = { [weak self] in self.map { $0.world == .twoLamps && !$0.behindTitle } ?? false }
            l.feet = { [weak self] in self?.player.position ?? .zero }
            l.place = { [weak self] id, at in self?.moveInteractable(id, to: at) }
            l.enable = { [weak self] id, on in self?.setInteractable(id, enabled: on) }
            l.onEnd = { [weak self] e in self?.closeStory(e) }
            lamps = l; puzzles.append(l); l.load(nil)
        }
    }
    /// F13: the Two Lamps; nil without that world's scene.
    private(set) var lamps: TwoLampsPuzzle?

    /// S04.6/S04.9: the Tide Archive's key puzzle. ON by default since S04.9; `LW_TIDE_ARCHIVE=0` is the dev switch back to the old placeholder (the route leads to the Glass Wood and nothing is solved there). Without the Archive's scene in `Game(scenes:)` the Glass Wood stands in for it.
    nonisolated(unsafe) static var tideArchiveEnabled = ProcessInfo.processInfo.environment["LW_TIDE_ARCHIVE"] != "0"
    private(set) var tideArchive: TideArchivePuzzle?
    /// F11 B6: the Archive's water columns; nil without the Archive's scene (or with them switched off for the old devices' tests).
    private(set) var columns: ColumnPuzzle?
    /// F12.11/12: what follows the drain (the Ledger Lift, the Chain Lamp); nil exactly when `columns` is.
    private(set) var shelves: ShelfAndDome?
    /// S05.3: Ilse's site (A0 marks, I1 catalogue, I2 pipes); nil with the Archive switched off.
    private(set) var ilseRoute: IlseRoute?
    /// S05.3 (B5): Oren's site (O1 the orrery; O2 is the ring, fed by its windows); nil with the Archive switched off.
    private(set) var orenRoute: OrenRoute?
    /// B5 (Q86): a puzzle asked too early (before the tide marks are counted) flares the guide light for `nudgeSeconds`; `guideFlare` is how bright it is now (1 normally).
    static let nudgeSeconds: Float = 3
    private var nudgeUntil: Float = -1
    /// B7 (Q102): how nearly the beam reaches each of the mirror court's three receivers, 0...1 (nil off the Glass Wood).
    var receiverNear: [Float] { glass?.receiverNear ?? [0, 0, 0] }
    /// B7 (Q104): the orrery's collar is on a notch with an arm still to catch (false off Oren's route).
    var collarNotchHasArm: Bool { (orenRoute?.isActive ?? false) && orenRoute?.notchHasArm == true }
    func nudgeGuide() { nudgeUntil = time + Game.nudgeSeconds }
    var guideFlare: Float { time < nudgeUntil ? 1.9 : 1 }
    /// Metres from the player to the nearest water the tide moves (the Archive's galleries): the wash is loud beside it and gone far from it. The stand-in's water is a notional spot west of the arrival pad; builder A's world replaces it with the gallery's surface (the nearest point of `ti_gallery_water`).
    var archiveWaterDistance: Float {
        guard realArchive else { return TideStandIn.waterDistance(from: player.position) }
        if archiveWaterDepth > 0 { return 0 }
        let p = SIMD2(player.position.x, player.position.z)
        return max(0, (ArchiveLayout.sluiceSites.map { simd_length(p - $0) }.min() ?? 60) - ArchiveLayout.sluiceFlat)
    }
    /// True when the player is in builder A's Archive world (rather than the Glass Wood standing in for it).
    var realArchive: Bool { world == .tideArchive && scenes[.tideArchive] != nil }
    /// The version of the remembered moment on the Archive's wall now (nil: dark): builder A draws `ShadowTableaux.archive.figures(tableauShown)` on `ti_tableau_wall`.
    var tableauShown: PageAuthor? { tideArchive?.tableauShown }

    /// Show text over the world; it stays for a time proportional to its length, unless replaced by a newer line.
    func showBanner(_ text: String) {
        banner = text
        bannerSerial += 1
        let serial = bannerSerial
        animator.after(Game.bannerSeconds(text)) { [weak self] in
            if self?.bannerSerial == serial { self?.banner = nil }
        }
    }
    /// How long a banner stays: a base time plus a little per character.
    static func bannerSeconds(_ text: String) -> Float { 3.5 + Float(text.count) * 0.055 }

    /// Pages that are standing in their world right now (1-4 on Varrow, 5 at the Glass Wood's arrival, 6-8 once their puzzle has revealed them).
    private(set) var shownPages: Set<Int> = [1, 2, 3, 4, 5, 9]
    /// F03 #43: a page is no longer announced (no chime, banner or HUD marker): the player finds it by looking. The journal marker is kept for a collected page that
    /// has not been read, which does not happen while a pickup opens the journal on that page, so it stays false.
    var pageWaiting: Bool { false }

    /// Make a hidden journal page visible and readable (puzzles call this as a reward). F03 #43: it just appears, where it fell: nothing announces it.
    private func revealPage(_ n: Int, announce: Bool) {
        guard !state.has("page_\(n)") else { return }
        shownPages.insert(n)
        if announce && PageFold.numbers.contains(n) && foldStart[n] == nil { foldStart[n] = time; return }         // F07 A-fold: the folded sheet opens first (`syncPageFolds` finishes the reveal)
        finishReveal(n)
    }
    private func finishReveal(_ n: Int) {
        scenes[.glassWood]?.update("page_\(n)") { $0.hidden = false }
        setInteractable("page_\(n)", enabled: true)
    }

    // MARK: Oren's folded pages (F07 A-fold)

    /// When each of Oren's folded pages (6, 7, 8) began to open (game time), and the fold state last applied to the scene (so it is written only when it changes).
    private var foldStart: [Int: Float] = [:]
    private var foldApplied: [Int: PageFold.State] = [:]
    /// Pages 6-8 stand folded in the Glass Wood until their puzzle opens them: closed while unrevealed, opening for `PageFold.duration` s after the puzzle, gone once the readable page lies there (also for a
    /// restored game: no fold, the page is simply there).
    private func syncPageFolds() {
        guard let sc = scenes[.glassWood] else { return }
        for n in PageFold.numbers {
            guard let base = pageModels[n] else { continue }
            if let t0 = foldStart[n] {
                let p = (time - t0) / PageFold.duration
                if p >= 1 { foldStart[n] = nil; finishReveal(n); PageFold.apply(.gone, page: n, base: base, in: sc); foldApplied[n] = .gone }
                else { PageFold.apply(.opening(p), page: n, base: base, in: sc); foldApplied[n] = .opening(p) }
            } else {
                let want: PageFold.State = (shownPages.contains(n) || state.has("page_\(n)")) ? .gone : .folded
                if foldApplied[n] != want { PageFold.apply(want, page: n, base: base, in: sc); foldApplied[n] = want }
            }
        }
    }

    /// Varrow only (most tests need nothing else).
    convenience init(scene: Scene) { self.init(scenes: [.varrow: scene]) }

    /// Home-island atmosphere that answers to what you have done: the mist thins once you have been through the lens, and
    /// a lighthouse beam fades in once the lamp is lit. Both ease slowly (the renderer reads them).
    private(set) var mistScale: Float = 1
    private(set) var beamAmount: Float = 0
    static let thinMist: Float = 0.45
    private var atmosphereTargets: (mist: Float, beam: Float) { (state.has("lensTouched") ? Game.thinMist : 1, state.has("lighthouseLit") ? 1 : 0) }
    /// Jump the slow atmosphere easing to where it is heading (loading a save, `--state`).
    func settleAtmosphere() { (mistScale, beamAmount) = atmosphereTargets }
    /// Auto-run: while on, moving means running (R toggles). (F07 B-run, #73: there is no longer a "Hold Shift to run" line after 45 s of walking: it was a tutorial remark with no meaning in the
    /// world, and the controls screen already says it. Page 9 has the keepers' rule about running.)
    private(set) var autoRun = false
    static let ownFlags = ["lensTouched", Game.routeSolvedFlag, Game.pathIlseFlag, Game.pathOrenFlag, Game.doorOpenFlag, Game.portalOpenFlag]
    /// 0...1: how far the "look closer" zoom has eased in (right mouse button or Z).
    private(set) var zoomAmount: Float = 0
    /// 0...1: how far into a run the player is (eased), which widens the view a little: speed you can see.
    private(set) var runBlend: Float = 0
    static let runFovBoost: Float = 0.10                 // radians at a full run (about 5.7 degrees)
    var camera: Camera { var c = player.camera; c.fovY = LookCloser.fov(zoom: zoomAmount) + Game.runFovBoost * runBlend * (1 - zoomAmount); return c }

    /// The ground material under the player's feet (drives footstep sounds).
    /// The weighted version (for the footstep voice), and the dock plank under the foot.
    /// S03.5b: inside the open tower the footstep voice stands on the interior's own floors (stone flags in the ground room, boards on the stair and in the lens room); outside, the scene's ground.
    private var interiorSurface: SurfaceKind? {
        interiorApplied && world == .varrow ? interior.surface(x: player.position.x, z: player.position.z, feetY: player.position.y) : nil
    }
    /// S04.4b: the Archive's floors underfoot: wet slate in the galleries, brass grating over the sluice channels, and the water over either (ankle-deep at the most). The stand-in's floors and water are
    /// `TideStandIn`'s; builder A's world (S04.3) feeds `archiveFloor` and `archiveWaterDepth` from its own gallery floors and the water's surface height instead.
    enum ArchiveFloor { case slate, grating }
    var archiveActive: Bool { tideArchive != nil && world == routeWorld && chosenPath != nil }
    var archiveFloor: ArchiveFloor { realArchive ? TideSpots.floor(at: player.position) : TideStandIn.floor(at: player.position) }
    /// Metres of water over the floor at the player's feet (0 dry), from the same tide the gates and the water use.
    var archiveWaterDepth: Float {
        realArchive ? { let ground = scene.groundHeight(x: player.position.x, z: player.position.z)
                        // F09.4 (#108): the sea's tide in the channels, or the Great Ledger gallery's own water, whichever stands deeper at the feet.
                        return max(Tide.depth(ground: ground, time: time), ArchiveStory.galleryDepth(at: SIMD2(player.position.x, player.position.z), ground: ground)) }()
                    : TideStandIn.waterDepth(tide: Tide.level(time), at: player.position)
    }
    /// How wet the floor is for the step's sound: 0 dry ... 1 wet at about 8 cm of water.
    var archiveWetness: Float { smoothstep(0.0, 0.08, archiveWaterDepth) }
    /// The ground height the water sounds (the splash, the entering and leaving) are measured against: the scene's ground, or in the Archive the floor under the water (negative once there is about 8 cm of water over it).
    var waterGroundHeight: Float { archiveActive ? 0.1 - 1.2 * archiveWaterDepth : scene.groundHeight(x: player.position.x, z: player.position.z) }          // a dry floor sits 0.1 m above the waterline; ten centimetres of water is where wading begins
    var surfaceMix: (mix: StepMix, pebble: Float) {
        if archiveActive {
            var m = StepMix(repeating: 0)
            let wet = archiveWetness
            switch archiveFloor {
            case .slate: m[StepMaterial.stone.rawValue] = 1                                                                                                  // F09.4 (#108): stone stays stone (the wet-sand grains under it read as dry sand); the water's own splash (`stepSplash`, from the depth) does the wet
            case .grating: m[StepMaterial.wood.rawValue] = 0.45 * (1 - 0.3 * wet); m[StepMaterial.stone.rawValue] = 0.55 + 0.45 * 0.3 * wet     // brass grating: a hollow board and the stone beneath
            }
            return (m, 0)
        }
        if let k = interiorSurface {
            var m = StepMix(repeating: 0)
            m[(k == .wood ? StepMaterial.wood : StepMaterial.stone).rawValue] = 1
            return (m, 0)
        }
        return scene.surfaceMix(x: player.position.x, z: player.position.z)
    }
    var currentPlank: Int { scene.plankIndex(x: player.position.x, z: player.position.z) }
    /// 0...1: how hollow the dock sounds under the feet (from the clearance under the planks).
    var currentHollowness: Float { archiveActive ? (archiveFloor == .grating ? 0.85 : 0) : scene.hollowness(x: player.position.x, z: player.position.z) }
    var currentSurface: SurfaceKind { archiveActive ? .stone : (interiorSurface ?? scene.surface(x: player.position.x, z: player.position.z)) }

    /// Events since the last call (audio and UI consume these).
    func drainEvents() -> [GameEvent] { defer { pending = [] }; return pending }

    // MARK: Interactables

    private func buildInteractables() {
        let varrow = scenes[.varrow]!
        var list: [Interactable] = []
        for id in StoneID.allCases {
            let p = id.position
            list.append(Interactable(id: "stone_\(id.name)",
                                     min: SIMD3(p.x - 0.95, p.y, p.z - 0.95), max: SIMD3(p.x + 0.95, p.y + StoneID.height + 1.4, p.z + 0.95),
                                     prompt: "Touch the stone"))
        }
        for n in StoryPages.varrowIDs {
            let p = PuzzleProps.pagePosition(n, scene: varrow)
            pageModels[n] = PuzzleProps.pageLie(n, scene: varrow).model
            list.append(Interactable(id: "page_\(n)", min: p - SIMD3(0.5, 0.3, 0.5), max: p + SIMD3(0.5, 0.4, 0.5),
                                     prompt: "Read the page", reach: 3.4))
        }
        // F01 W4.2 phase 1: the lighthouse door can be tried. It is locked (what is behind it is the user's choice: see INSPECT.md).
        let lh = Layout.lighthouse, doorZ = lh.z + 4.25
        list.append(Interactable(id: "lh_door", min: SIMD3(lh.x - 0.65, lh.y, doorZ - 0.35), max: SIMD3(lh.x + 0.65, lh.y + 2.4, doorZ), prompt: "Try the door", reach: 4))       // ends at the door's face (S03.4: it used to stand 0.45 m proud, which put it in front of the note nailed there, and a ray picks the nearest box)
        // S03.6: the three tone plates beside the door (always there to touch; they ring, and answer only when the gate is ready).
        for (k, name) in TonePlates.names.enumerated() {
            let c = TonePlates.world(k), s = TonePlates.size
            list.append(Interactable(id: name, min: SIMD3(c.x - 0.2, c.y - s.y / 2, c.z - 0.2), max: SIMD3(c.x + 0.2, c.y + s.y / 2, c.z + 0.25), prompt: "Touch the plate", reach: 3.4))
        }
        // S03.4: the note nailed to the door (enabled only while it is shown: `syncDoorNote`).
        let dn = DoorNote.worldCenter, dns = DoorNote.size
        list.append(Interactable(id: DoorNote.itemName, min: SIMD3(dn.x - dns.x / 2 - 0.05, dn.y - dns.y / 2 - 0.05, dn.z - 0.05), max: SIMD3(dn.x + dns.x / 2 + 0.05, dn.y + dns.y / 2 + 0.05, dn.z + 0.08),
                                 prompt: "Read the note", reach: 3.4, enabled: false))
        // F09.8 (#114): the first note, on the door from the start until the player has been through the lens and come back (then the return note takes over).
        let fn = DoorNote.firstWorldCenter, fns = DoorNote.size
        list.append(Interactable(id: DoorNote.firstItemName, min: SIMD3(fn.x - fns.x / 2 - 0.05, fn.y - fns.y / 2 - 0.05, fn.z - 0.05), max: SIMD3(fn.x + fns.x / 2 + 0.05, fn.y + fns.y / 2 + 0.05, fn.z + 0.08),
                                 prompt: "Read the note", reach: 3.4, enabled: true))
        list.append({ var q = QuayMarker.interactable(scene: varrow); q.reach = Game.quayLampReach; return q }())          // F09.8: the unfinished quay's dark lamp
        list.append(QuayMarker.postInteractable(terrain: varrow.terrain!))          // F12.7: and the mooring post's lantern at the water's edge
        // S03.7: the lens ring in the lens room (enabled while the lighthouse is open: `syncInterior`).
        let ringC = Layout.lighthouse + SIMD3(0, LensPortalProps.ringY, 0), rr = LighthouseInterior.ringOuter + 0.15
        list.append(Interactable(id: "lens_ring", min: ringC - SIMD3(rr, 0.3, rr), max: ringC + SIMD3(rr, 0.3, rr), prompt: "Turn the ring  \u{2039} \u{203A}", reach: 3.4, enabled: false))
        // S03.8: the lens above the ring: touching it begins Ilse's route (enabled while the lighthouse is open).
        let lc = Landmarks.lensPosition
        // The box covers the sphere's upper part only (from 0.55 m below its centre): a ray from a player's eye to the RING below it must not pass through it (a ray picks the nearest box).
        list.append(Interactable(id: Game.lampLensName, min: lc - SIMD3(0.7, 0.55, 0.7), max: lc + SIMD3(0.7, 0.8, 0.7), prompt: "Touch the lens", reach: 3.4, enabled: false))
        let l = PuzzleProps.lensRestPosition
        // F08.1 (Q35): the open doorway of light in the lens room's north window names whose way it is; stepping into it is what begins Oren's route (`checkPortalStep`), the click does nothing.
        let pc = Layout.lighthouse + SIMD3(cos(LighthouseInterior.portalAngle) * 2.0, LighthouseInterior.lensFloorY + 1.1, sin(LighthouseInterior.portalAngle) * 2.0)
        list.append(Interactable(id: Game.portalStepName, min: pc - SIMD3(0.6, 1.0, 0.3), max: pc + SIMD3(0.6, 0.9, 0.3), prompt: "Step into the light", reach: 3.4, enabled: false))
        list.append(Interactable(id: "lens", min: l - SIMD3(1.3, 1.3, 1.3), max: l + SIMD3(1.3, 1.3, 1.3), prompt: "Touch the lens", reach: 5))
        worldInteractables[.varrow] = list

        if scenes[.glassWood] != nil {
            let r = GlassLayout.returnLens
            var gwList = [Interactable(id: "gw_return", min: r - SIMD3(1.3, 1.3, 1.3), max: r + SIMD3(1.3, 1.3, 1.3), prompt: "Return through the lens", reach: 5)]
            gwList += glass?.interactables() ?? []
            for n in StoryPages.glassIDs {
                let p = GlassPuzzleProps.pagePosition(n, scene: scenes[.glassWood]!)
                pageModels[n] = GlassPuzzleProps.pageLie(n, scene: scenes[.glassWood]!).model
                gwList.append(Interactable(id: "page_\(n)", min: p - SIMD3(0.5, 0.3, 0.5), max: p + SIMD3(0.5, 0.4, 0.5),
                                           prompt: "Read the page", reach: 3.4, enabled: n == 5))     // 6-8 are revealed by the puzzles
            }
            if tideArchive != nil, routeWorld == .glassWood { gwList += TideStandIn.interactables(scene: scenes[.glassWood]!) }          // the stand-in's gates, ring and finds
            worldInteractables[.glassWood] = gwList
        }
        if scenes[.twoLamps] != nil {
            worldInteractables[.twoLamps] = TwoLampsPuzzle.interactables()
            let c = Game.newLensCentre, h = SIMD3<Float>(repeating: 0.24)
            worldInteractables[.varrow]!.append(Interactable(id: Game.newLensName, min: c - h, max: c + h, prompt: "Touch the new lens", reach: 3.4, enabled: false))
        }
        if scenes[.tideArchive] != nil { worldInteractables[.tideArchive] = TideSpots.interactables(scene: scenes[.tideArchive]!) }
    }

    private func moveInteractable(_ id: String, to c: SIMD3<Float>) {
        for kind in worldInteractables.keys {
            guard let i = worldInteractables[kind]?.firstIndex(where: { $0.id == id }) else { continue }
            let it = worldInteractables[kind]![i], d = c - (it.min + it.max) / 2
            worldInteractables[kind]![i].min += d; worldInteractables[kind]![i].max += d
        }
    }
    private func setInteractable(_ id: String, enabled: Bool) {
        for kind in worldInteractables.keys {
            if let i = worldInteractables[kind]?.firstIndex(where: { $0.id == id }) { worldInteractables[kind]![i].enabled = enabled }
        }
    }

    /// True when what the crosshair is on has already done its job (a solved stone, a heard account...): it still responds, but the
    /// crosshair looks quieter, so the player can tell the unfinished from the finished at a glance. No sound, no text.
    /// F08.1 (Q35): the prompt as shown. At the fork (the gate ready, no route chosen: `exitLightsOn`) each exit names the sibling whose way it is; before that and after, the plain words, so no text
    /// appears once the choice is made and nothing is named on a lens that does not yet begin a route.
    static let portalStepName = "lh_portal_step"
    var hoverPrompt: String? { hovered.flatMap { displayPrompt(for: $0) } }
    /// The words the crosshair shows on `h` (B6: also what a player reads of a thing in sight).
    func displayPrompt(for h: Interactable) -> String? {
        guard offers(h.id) else { return nil }                                  // F11 B5: no words for what cannot happen
        if let p = columns?.prompt(h.id) { return p }                           // F11 C7: a valve says which way it will turn
        if let l = lamps, l.handles(h.id), let p = l.prompt(h.id, right: slideRight) { return p }          // F13
        guard exitLightsOn else { return h.id == Game.portalStepName ? nil : h.prompt }
        switch h.id {
        case Game.lampLensName: return "Ilse\u{2019}s way: touch the lens"
        case "lens_ring": return "Oren\u{2019}s way: turn the ring  \u{2039} \u{203A}"
        case Game.portalStepName: return "Oren\u{2019}s way: step into the light"
        default: return h.prompt
        }
    }
    var hoveredFinished: Bool {
        guard let id = hovered?.id else { return false }
        if id.hasPrefix("stone_") { return state.has("solved") }
        if id.hasPrefix("gw_mirror_") || id.hasPrefix("gw_pane_") { return state.has("gw_mirrors") }
        if id.hasPrefix("gw_chime_") { return state.has("gw_chimes") }
        if id == "gw_altar_ilse" { return state.has("gw_ilse_heard") }
        if id == "gw_altar_oren" { return state.has("gw_oren_heard") }
        return false
    }

    /// What the crosshair is on right now (nil while reading or fading out).
    func updateHover() {
        hovered = (journal.isOpen || whiteout > 0 || isTraveling) ? nil : Interaction.pick(origin: camera.position, dir: camera.forward, in: interactables.filter { offers($0.id) })
    }

    func activate(_ id: String) {
        if id == "lens_ring" { lensPortal.turn(ringClickSteps()); return }              // before the puzzle's own handler, which would always turn it one way
        if id == TideArchivePuzzle.ringName {
            tideArchive?.turn(ringClickSteps(for: id))                                 // (the puzzle itself refuses without a lens)
            return
        }
        if Game.stonesWaitForQuay, id.hasPrefix("stone_"), !state.has(Game.quaySeenFlag), !puzzle.isSolved, let stone = StoneID.allCases.first(where: { "stone_\($0.name)" == id }) {
            let knewAll = allStonesStruck
            puzzle.hear(stone)                                                                 // F09.8: the stone rings and goes into the Notebook; it does not wake yet
            earlyStrikes += 1
            let lit = allStonesStruck                                                          // F11 B2 (#121): the light is for a player who has tried all three stones before seeing the quay, not for the first or second
            if earlyStrikes == 1 || (lit && !knewAll) || time - lastEarlyLine >= Game.earlyLineGap { lastEarlyLine = time; showBanner(lit ? Story.earlyStrikeLightLine : Story.earlyStrikeLine) }          // B8 (Q132): say that it rang and did not take (first, when the light appears, and after a long gap), without naming the quay
            if lit { quayHintUntil = time + Game.quayHintSeconds; nudgeGuide() }                // B7 (Q106): a light shows the way to the quay, as the Archive's does for a puzzle asked too early (Q86)
            return
        }
        if let l = lamps, id.hasPrefix("tl_slider") { l.slide(id, by: ringClickSteps(for: id) * slideRight, click: true); return }          // F13
        if id == Game.newLensName { fadeThrough(to: .twoLamps); return }
        if let owner = puzzles.first(where: { $0.handles(id) }) {
            owner.activate(id)
        } else if id.hasPrefix("page_"), let n = Int(id.dropFirst(5)) {
            collectPage(n)
        } else if id == DoorNote.itemName || id == DoorNote.firstItemName {
            readNote(id)
        } else if id == QuayMarker.interactableName || id == QuayMarker.postInteractableName {
            let waking = !state.has(Game.quaySeenFlag)                  // F12.7 (#142): this touch, not the walk up, is what wakes the stones
            state.set(Game.quaySeenFlag)
            let struckEarly = StoneID.allCases.contains { state.has(Notebook.struckFlag($0)) }          // saved, so it holds after quit and resume
            showBanner(waking && struckEarly ? Story.quayLampAfterStrikeLine : Story.quayLampLine)
        } else if id == ChainMap.interactableName {
            readMap()
        } else if id == Game.lampLensName {
            touchLampLens()
        } else if id == "lh_door" {
            // The harder and longer the player tries (repeated attempts within about 4 s), the harder the door knocks and the longer it rattles (F03 A2).
            doorTries = (time - lastDoorTry < 4.0) ? doorTries + 1 : 0
            lastDoorTry = time
            pending.append(.doorTry(min(1, 0.45 + 0.2 * Float(doorTries))))
            pending.append(.chime(.doorLocked))
            // F06 B2b (Q22): once the player has come back with the altar solved, the same door says, quietly, that the stones beside it are the way (no marker).
            showBanner(hasReturned ? Story.doorLockedReturned : "Locked. The keeper took the key with her.")
        } else if id == "lens" {
            touchLens()
        } else if id == "gw_return" || TideSpots.returnIDs.contains(id) || TwoLamps.returnIDs.contains(id) {
            fadeThrough(to: .varrow)
        }
    }

    // MARK: The inside of the lighthouse (S03.5)

    /// Set when the lighthouse door is open (S03.6's tone plates set it; a test hook can too). Saved with the game's own flags.
    static let doorOpenFlag = "door_open", portalOpenFlag = "portal_open"
    /// F09.8 (#113), F12.7 (#142): set once the player has touched the unfinished quay's lamp (the name is older, and is kept for saves). Until then the three stones only ring (they are not yet awake: the order is quay, "it does not rise", then the search for what raises it).
    static let quaySeenFlag = "quay_seen"
    /// Debug/revert switch: false makes the stones answer from the start, as before F09.8.
    nonisolated(unsafe) static var stonesWaitForQuay = true
    /// The inside: its floors (feet-aware) and wall colliders, used only while `door_open` is set.
    let interior = LighthouseInterior()
    private(set) var interiorApplied = false

    /// Make the scene match `door_open`: the solid tower core becomes the hollow ring of wall colliders (with the door as a gap) and the inside is drawn, or the reverse.
    /// How far the door leaf is swung (radians; 0 shut) and how far it opens: about 80 degrees, over `doorSwingSeconds`.
    private(set) var doorAngle: Float = 0
    static let doorSwing: Float = 1.4, doorSwingSeconds: Float = 1.6

    private func setDoorAngle(_ a: Float) {
        doorAngle = a
        scenes[.varrow]?.update("lh_door_leaf") { $0.uniforms.model = Lighthouse.doorLeafModel(open: a) }
    }

    /// `snap`: a loaded game shows the door as it was left, at once; in play it swings.
    func syncInterior(snap: Bool = false) {
        let open = state.has(Game.doorOpenFlag)
        guard open != interiorApplied, let sc = scenes[.varrow] else { return }
        interiorApplied = open
        let from = doorAngle, to: Float = open ? Game.doorSwing : 0
        if snap { setDoorAngle(to) }
        else { animator.tween(duration: Game.doorSwingSeconds, ease: .inOutCubic) { [weak self] t in self?.setDoorAngle(from + (to - from) * t) } }
        setInteractable("lh_door", enabled: !open)                             // an open door is not tried
        setInteractable("lens_ring", enabled: open)
        setInteractable(Game.lampLensName, enabled: open)
        let o = interior.origin
        func isTowerCore(_ c: CylinderCollider) -> Bool { c.center == o && abs(c.radius - Lighthouse.colliderRadius) < 1e-4 }
        let ring = interior.wallColliders()                                                    // exactly what was added (deterministic), so closing removes exactly that
        func isInteriorPiece(_ c: CylinderCollider) -> Bool { ring.contains { $0.center == c.center && $0.radius == c.radius && $0.minY == c.minY && $0.maxY == c.maxY } }
        if open {
            sc.colliders.cylinders.removeAll(where: isTowerCore)
            sc.colliders.cylinders += ring
        } else {
            sc.colliders.cylinders.removeAll(where: isInteriorPiece)
            sc.colliders.addCylinder(center: o, radius: Lighthouse.colliderRadius, minY: Layout.lighthouse.y - 1, maxY: Layout.lighthouse.y + 30)
        }
        for name in [LighthouseInterior.wallName, LighthouseInterior.stairName, LighthouseInterior.fittingsName, LighthouseInterior.windowPanesName, LighthouseInterior.ringName, LensPortalProps.receiverName, LensPortalProps.beamName] + LensPortalProps.lampNames { sc.update(name) { $0.hidden = !open && !LighthouseInterior.shownForTools } }
    }

    // MARK: The answer phrase (S03.4: builder A plays it)

    /// F11 B4 (#126): the phrase is the door's answer, so it has to be there to be heard. It rings on the return, on coming within this distance of the door, and once per beam cycle while the player stays.
    static let answerPhraseRadius: Float = 40
    /// From coming to the door to the ring; from the return to the ring (the white has cleared); how soon after a ring a new approach may ring again; how long after a plate is struck the lamp holds back.
    static let answerArrivalDelay: Float = 0.4, answerReturnDelay: Float = 0.6, answerRearm: Float = 6, answerPlateHush: Float = 8
    private var signalOrigin: Float = 0
    private var wasNearDoor = false
    private var returnRing = false, returnDue = false, arrivalRing = false
    private var lastPhrase: Float = -100, lastPlateStrike: Float = -100
    /// The lamp is waiting: the altar is solved, and the player has neither opened the door nor begun a route.
    var answerPhraseOpen: Bool { state.has("gw_end") && !state.has(Game.doorOpenFlag) && chosenPath == nil }
    /// Where the beam's signal cycle stands. The phrase sounds as this passes `BeamSignal.ringClock`, which is when the beam begins to flash it.
    var signalClock: Float {
        let t = (time - signalOrigin).truncatingRemainder(dividingBy: BeamSignal.period)
        return t < 0 ? t + BeamSignal.period : t
    }
    private func ringIn(_ delay: Float) { signalOrigin = time + delay - BeamSignal.ringClock }

    /// Each tick: an approach restarts the beam's cycle just before its flashes; the ring goes with the flashes.
    private func updateAnswerPhrase() {
        guard world == .varrow, !isTraveling, answerPhraseOpen else { wasNearDoor = false; return }
        let door = Layout.Navigation.signalDoorPoint
        let near = simd_length(SIMD2(player.position.x - door.x, player.position.z - door.z)) <= Game.answerPhraseRadius
        if returnDue { returnDue = false; ringIn(Game.answerReturnDelay) }          // counted from the first tick the player has control again, not from the swap under the white
        if near && !wasNearDoor && !returnRing && time - lastPhrase > Game.answerRearm { arrivalRing = true; ringIn(Game.answerArrivalDelay) }          // coming back rings even over a part-struck answer
        wasNearDoor = near
        let since = time - signalOrigin - BeamSignal.ringClock
        guard (since / BeamSignal.period).rounded(.down) != ((since - Game.tick) / BeamSignal.period).rounded(.down) else { return }
        guard returnRing || (near && (arrivalRing || (tonePlates.sequence.isEmpty && time - lastPlateStrike > Game.answerPlateHush))) else { arrivalRing = false; return }
        returnRing = false; arrivalRing = false; lastPhrase = time
        pending.append(.answerPhrase)
    }

    // MARK: The return (S03.4)

    /// The player has solved the Glass Wood's altar and is back on Varrow: the lighthouse is where to go. The beam turns into a signal (builder A draws it), and the note appears on the door.
    var hasReturned: Bool { state.has("gw_end") && world == .varrow }
    /// The lighthouse beam is a signal rather than a sweep (S03.4a, the renderer reads it).
    var lighthouseSignal: Bool { hasReturned }
    private var doorNoteShown = false

    /// The "follow the light" lead: on the moment of the return (not when a save loads with the altar already solved) the trail's lanterns flare one after another toward the lighthouse (`LanternChain`).
    private var returnSeen: Bool?
    private var chainStart: Float?
    private var chainLanterns = 0
    private var chainAgain: Float = 0
    private func syncLanternChain() {
        let now = hasReturned
        defer { returnSeen = now }
        if returnSeen == false && now { chainStart = time }
        // F13 (plan section 4): the Chain Lamp's light has gone to the lighthouse: whoever is on the island and not yet up there sees the lanterns run toward it, again and again, until the new lens has been touched.
        if world == .varrow, newLensLit, !state.has(TwoLampsPuzzle.arrivedFlag), !inLensRoom, chainStart == nil, time >= chainAgain { chainStart = time }
        guard let t0 = chainStart, let sc = scenes[.varrow] else { return }
        if chainLanterns == 0 { chainLanterns = sc.items.filter { $0.name.hasPrefix(LanternChain.coreName) }.count }
        let t = time - t0, finished = t > LanternChain.total(count: chainLanterns)
        for k in 0..<chainLanterns { sc.update("\(LanternChain.coreName)\(k)") { $0.uniforms.emissive.w = finished ? PlantedClues.baseGlow(lantern: k) : LanternChain.glow(index: k, time: t) } }
        if finished { chainStart = nil; chainAgain = time + 12 }
    }

    // MARK: The way back (F05 S3)

    /// The Glass Wood's return ring is steadily lit; once the altar is solved it brightens and breathes, and the lamp's line is said once, at that moment (not when a save loads with the altar solved).
    static let returnRingGlow: (ring: Float, core: Float) = (LensLook.ringLit, LensLook.discLit)
    /// Seconds after the altar is solved before the lamp's line is said: after the second account and the end-of-world line (GlassWoodLogic.touchAltar) have been read.
    static let lampLineDelay: Float = 18
    private var altarSeen: Bool?
    /// The return ring's emissive strength now (the scene's own base glow until the altar is solved).
    func returnGlow(ring: Bool) -> Float {
        let base: Float = ring ? LensLook.ringBase : LensLook.discBase
        guard state.has("gw_end") else { return base }
        let target = ring ? Game.returnRingGlow.ring : Game.returnRingGlow.core
        return target * (0.85 + 0.15 * sin(time * 1.6))
    }
    private func syncReturnCue() {
        let now = state.has("gw_end")
        defer { altarSeen = now }
        if altarSeen == false && now && world == .glassWood {
            // Not at once: the second account (a banner) and the end-of-world line (after the second account's full banner time + 0.4 s, about 7 s long) are still being read, and a newer banner replaces an older one.
            animator.after(Game.lampLineDelay) { [weak self] in
                if let self, self.world == .glassWood, self.state.has("gw_end") { self.showBanner(Story.lampWaitingLine) }
            }
        }
        guard world == .glassWood, let sc = scenes[.glassWood] else { return }
        sc.update("gw_return_ring") { $0.uniforms.emissive.w = returnGlow(ring: true) }
        sc.update("gw_return_core") { $0.uniforms.emissive.w = returnGlow(ring: false) }
    }

    // MARK: The Archive's tools (S04.6)

    /// The ring answers once the lens is in hand; a tool lying in the world is there until it is taken.
    private func syncTideInteractables() {
        guard let t = tideArchive else { return }
        setInteractable(TideArchivePuzzle.ringName, enabled: true)          // offered only with the lens in hand (`offers`)
        setInteractable(TideArchivePuzzle.findForkName, enabled: !t.hasFork)
        setInteractable(TideArchivePuzzle.findLensName, enabled: !t.hasLens)
        for (name, held) in [(TideArchivePuzzle.findForkName, t.hasFork), (TideArchivePuzzle.findLensName, t.hasLens)] {          // F11 B5 (#134): what is held no longer lies in the world
            scenes[.tideArchive]?.update(name) { $0.hidden = held || ArchiveRetired.live }
        }
        if let r = ilseRoute { setInteractable(IlseRoute.keyName, enabled: r.catalogueDone && !r.hasRod) }
        for side in [PageAuthor.ilse, .oren] { setInteractable(TideArchivePuzzle.tableauLightName(side), enabled: t.tableauSideAvailable(side, route: chosenPath)) }       // S04 optional: the tableau's two lanterns
    }

    // MARK: The guides (S04.8)

    private var guidePath: GuidePath?
    private var guideRoute: PageAuthor?
    /// The corridor the guides follow: from the route's entry to the world's other end.
    private func routeGuidePath() -> GuidePath? {
        guard let route = chosenPath else { return nil }
        if guideRoute != route { guidePath = nil; guideRoute = route }
        if guidePath == nil, let net = Layout.Navigation.active(for: routeWorld) {
            let a = Game.routeEntry(route, in: routeWorld).position
            let b = routeWorld == .tideArchive ? ArchiveLayout.prismChamber : Game.routeEntry(route == .ilse ? .oren : .ilse, in: routeWorld).position
            guidePath = GuidePath(net.route(from: SIMD2(a.x, a.z), to: SIMD2(b.x, b.z)))
        }
        return guidePath
    }
    /// Oren's lantern on Ilse's route (nil on the other), and Ilse's lamps on Oren's (which are lit), as positions on the ground.
    private(set) var guideLantern: SIMD2<Float>?
    private(set) var guideLamps: [(position: SIMD2<Float>, lit: Bool)] = []
    /// F09.2: the guide light's state in the Archive: the objective it is lit toward (a key and a place) and the light itself.
    private var guideLight: GuideLight?
    /// B5 (Q84): the guide light's way is under water too deep to wade right now (the light breathes slowly instead of flickering); sampled every half second along the route within 30 m of the player.
    private(set) var guideWaiting = false
    private var guideSamples: [SIMD2<Float>] = []
    private var waitingCheckedAt: Float = -1
    static func sampled(_ pts: [SIMD2<Float>], every: Float) -> [SIMD2<Float>] {
        var out: [SIMD2<Float>] = []
        for i in pts.indices {
            out.append(pts[i])
            guard i + 1 < pts.count else { continue }
            let d = simd_length(pts[i + 1] - pts[i]), n = Int(d / every)
            if n > 0 { for s in 1...n { out.append(pts[i] + (pts[i + 1] - pts[i]) * (Float(s) * every / d)) } }
        }
        return out
    }
    private var guideKey: String?
    var guideLightParked: Bool { guideLight?.parked ?? false }
    var guideLightKey: String? { guideKey }
    /// What the guide light points at now (Archive): Ilse's way, the first sluice not yet open; once the gallery has drained, its door, then (page 15 taken) the quay's lens back; with the water columns, only what comes after the drain: the shelf room, then the dome. Oren's way has Ilse's lamps until then.
    private func guideObjective(_ route: PageAuthor) -> (key: String, at: SIMD2<Float>)? {
        guard routeWorld == .tideArchive, let t = tideArchive else { return nil }
        if columns != nil {                                                             // F11 B6 (P03 rule 3; #131, #132): no light leads through the puzzle
            // F12.2 (#156): the water down, it leads to the shelf room's open door; the ledger read there, to the dome's; the lamp lit, nowhere: the chain's own light goes on from there.
            guard let s = shelves, s.shelvesOpen, !s.lampLit else { return nil }
            if !s.ledgerRead { let d = ArchiveLayout.ledgerDoor; return ("shelves", SIMD2(d.x - 1.8, d.z + 1.6)) }
            return ("dome", SIMD2(ArchiveLayout.dome.x - 2.2, ArchiveLayout.dome.z + 13.4))
        }
        if !routeSolved {
            guard route == .ilse else { return nil }
            if let r = ilseRoute {                                                           // S05.3: the marks, the stacks, the ledger room, then the pipes
                if !r.marksDone { return ("marks", SIMD2(ArchiveLayout.lampEnd.x + 3.5, ArchiveLayout.lampEnd.z - 4)) }
                if !r.catalogueDone { let b = ArchiveLayout.bayXZ(ShelfBays.count / 2); return ("bays", SIMD2(b.x + 6, b.y)) }
                if !r.hasRod { let d = ArchiveLayout.ledgerKey; return ("rod", SIMD2(d.x, d.z + 2)) }
                let k = min(t.opened, 2), p = ArchiveLayout.pipe(k)
                return ("pipe\(k)", SIMD2(p.x, p.z))
            }
            let k = min(t.opened, 2); let g = TideSpots.gate(k)
            return ("gate\(k)", SIMD2(g.x, g.z))
        }
        if !state.has("page_15") { let d = TideSpots.galleryDoor; return ("gallery", SIMD2(d.x, d.y)) }
        let q = TideSpots.quayReturn(route)
        return ("quay", SIMD2(q.x, q.z))
    }
    private func syncGuides(dt: Float = 0) {
        guard tideArchive != nil, let sc = scenes[routeWorld] else { return }
        if routeSolved || state.has(TideArchivePuzzle.drainedFlag), scenes[.tideArchive] != nil, !state.has("page_15") { setInteractable("page_15", enabled: true) }          // the Great Ledger page on the gallery floor, once the water is down
        let here = world == routeWorld && chosenPath != nil
        let on = here && !routeSolved
        let path = on ? routeGuidePath() : nil
        guideLantern = nil; guideLamps = []
        let me = SIMD2(player.position.x, player.position.z)
        if routeWorld == .tideArchive {
            // F09.2: one light, objective by objective: it leads while the player approaches, parks at the target and stays.
            if here, let route = chosenPath, let obj = guideObjective(route), let net = Layout.Navigation.active(for: routeWorld) {
                if guideKey != obj.key {
                    let from = guideLight?.position ?? me
                    let way = GuideLanterns.avoidClosedGates(net.route(from: from, to: obj.at) + [obj.at], closed: GuideLanterns.closedGates(opened: tideArchive?.opened ?? 0))
                    guideLight = GuideLight(path: GuidePath(way), player: me); guideKey = obj.key
                    guideSamples = Self.sampled(way, every: 3); waitingCheckedAt = -1
                }
                if time - waitingCheckedAt >= 0.5 {                                       // B5 (Q84): the way ahead is under water the player cannot wade: the light waits (it breathes slowly) until the sea falls
                    waitingCheckedAt = time
                    guideWaiting = guideSamples.contains { simd_length($0 - me) < 30 && Tide.depth(ground: sc.groundHeight(x: $0.x, z: $0.y), time: time) > -Player.minGround }
                }
                guideLight?.step(dt: dt, player: me)
                guideLantern = guideLight?.position
            } else { guideLight = nil; guideKey = nil; guideWaiting = false }
            if columns == nil, on, let path, let route = chosenPath, route == .oren, path.length > 1 {
                let prog = path.progress(of: me)
                guideLamps = (0..<GuideLanterns.lampCount(pathLength: path.length)).map { k in (path.point(at: GuideLanterns.lampDistance(k)), GuideLanterns.lampLit(k, playerProgress: prog)) }
            }
        } else if let path, let route = chosenPath, path.length > 1 {
            let prog = path.progress(of: SIMD2(player.position.x, player.position.z))
            if route == .ilse { guideLantern = path.point(at: GuideLanterns.lanternDistance(playerProgress: prog, pathLength: path.length)) }
            else { guideLamps = (0..<GuideLanterns.lampCount(pathLength: path.length)).map { k in (path.point(at: GuideLanterns.lampDistance(k)), GuideLanterns.lampLit(k, playerProgress: prog)) } }
        }
        let flicker = (guideWaiting ? 0.55 + 0.45 * sin(time * 1.6) : 0.85 + 0.15 * sin(time * 5.3)) * guideFlare
        sc.update(GuideLanterns.lanternName) { item in
            item.hidden = self.guideLantern == nil
            if let p = self.guideLantern { item.uniforms.model = translation(SIMD3(p.x, sc.groundHeight(x: p.x, z: p.y) + 1.5 + 0.08 * sin(self.time * 1.3), p.y)); item.uniforms.emissive.w = 2.4 * flicker }
        }
        for k in 0..<GuideLanterns.maxLamps {
            sc.update(GuideLanterns.lampName(k)) { item in
                guard k < self.guideLamps.count else { item.hidden = true; return }
                let lamp = self.guideLamps[k]
                item.hidden = false
                item.uniforms.model = translation(SIMD3(lamp.position.x, sc.groundHeight(x: lamp.position.x, z: lamp.position.y), lamp.position.y))
                item.uniforms.emissive.w = lamp.lit ? 2.4 * flicker : 0
            }
        }
    }

    // MARK: The next lens (S04.5)

    /// While the lighthouse is open and the route world is solved, the next lens shows on the collar, dim.
    var nextLensShown: Bool { interiorApplied && world == .varrow && routeSolved }
    private func syncNextLens() {
        guard let sc = scenes[.varrow] else { return }
        let on = nextLensShown
        setInteractable(Game.newLensName, enabled: on && newLensLit)
        sc.update(LensPortalProps.nextLensName) { $0.hidden = !on; $0.uniforms.emissive = SIMD4(1.0, 0.80, 0.50, self.newLensLit ? 2.7 + 0.25 * sin(self.time * 1.4) : 0) }          // dull until the Chain Lamp's light has come to it
    }

    // MARK: The Two Lamps (F13)

    static let newLensName = "lh_new_lens"
    static let newLensCentre = Layout.lighthouse + LensPortalProps.nextLensAt
    /// The Chain Lamp is lit and its light has come here. `route_solved` alone (a save from before that puzzle) leaves the lens dull.
    var newLensLit: Bool { scenes[.twoLamps] != nil && state.has(ShelfAndDome.lampFlag) }
    /// In the lens room beside the collar, the lit lens straight ahead and a little below the eye.
    static let lensRoomArrival: (position: SIMD3<Float>, yaw: Float) = {
        let p = Layout.lighthouse + SIMD3(-1.25, LighthouseInterior.lensFloorY, 0.95), d = newLensCentre - p
        return (p, atan2(d.x, -d.z))
    }()
    static let lensRoomPitch: Float = -0.62
    var inLensRoom: Bool { interiorApplied && world == .varrow && player.position.y > Layout.lighthouse.y + LighthouseInterior.lensFloorY - 1.5 && simd_length(SIMD2(player.position.x - Layout.lighthouse.x, player.position.z - Layout.lighthouse.z)) < 3 }
    /// Which way along a lamp's rail (north -1, south +1) lies to the player's right; looking straight along the rail, right is onward.
    var slideRight: Int {
        let r = sin(player.yaw), ahead = -cos(player.yaw)          // the camera's right and forward, along z
        return (abs(r) > 0.25 ? r : ahead) >= 0 ? 1 : -1
    }
    /// The closing page, then one quiet line once it has been put away.
    private func closeStory(_ e: LampEnding) {
        syncJournalRoute()
        collectPage(TwoLampsPuzzle.closingPage)
        animator.after(1.5) { [weak self] in self?.showBanner(Story.closingLine) }
    }
    func syncJournalRoute() {
        journal.route = chosenPath ?? .ilse; journal.archiveShown = chosenPath != nil
        journal.lampsShown = state.has(TwoLampsPuzzle.arrivedFlag); journal.ending = lamps?.ending
    }

    // MARK: The exits' lights (F06 B3, Q24)

    /// While the lighthouse is open, the gate is ready and no route is chosen, the two exits are lit, each its own colour: warm beads round the lens (Ilse's), a cool rim round the receiver's
    /// plate (Oren's). Quiet, slowly breathing, no text. Off otherwise (and the sealed exit is dark anyway once a route is chosen).
    var exitLightsOn: Bool { interiorApplied && world == .varrow && gate.ready && chosenPath == nil }
    private func syncExitLights() {
        guard let sc = scenes[.varrow] else { return }
        let on = exitLightsOn, breath = 0.75 + 0.25 * sin(time * 1.2)
        sc.update(LensPortalProps.lensBeadsName) { $0.hidden = !on; $0.uniforms.emissive = SIMD4(1.0, 0.72, 0.3, on ? 2.2 * breath : 0) }
        sc.update(LensPortalProps.receiverRimName) { $0.hidden = !on; $0.uniforms.emissive = SIMD4(0.45, 0.7, 1.0, on ? 2.2 * breath : 0) }
        sc.update(LensPortalProps.receiverGlowName) { $0.hidden = !on; $0.uniforms.emissive = SIMD4(0.35, 0.6, 1.0, on ? 1.3 * breath : 0) }          // a soft disc behind the plate
    }

    // MARK: The plates' glint and the ring's two ways (F06 B2b, Q22)

    /// A click on the ring turns it the way the prompt's arrows point, the same as the arrow keys: the left half is the Left arrow's way (-1, counter-clockwise seen from above), the right half the Right
    /// arrow's (+1, clockwise); the centre is +1, as a click always was (the bot clicks the centre).
    func ringClickSteps(for id: String = "lens_ring") -> Int {
        guard let it = interactables.first(where: { $0.id == id }) else { return 1 }
        let c = (it.min + it.max) * 0.5, cam = camera
        let right = simd_normalize(simd_cross(cam.forward, SIMD3<Float>(0, 1, 0)))
        let p = cam.position + cam.forward * simd_dot(c - cam.position, cam.forward)          // where the crosshair's ray passes the ring's depth
        return simd_dot(p - c, right) < -0.1 ? -1 : 1
    }
    /// The plates beside the door glint, faintly and slowly, while they would be answered: the altar solved, the player back on Varrow, the gate ready and the door shut.
    static let plateGlintPeak: Float = 0.05
    /// B6: how much brighter the plates glow for each right strike held (three right strikes: 0.05 + 0.24).
    static let plateHeldStep: Float = 0.08
    var plateGlint: Float {
        guard hasReturned, gate.ready, !state.has(Game.doorOpenFlag), !platesSealed else { return 0 }
        return Game.plateGlintPeak * (0.55 + 0.45 * sin(time * 1.3))
    }
    private func syncPlateGlint() {
        guard let sc = scenes[.varrow] else { return }
        // B6 (G7): the plates are one mesh, so each right strike raises the whole set's glow a step (the held part of the answer, seen) and a wrong strike drops it back: sight says how much is right, as the drone does for the ear.
        let w = plateGlint + (platesSealed ? 0 : Float(tonePlates.sequence.count) * Game.plateHeldStep)          // B7 (Q101): a right strike is shown right even before the altar (the sequence only grows while the plates take strikes: not with the door open or the exit sealed); the glint stays gated
        sc.update("tone_plates") { $0.uniforms.emissive = SIMD4<Float>(1.0, 0.82, 0.5, w) }
    }

    /// Show the note on the door (and let it be read) exactly while the player has returned; hide it again in the Glass Wood.
    private var firstNoteShown = true
    private var quayLampLit: Float = -1
    /// F09.8: the first note stays on the door until the player is back through the lens; the quay's lamp is dark until the causeway is up; standing at the quay is what wakes the stones.
    private var varrowLight: GuideLight?
    private var varrowKey: String?
    private(set) var varrowGuide: SIMD2<Float>?
    /// F09.8 (#114): once the stones have raised the quay, a guide light leads down the hill and across to Oren's lens and parks there until the player has touched it (same rule as the Archive's: `GuideLight`).
    /// B7 (Q106): a stone struck before the quay was seen lights a guide light toward the quay for this long (a strike again renews it); it is gone once the quay is seen.
    static let quayHintSeconds: Float = 60
    private var quayHintUntil: Float = -1
    /// B8 (Q132): early strikes so far, when the line was last said, and how long before it is said again.
    private(set) var earlyStrikes = 0
    private var lastEarlyLine: Float = -10_000
    static let earlyLineGap: Float = 90
    /// F11 B2: all three stones have been struck (the Notebook's struck flags, so a save keeps it).
    private var allStonesStruck: Bool { StoneID.allCases.allSatisfy { state.has(Notebook.struckFlag($0)) } }
    /// B8 (Q132): the quay's lamp is never fully dark before the quay is up: an ember (slow pulse, period about 7 s) that reads against daylight and dusk, well below `QuayMarker.lit`.
    static let quayEmber: Float = 0.9, quayEmberSwing: Float = 0.25
    static func quayEmberGlow(time: Float) -> Float { quayEmber + quayEmberSwing * sin(time * 0.9) }
    /// B8 (Q133): the shore line is said within this many metres of `causewayStart` (was 9). Measured: the nearest wadeable shore point is 22.0 m from it (x -35, z -247), the shore within 17 m either side of that is 22-28 m,
    /// so 9 m was never met by a player who stopped at the water's edge. 28 m covers the nearest stretch of shore and nothing farther along the coast.
    static let quayShoreRadius: Float = 28
    private var quayShoreSaid = false
    /// B8 (Q133): the lamp stands 4.0 m from `causewayStart`, where the guide light parks; the box's own reach (3.4 m from the eye) fell short of it, so the prompt did not show there.
    static let quayLampReach: Float = 5.5
    /// B10 (Q142): Varrow's guide light bobs slowly about `ground + 1.5` m, so the eye catches it on a bright hillside (the Archive's keeps its small quick bob). Metres, and radians per second (period about 7.9 s).
    /// With the orb's rings (0.36 m below its centre) the lowest clearance on either walk is about 0.14 m, at a step edge: `SelfTestVarrowOpening` holds it, so raise the amplitude only with the height.
    static let varrowBobAmplitude: Float = 0.25, varrowBobRate: Float = 0.8
    private func syncVarrowGuide(dt: Float, _ sc: Scene) {
        let toLens = world == .varrow && state.has("causewayUp") && !state.has("lensTouched")
        let toQuay = world == .varrow && !toLens && !state.has(Game.quaySeenFlag) && time < quayHintUntil
        let key: String? = toLens ? "lens" : (toQuay ? "quay" : nil)
        guard let key, let net = Layout.Navigation.active(for: .varrow) else { varrowLight = nil; varrowKey = nil; varrowGuide = nil; sc.update(GuideLanterns.lanternName) { $0.hidden = true }; return }
        let me = SIMD2(player.position.x, player.position.z)
        if varrowKey != key {
            let lens = key == "quay" ? SIMD2(Layout.causewayStart.x, Layout.causewayStart.z) : SIMD2(PuzzleProps.lensRestPosition.x, PuzzleProps.lensRestPosition.z + 2.5)          // the islet's lens (Oren's), the light waits just south of it; or the quay's start (Q106)
            varrowLight = GuideLight(path: GuidePath(net.route(from: me, to: lens) + [lens]), player: me); varrowKey = key
        }
        varrowLight?.step(dt: dt, player: me)
        varrowGuide = varrowLight?.position
        sc.update(GuideLanterns.lanternName) { item in
            item.hidden = self.varrowGuide == nil
            if let p = self.varrowGuide { item.uniforms.model = translation(SIMD3(p.x, sc.groundHeight(x: p.x, z: p.y) + 1.5 + Game.varrowBobAmplitude * sin(self.time * Game.varrowBobRate), p.y)); item.uniforms.emissive.w = 2.4 * (0.85 + 0.15 * sin(self.time * 5.3)) * self.guideFlare }
        }
    }
    private func syncQuay(dt: Float = 0) {
        guard let sc = scenes[.varrow] else { return }
        syncVarrowGuide(dt: dt, sc)
        let firstOn = !hasReturned && !state.has(Game.doorOpenFlag) && !state.has("gw_end")
        if firstOn != firstNoteShown {
            firstNoteShown = firstOn
            sc.update(DoorNote.firstItemName) { $0.hidden = !firstOn }
        }
        setInteractable(DoorNote.firstItemName, enabled: firstOn)
        let up = state.has("causewayUp")
        setInteractable(QuayMarker.interactableName, enabled: !up)
        setInteractable(QuayMarker.postInteractableName, enabled: !up)
        let want: Float = up ? QuayMarker.lit : Game.quayEmberGlow(time: time)
        if abs(want - quayLampLit) > 0.003 { quayLampLit = want; sc.update(QuayMarker.lampName) { $0.uniforms.emissive.w = want } }
        if world == .varrow, !quayShoreSaid, !up, !state.has(Game.quaySeenFlag) {
            let d = simd_length(SIMD2(player.position.x - Layout.causewayStart.x, player.position.z - Layout.causewayStart.z))
            if d < Game.quayShoreRadius {
                quayShoreSaid = true                                                   // once a session, not saved: a player who has not touched the lamp is told again after a reload
                showBanner(Story.quayShoreLine)
            }
        }
    }
    private func syncDoorNote(dt: Float = 0) {
        syncQuay(dt: dt)
        let on = hasReturned && !state.has(Game.doorOpenFlag)                  // the note goes with the door when it opens
        guard on != doorNoteShown else { return }
        doorNoteShown = on
        scenes[.varrow]?.update(DoorNote.itemName) { $0.hidden = !on && !DoorNote.shownForTools }
        setInteractable(DoorNote.itemName, enabled: on)
    }

    /// Read a notebook line (the door note): it is logged in the Notebook once, and the journal opens on it. Not a page: it is not collected and counts for nothing at the gate.
    /// P02.3: log a Notebook line without showing a card (the plates' hint): once, with the Notebook tab marked unread.
    func logNote(_ id: String) {
        guard Story.noteText(id) != nil, !story.notes.contains(id) else { return }
        story.notes.append(id); journal.addNotebookEntry()
    }
    func readNote(_ id: String) {
        guard let text = Story.noteText(id) else { return }
        if !story.notes.contains(id) { story.notes.append(id); journal.addNotebookEntry() }       // logged once; the Notebook only HOLDS it, reading never opens the Notebook (F05 S1)
        reading = text
        readingFrom = camera.position
        pending.append(.journalOpened)
    }
    /// Put the card away.
    func putAwayReading() { reading = nil; readingMap = false }
    /// S04.8: the chain map being read (drawn from `ChainMap` by the overlay); put away like the note.
    private(set) var readingMap = false
    func readMap() { reading = nil; readingMap = true; readingFrom = camera.position; pending.append(.journalOpened) }

    /// Mark a page as already collected (loading a save): hides it and disables it, without opening the journal.
    func restorePage(_ n: Int, read: Bool = true) {
        state.set("page_\(n)")
        journal.collect(n)
        if read { journal.markRead(n) }
        for sc in scenes.values {                                                      // the page lives in whichever world it belongs to
            sc.update("page_\(n)") { $0.hidden = true }                                  // the page itself goes into the journal
            sc.update("ti_page_\(n)") { $0.hidden = true }                               // (the Archive's pages carry the prefix: builder A's items)
        }
        setInteractable("page_\(n)", enabled: false)
    }

    private func collectPage(_ n: Int) {
        restorePage(n, read: false)                // collect() put the journal on the page's author's tab, on that page, whatever tab was last used (F01 W7)
        journal.isOpen = true
        pending.append(.pageCollected(n))
        pending.append(.journalOpened)
    }

    private func touchLens() {
        guard state.has("causewayUp") else { return }
        state.set("lensTouched")                      // "has travelled": kept in the save
        pending.append(.chime(.lens))
        fadeThrough(to: .glassWood)
    }

    // MARK: Travel between worlds

    static let fadeOutSeconds: Float = 1.2, holdSeconds: Float = 0.4, fadeInSeconds: Float = 2.0

    /// Step through a lens: fade to white, swap worlds while nothing can be seen, fade back in.
    func fadeThrough(to kind: WorldKind) {
        guard !isTraveling, scenes[kind] != nil, kind != world else { return }
        isTraveling = true
        whiteCaption = "The light folds…"
        pending.append(.whiteoutStarted)
        animator.tween(duration: Game.fadeOutSeconds, ease: .inOutCubic, apply: { [weak self] t in self?.whiteout = t }, completion: { [weak self] in
            guard let self else { return }
            self.travel(to: kind)
            self.animator.tween(delay: Game.holdSeconds, duration: Game.fadeInSeconds, ease: .inOutCubic, apply: { [weak self] t in self?.whiteout = 1 - t },
                                completion: { [weak self] in self?.isTraveling = false; self?.whiteCaption = nil; })
        })
    }


    /// Put the player in `kind` at its arrival point. (Instant; `fadeThrough` hides it behind white.)
    func travel(to kind: WorldKind) {
        guard scenes[kind] != nil else { return }
        // F13 (plan section 4; #158, #159): once the chain is lit the way back from its far stands is the lighthouse, where the light went, not the islet.
        let lensRoom = kind == .varrow && interiorApplied && newLensLit && (world == .tideArchive || world == .twoLamps)
        world = kind
        let pose: (position: SIMD3<Float>, yaw: Float)
        switch kind {
        case .varrow: pose = lensRoom ? Game.lensRoomArrival : (Layout.isletCenter + SIMD3(0, 0, 5), 0)          // beside the lens, facing it
        case .glassWood, .tideArchive:
            if let e = pendingEntry, kind == routeWorld {
                pose = Game.routeEntry(e, in: kind); pendingEntry = nil
                if tideArchive != nil { state.set(e == .ilse ? TideArchivePuzzle.forkFlag : TideArchivePuzzle.lensFlag) }          // each route comes with its own tool
            } else { pose = kind == .glassWood ? (GlassLayout.arrival, 0) : (ArchiveLayout.lampEnd, 0) }
        case .twoLamps: pose = (LampsLayout.landing(chosenPath ?? .ilse), LampsLayout.arrivalYaw(chosenPath ?? .ilse))
        }
        player = Player(position: pose.position, yaw: pose.yaw)
        player.position.y = lensRoom ? pose.position.y : scene.groundHeight(x: pose.position.x, z: pose.position.z)
        if lensRoom { player.pitch = Game.lensRoomPitch }
        hovered = nil
        pending.append(.worldChanged(kind))
        if kind == .varrow && state.has("gw_end") && !lensRoom {
            showBanner("The lamp still burns. You carry two accounts now.")
            if answerPhraseOpen { returnRing = true; returnDue = true }                  // the return itself, wherever the player stands
        }
    }

    /// Where the player is and what they have done, attached to every piece of feedback.
    func feedbackContext(extra: [String: String] = [:]) -> [String: String] {
        func f(_ v: Float) -> String { String(format: "%.1f", v) }
        let p = player.position
        var c: [String: String] = [
            "position": "\(f(p.x)), \(f(p.y)), \(f(p.z))",
            "yaw/pitch": "\(String(format: "%.2f", player.yaw)) / \(String(format: "%.2f", player.pitch))",
            "surface": "\(currentSurface)",
            "looking at": hovered?.id ?? "nothing interactive",
            "puzzle flags": state.flags.sorted().joined(separator: ", ").isEmpty ? "none" : state.flags.sorted().joined(separator: ", "),
            "journal pages": journal.collectedPages.map { String($0.number) }.joined(separator: ", ").isEmpty ? "none" : journal.collectedPages.map { String($0.number) }.joined(separator: ", "),
            "play time": "\(Int(time)) s",
            "build": "0.1.0",
            "guidance": Player.guidance.rawValue,
            "look": "speed \(String(format: "%.2f", Settings.current.lookSpeed)) x calm \(String(format: "%.2f", Settings.current.calmCamera))",
            "pace": String(format: "%.2f", Settings.current.pace),
            "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
        ]
        for (k, v) in extra { c[k] = v }
        return c
    }

    /// Tapping a struck glyph in the notebook plays that stone's tone again. Unstruck glyphs stay silent.
    func playNotebookTone(_ index: Int) {
        guard let id = StoneID(rawValue: index), state.has(Notebook.struckFlag(id)) else { return }
        pending.append(.chime([ChimeKind.tide, .wind, .stone][index]))
    }

    /// P02.2: a stone's glyph is seen (rubbed into the Notebook) when the player looks closer at it (`Notebook.looksAt`), and, since F11 B3 (#123), when it is struck. Walking up to it is not enough.
    private func updateDiscoveries() {
        guard world == .varrow, !journal.isOpen, !isTraveling else { return }
        for id in StoneID.allCases where !state.has(Notebook.seenFlag(id)) {
            if Notebook.looksAt(id, camera: camera, zoom: zoomAmount) { state.set(Notebook.seenFlag(id)) }
        }
    }

    func toggleJournal() {
        journal.isOpen.toggle()
        pending.append(journal.isOpen ? .journalOpened : .journalClosed)
    }

    // MARK: Simulation

    /// F11 B2 (#121): set by the app while the feedback box, the pause menu or the controls screen is up. With the journal open it stops the clocks: no game time, no tweens or timers, no tide, no guide light.
    /// A lens crossing is the exception: its fade runs on under a panel (frozen part way it would leave the white drawn over the panel).
    var uiPaused = false
    /// The title is up: the world moves behind it, but the player is not in it yet.
    var behindTitle = false
    var clocksStopped: Bool { !isTraveling && (uiPaused || journal.isOpen) }

    /// One fixed 1/120 s step of everything that moves.
    func fixedStep(input: InputState) {
        if player.step(dt: Game.tick, input: isTraveling ? InputState() : input, scene: scene, nav: Layout.Navigation.active(for: world), interior: world == .varrow && interiorApplied ? interior : nil) { footfalls += 1; lastFootWasRun = player.lastStepWasRun }
        animator.update(Game.tick)
        if !isTraveling { lensPortal.step(Game.tick) }                           // not while the world is changing under the player
        time += Game.tick
        updateAnswerPhrase()
        let target = atmosphereTargets
        mistScale += (target.mist - mistScale) * min(1, Game.tick / 12)        // about 12 s to thin
        beamAmount += (target.beam - beamAmount) * min(1, Game.tick / 4)       // about 4 s to fade in
        runBlend += (Player.runFactor(speed: player.speed) - runBlend) * (1 - exp(-4 * Game.tick))
        zoomAmount = LookCloser.ease(zoomAmount, held: input.zoom && !journal.isOpen && !isTraveling, dt: Game.tick)
        for p in puzzles { p.updateVisuals(time: time) }
        updateDiscoveries()
        Birds.update(scene, time: time)
        Player.sea = world == .tideArchive ? Tide.metres(time) : 0           // S04.2: the sea's height where the player wades
        if world == .tideArchive, let push = ArchiveProps.floodPush(position: player.position, sea: Player.sea, suspended: scene.archive.gatesDone) { player.position.x += push.x * 1.6 * Game.tick; player.position.z += push.y * 1.6 * Game.tick }       // Q32: walked out of a room the tide has flooded
        if world == .tideArchive { ArchiveProps.update(scene, time: time, ringAngle: tideArchive?.ringAngle, tableau: tableauShown) }          // S04.3: gates, prism, tableau (builder A's items)
        if world == .tideArchive && columns == nil {                            // A5 (Q92): a brass tick as each orrery arm passes its window, as loud as the player is near it
            let ticking = Orrery.ticks(scene, from: time - Game.tick, to: time)
            if !ticking.isEmpty {
                let o = ArchiveLayout.orrery, g = Orrery.tickGain(distance: simd_length(SIMD2(player.position.x - o.x, player.position.z - o.z)))
                if g > 0.001 { for k in ticking { pending.append(.orreryTick(k, g)) } }
            }
        }
        syncPageFolds()                                                       // F07 A-fold: pages 6-8 stand folded until their puzzle opens them
        // The one clue a dropped page is allowed (F03 #43): in a gust its edge lifts a degree or two and settles. Nothing outlines or lights it.
        for n in (world == .varrow ? StoryPages.varrowIDs : StoryPages.glassIDs) where !state.has("page_\(n)") && shownPages.contains(n) {
            if let base = pageModels[n] {
                let gust = Wind.strength(at: SIMD3(base.columns.3.x, base.columns.3.y, base.columns.3.z), time: time)
                scene.update("page_\(n)") { $0.uniforms.model = DroppedPages.flutter(model: base, page: n, time: self.time, gust: gust) }
            }
        }
        // The lens floats and turns while it waits.
        let bob = sin(time * 1.2) * 0.08
        if world == .varrow {            // the bell buoy rides the swell
            let rock = sin(time * 0.8) * 0.12
            scene.update("buoy") { $0.uniforms.model = translation(Layout.buoy + SIMD3(0, 0.1 + 0.25 * sin(self.time * 0.9), 0)) * rotationZ(rock) * rotationX(rock * 0.7) }
        }
        scene.update("lens_ring") { $0.uniforms.model = translation(PuzzleProps.lensRestPosition + SIMD3(0, bob, 0)) * rotationY(self.time * 0.4) }
        scene.update("lens_core") { $0.uniforms.model = translation(PuzzleProps.lensRestPosition + SIMD3(0, bob, 0)) }
    }

    /// Advance by wall-clock time. Frame hiccups are clamped so a stall doesn't teleport the player.
    func advance(now: Double, input rawInput: InputState) {
        var input = rawInput
        if input.autoRunPressed { autoRun.toggle(); showBanner(autoRun ? "Auto-run on (R to stop)" : "Auto-run off") }
        if autoRun && length_squared(input.move) > 0 { input.run = true }
        let dt = Float(min(max(now - (lastTime ?? now), 0), 0.1))
        lastTime = now

        // UI-level input first: the journal is modal (the mouse is released while it is open).
        if input.feedbackPressed { pending.append(.feedbackRequested) }
        if input.journalPressed { toggleJournal() }
        if input.pausePressed && journal.isOpen { journal.isOpen = false; pending.append(.journalClosed) }
        if reading != nil || readingMap {
            if input.click || input.pausePressed || input.journalPressed || simd_distance(camera.position, readingFrom) > 2.5 { if input.click { input.click = false }; putAwayReading() }
        }
        if journal.isOpen && input.tabPressed { journal.cycleTab() }
        if journal.isOpen && input.pageFlip != 0 { journal.flip(input.pageFlip) }
        else if !journal.isOpen && input.pageFlip != 0 && hovered?.id == "lens_ring" { lensPortal.turn(input.pageFlip) }
        else if !journal.isOpen && input.pageFlip != 0 && hovered?.id == TideArchivePuzzle.ringName { tideArchive?.turn(input.pageFlip) }       // the arrow keys turn the ring while it is under the crosshair
        else if !journal.isOpen && input.pageFlip != 0, let id = hovered?.id, id.hasPrefix("tl_slider") { lamps?.slide(id, by: input.pageFlip * slideRight, click: false) }
        journal.markShown()
        let stopped = clocksStopped
        let running = stopped ? 0 : dt
        syncDoorNote(dt: running)
        syncLanternChain()
        syncReturnCue()
        syncPlateGlint()
        syncExitLights()
        setInteractable(Game.portalStepName, enabled: exitLightsOn && lensPortal.isOpen)
        syncNextLens()
        syncTideInteractables()
        syncGuides(dt: running)
        syncJournalRoute()          // S04.7: the voice of pages 10-15, and the Archive's slots
        syncInterior()
        syncSeals()
        checkPortalStep()

        player.applyLook(input.look * LookCloser.lookScale(zoom: zoomAmount), dt: dt, nav: journal.isOpen || isTraveling ? nil : Layout.Navigation.active(for: world), assistScale: LookCloser.lookScale(zoom: zoomAmount))     // slower aim when zoomed, so it stays controllable
        accumulator += running
        while accumulator >= Game.tick {
            fixedStep(input: input)
            accumulator -= Game.tick
        }
        if world == .twoLamps { TwoLamps.carry(scene, lamps?.look.lantern == .hand ? camera : nil) }
        updateHover()
        if input.click, let h = hovered { activate(h.id) }
    }

    /// Run `seconds` of simulation with the given held input (tests, `--state`).
    func simulate(seconds: Float, input: InputState = InputState()) {
        for _ in 0..<Int((seconds / Game.tick).rounded()) { fixedStep(input: input) }
    }
}
