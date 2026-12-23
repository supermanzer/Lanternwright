import Metal
import simd

/// S04.3 follow-up (builder B's Pending-A items; names are the contract in `docs/plans/S03-player-path.md` Part 2 and the board topic `story`): the pages 10-15 lying where the route meets them (`ti_page_<n>`),
/// the chain map (`ti_chain_map`), the shadow-play wall and its two lanterns (`ti_tableau_wall`, `ti_tableau_lantern_ilse` / `_oren`, whose emissive builder B drives) with the cut-out figures and the light on the wall
/// (`ArchiveProps.updateTableau`), the two tools lying in the world (`ti_find_fork`, `ti_find_lens`), and the Great Ledger gallery: its stone lining and floor (`ta_court`) and its WATER (`ti_gallery_water`, a
/// water body drawn by the water pass; B drains it by moving its model down `drainDepth` m).
enum ArchiveStory {
    /// The gallery's water when full is this far above its floor (1 m under the rim), and B's drain lowers it by `drainDepth` (to the floor).
    static let waterDepth: Float = 3.4, drainDepth: Float = 3.5
    static var galleryFloor: Float { ArchiveTerrain.gallery.floor }
    static var galleryFull: Float { galleryFloor + waterDepth }
    /// The top of the court's slate slab (`addGallery`): 2 cm over the floor height. The slab is only a mesh, and the terrain under it lies 12-17 cm lower.
    static var galleryPaving: Float { galleryFloor + 0.02 }
    /// How far the gallery's water rises and falls with the tide while it is held (m, either way).
    static let galleryTide: Float = 0.45
    static func galleryTideRise(clock: Float) -> Float { galleryTide * (2 * Tide.level(clock) - 1) }
    static let waterName = "ti_gallery_water"
    static let ledgerLampName = "ti_ledger_lamp"
    /// The Great Ledger's stand: beside page 15, on the court's floor (x, z; the height is the floor's).
    static var ledgerLamp: SIMD3<Float> { let p = TideSpots.page(15); return SIMD3(p.x - 1.6, galleryFloor, p.z + 1.8) }
    static func pageName(_ n: Int) -> String { "ti_page_\(n)" }
    static let wallName = "ti_tableau_wall", glowName = "ta_tableau_glow"
    static func lanternName(_ side: PageAuthor) -> String { "ti_tableau_lantern_\(side == .oren ? "oren" : "ilse")" }
    static func figureName(_ p: TableauPosture, _ i: Int) -> String { "ta_tableau_fig_\(p.rawValue)_\(i)" }
    static let wallHeight: Float = 3.4

    static func populate(_ scene: Scene, device: MTLDevice) {
        addPages(scene, device: device)
        addChainMap(scene, device: device)
        addTableau(scene, device: device)
        scene.retired { addFinds(scene, device: device) }          // P03: the fork and the lens are not picked up any more
        addReturns(scene, device: device)
        addGallery(scene, device: device)
    }

    // MARK: Pages

    static func addPages(_ scene: Scene, device: MTLDevice) {
        let mesh = PuzzleProps.pageMesh()
        let built = mesh.build(device: device, label: "archive page")
        let sheet = mesh.vertices.map { SIMD3<Float>($0.position.x, $0.position.y, $0.position.z) }
        for (i, n) in StoryPages.archiveIDs.enumerated() where i < ArchiveLayout.pageSpots.count {
            let s = ArchiveLayout.pageSpots[i]
            let lie = DroppedPages.settle(vertices: sheet, x: s.x, z: s.z, yaw: 0.7 + 1.3 * Float(i), lean: 0.02 + 0.01 * Float(i % 3), ground: { floorHeight(scene, x: $0, z: $1) })
            scene.add(pageName(n), mesh: built, uniforms: ObjectUniforms(model: lie.model, tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(0, 0, 0, 0)))
        }
    }

    /// What a loose sheet rests on at (x, z): the ground, or inside the gallery court the slab laid over it (F12.15, #159: page 15 settled on the terrain and lay under the floor).
    static func floorHeight(_ scene: Scene, x: Float, z: Float) -> Float {
        let g = ArchiveTerrain.gallery, d = simd_abs(SIMD2(x, z) - g.centre)
        let ground = scene.groundHeight(x: x, z: z)
        return d.x < g.half.x && d.y < g.half.y ? max(ground, galleryPaving) : ground
    }

    // MARK: The chain map

    /// A card point of `ChainMap` on the plate, in the stand's frame. The stand is yawed half round to face its reader, so BOTH axes are turned: the card's left is the reader's left and its top is the far edge.
    static func chainPlatePoint(_ p: (x: Double, y: Double), lift: Float) -> SIMD3<Float> { SIMD3((0.5 - Float(p.x)) * 1.35, lift, (0.5 - Float(p.y)) * 0.85) }
    static let chainPlateTilt = translation(SIMD3(0, 1.1, 0)) * rotationX(-0.45)          // top edge away from the reader

    /// A stone plinth with a slate plate tilted toward the reader: a brass stud for each stand reached (`ChainMap.pins`), an empty ring for the one further on, and the chain as `ChainMap.strokes`.
    static func addChainMap(_ scene: Scene, device: MTLDevice) {
        let p = ArchiveLayout.chainMap
        let up = Placement.upright(terrain: scene.terrain, x: p.x, z: p.z, radius: 0.6, yaw: Float.pi)           // facing north? the reader stands south: the plate leans toward +z
        var b = MeshBuilder()
        let drop = up.depth + 0.3
        b.chamferBox(size: SIMD3(0.9, drop + 0.86, 0.8), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, (0.86 - drop) / 2, 0)))          // under the plate's low edge (at 1.0 it came through the map)
        let plate = chainPlateTilt
        b.chamferBox(size: SIMD3(0.7, 0.24, 0.6), chamfer: 0.02, surface: ArchiveProps.slateLight, transform: plate * translation(SIMD3(0, -0.16, 0)))          // the tilted cap that carries the plate
        b.chamferBox(size: SIMD3(1.5, 0.06, 1.0), chamfer: 0.02, surface: Surface(color: SIMD3(0.05, 0.065, 0.072), roughness: 0.75, material: .standard), transform: plate)          // plain dark slate, as on the card: the slab material's seams read as more links
        b.chamferBox(size: SIMD3(1.56, 0.03, 1.06), chamfer: 0.01, surface: ArchiveProps.brass, transform: plate * translation(SIMD3(0, -0.035, 0)))
        for (k, pin) in ChainMap.pins.enumerated() {
            if k < ChainMap.reached { b.cylinder(radiusTop: 0.055, radiusBottom: 0.055, height: 0.05, segments: 16, smooth: true, surface: ArchiveProps.brass, transform: plate * translation(chainPlatePoint(pin, lift: 0.05))) }
            else { b.torus(major: 0.07, minor: 0.016, segments: 20, sides: 6, surface: ArchiveProps.brass, transform: plate * translation(chainPlatePoint(pin, lift: 0.05))) }
        }
        for s in ChainMap.strokes {
            b.tube(points: [plate.act(chainPlatePoint(s.a, lift: 0.045)), plate.act(chainPlatePoint(s.b, lift: 0.045))], radii: [0.012, 0.012], sides: 6, caps: true, surface: ArchiveProps.brass)
        }
        scene.placed.append(Placement.record(kind: "ta_chain_map", mesh: b, transform: up.transform))
        scene.colliders.addCylinder(center: SIMD2(p.x, p.z), radius: 0.7, minY: p.y - 1, maxY: p.y + 2)
        scene.add("ti_chain_map", mesh: b.build(device: device, label: "chain map"), uniforms: ObjectUniforms(model: up.transform))
    }

    // MARK: The shadow-play tableau

    static func addTableau(_ scene: Scene, device: MTLDevice) {
        let w = ArchiveLayout.tableauWall, hw = ArchiveLayout.tableauHalfWidth
        // The wall: a stone screen facing south with a plinth course, its face dressed pale so the figures read as darker flat shapes on it.
        var wall = MeshBuilder()
        let up = Placement.upright(terrain: scene.terrain, x: w.x, z: w.z, radius: hw, yaw: 0)
        let drop = up.depth + 0.3
        wall.chamferBox(size: SIMD3(hw * 2 + 0.4, drop + wallHeight, 0.4), chamfer: 0.04, surface: Surface(color: SIMD3(0.62, 0.60, 0.55), roughness: 0.9, material: .dressed), transform: translation(SIMD3(0, (wallHeight - drop) / 2, 0)))
        wall.chamferBox(size: SIMD3(hw * 2 + 0.7, 0.2, 0.6), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, wallHeight + 0.1, 0)))
        scene.placed.append(Placement.record(kind: "ta_tableau", mesh: wall, transform: up.transform))
        for k in 0..<5 { scene.colliders.addCylinder(center: SIMD2(w.x + (Float(k) - 2) * hw / 2.2, w.z), radius: 1.1, minY: w.y - 2, maxY: w.y + 5) }
        scene.add(wallName, mesh: wall.build(device: device, label: "tableau wall"), uniforms: ObjectUniforms(model: up.transform))
        // The lanterns: a stone stand each (static) and the lamp (an item: builder B drives its emissive: lit = warm 2.2, dark 0), at each side in front of the wall.
        var stands = MeshBuilder()
        for (k, side) in [PageAuthor.ilse, .oren].enumerated() {
            let p = ArchiveLayout.tableauLantern[k]
            let f = Placement.upright(terrain: scene.terrain, x: p.x, z: p.z, radius: 0.4, yaw: 0)
            var one = MeshBuilder()
            let d = f.depth + 0.3
            one.chamferBox(size: SIMD3(0.55, d + 1.1, 0.55), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, (1.1 - d) / 2, 0)))
            one.chamferBox(size: SIMD3(0.7, 0.1, 0.7), chamfer: 0.02, surface: ArchiveProps.slate, transform: translation(SIMD3(0, 1.15, 0)))
            stands.append(one, transform: f.transform)
            scene.placed.append(Placement.record(kind: "ta_tableau_stand", mesh: one, transform: f.transform))
            scene.colliders.addCylinder(center: SIMD2(p.x, p.z), radius: 0.4, minY: p.y - 2, maxY: p.y + 2)
            var lamp = MeshBuilder()
            lamp.box(size: SIMD3(0.34, 0.46, 0.34), surface: Surface(color: SIMD3(0.9, 0.78, 0.5), roughness: 0.3, material: .emissiveGlass), transform: translation(SIMD3(0, 0.23, 0)))
            lamp.cone(radius: 0.26, height: 0.18, segments: 4, smooth: false, surface: ArchiveProps.iron, transform: translation(SIMD3(0, 0.46, 0)) * rotationY(Float.pi / 4))
            scene.add(lanternName(side), mesh: lamp.build(device: device, label: "tableau lantern"), uniforms: ObjectUniforms(model: translation(SIMD3(p.x, f.transform.columns.3.y + 1.2, p.z))))
        }
        scene.add("ta_tableau_stands", mesh: stands.build(device: device, label: "tableau stands"), uniforms: ObjectUniforms(model: matrix_identity_float4x4))
        // The light on the wall: a warm wash over its face while a version is shown (the lit lantern is its source), then the figures: one flat dark cut-out per posture and slot (shown by `updateTableau`).
        var glow = MeshBuilder()
        glow.box(size: SIMD3(hw * 2 - 0.2, wallHeight - 0.3, 0.02), surface: Surface(color: SIMD3(1.0, 0.82, 0.55), roughness: 0.5, material: .emissiveGlass), transform: translation(SIMD3(0, wallHeight / 2, 0.215)))
        var gu = ObjectUniforms(model: up.transform, tint: SIMD4(1, 1, 1, 1)); gu.emissive = SIMD4(1.0, 0.72, 0.38, 0.9)
        scene.add(glowName, mesh: glow.build(device: device, label: "tableau glow"), uniforms: gu, hidden: true)
        for posture in TableauPosture.allCases {
            for i in 0..<2 {
                scene.add(figureName(posture, i), mesh: silhouette(posture).build(device: device, label: "tableau figure"), uniforms: ObjectUniforms(model: up.transform, tint: SIMD4(1, 1, 1, 1)), hidden: true)
            }
        }
    }

    /// A flat dark cut-out of unit height standing on y = 0, centred on x = 0 (x along the wall), 2 cm thick: head, body, legs and arms as boxes and discs (no detail: a silhouette).
    static func silhouette(_ p: TableauPosture) -> MeshBuilder {
        var m = MeshBuilder()
        let ink = Surface(color: SIMD3(0.018, 0.018, 0.022), roughness: 1.0)
        func bar(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ w: Float) {                  // a limb: a thin box between two points
            let d = b - a, len = simd_length(d)
            m.box(size: SIMD3(w, len, 0.02), surface: ink, transform: translation(SIMD3((a.x + b.x) / 2, (a.y + b.y) / 2, 0)) * rotationZ(atan2(d.x, d.y) * -1))
        }
        func disc(_ c: SIMD2<Float>, _ r: Float) { m.cylinder(radiusTop: r, radiusBottom: r, height: 0.02, segments: 14, smooth: false, surface: ink, transform: translation(SIMD3(c.x, c.y, 0.01)) * rotationX(Float.pi / 2)) }
        // A water column as the player knows it: two walls of glass, a cap, a foot, and the water standing in it.
        func column(_ x: Float, water: Float) {
            for sx: Float in [-1, 1] { bar(SIMD2(x + sx * 0.085, 0), SIMD2(x + sx * 0.085, 1.08), 0.022) }
            bar(SIMD2(x - 0.12, 1.09), SIMD2(x + 0.12, 1.09), 0.05)
            bar(SIMD2(x - 0.12, 0.02), SIMD2(x + 0.12, 0.02), 0.05)
            m.box(size: SIMD3(0.17, water, 0.018), surface: ink, transform: translation(SIMD3(x, water / 2, 0)))
        }
        // The world's own valve (`WaterColumns.addSeaValve`): a standpipe and a lever with a thick grip.
        func valve(_ x: Float, foot: Float, top: Float, grip: Float) {
            bar(SIMD2(x, foot), SIMD2(x, top), 0.035)
            disc(SIMD2(x, top), 0.032)
            bar(SIMD2(x, top), SIMD2(grip, top), 0.028)
            bar(SIMD2(grip, top), SIMD2(grip + (grip < x ? 0.09 : -0.09), top), 0.062)
        }
        let kneels = p == .shuttingValveKneeling || p == .joiningColumnsKneeling
        let hip: Float = kneels ? 0.27 : 0.45, shoulder: Float = kneels ? 0.60 : 0.78
        func person(_ x: Float, hands: [SIMD2<Float>]) {
            disc(SIMD2(x, shoulder + 0.13), 0.075)
            bar(SIMD2(x, hip), SIMD2(x, shoulder), 0.13)
            for (sx, hand) in zip([Float(-1), 1], hands) { bar(SIMD2(x + sx * 0.06, shoulder - 0.02), hand, 0.055) }
        }
        func legs(_ x: Float) {
            if kneels { bar(SIMD2(x, hip), SIMD2(x + 0.16, 0.14), 0.09); bar(SIMD2(x + 0.16, 0.14), SIMD2(x + 0.14, 0.02), 0.07); bar(SIMD2(x, hip), SIMD2(x - 0.12, 0.03), 0.09) }
            else { for sx: Float in [-1, 1] { bar(SIMD2(x + sx * 0.04, hip), SIMD2(x + sx * 0.08, 0), 0.08) } }
        }
        switch p {
        case .shuttingValve, .shuttingValveKneeling:          // Ilse: long skirt, her lamp in the free hand
            let lamp = SIMD2<Float>(-0.24, hip - 0.03)
            person(0, hands: [lamp + SIMD2(0, 0.09), SIMD2(0.19, 0.55)])
            if kneels {          // down on one knee: the skirt pools wide and low, trailing behind her, the knee up in front (a shorter standing skirt read as a shorter woman)
                for (w, x, y): (Float, Float, Float) in [(0.60, -0.10, 0.03), (0.44, -0.05, 0.09), (0.20, -0.01, 0.20)] { m.box(size: SIMD3(w, 0.07, 0.02), surface: ink, transform: translation(SIMD3(x, y, 0))) }
                bar(SIMD2(0, hip), SIMD2(0.19, 0.24), 0.11); bar(SIMD2(0.19, 0.24), SIMD2(0.19, 0.03), 0.07)
            } else {
                for k in 0..<5 { let t = Float(k) / 5, rise = (hip + 0.02) / 5
                    m.box(size: SIMD3(0.29 - 0.16 * t, rise + 0.004, 0.02), surface: ink, transform: translation(SIMD3(0, (Float(k) + 0.5) * rise, 0))) }
            }
            bar(lamp + SIMD2(0, 0.10), lamp + SIMD2(0, 0.04), 0.016)
            m.box(size: SIMD3(0.09, 0.11, 0.022), surface: ink, transform: translation(SIMD3(lamp.x, lamp.y - 0.015, 0)))
            column(0.62, water: 0.68)
            bar(SIMD2(0.42, 0.68), SIMD2(0.82, 0.68), 0.022)                                                 // the line the water stands at
            bar(SIMD2(0.34, 0.10), SIMD2(0.55, 0.10), 0.05)                                                  // the pipe into the column
            valve(0.34, foot: 0, top: 0.55, grip: 0.16)
        case .joiningColumns, .joiningColumnsKneeling:          // Oren: the lens slung on his back
            legs(-0.20)
            person(-0.20, hands: [SIMD2(-0.36, hip + 0.02), SIMD2(-0.03, 0.46)])
            m.torus(major: 0.11, minor: 0.024, segments: 20, sides: 5, surface: ink, transform: translation(SIMD3(-0.36, shoulder - 0.02, 0)) * rotationX(Float.pi / 2))
            bar(SIMD2(-0.30, shoulder - 0.07), SIMD2(-0.22, shoulder - 0.13), 0.022)
            column(-0.66, water: 0.80); column(0.52, water: 0.30)
            bar(SIMD2(-0.57, 0.12), SIMD2(0.43, 0.12), 0.06)                                                 // one unbroken pipe, foot to foot
            valve(0.14, foot: 0.12, top: 0.46, grip: -0.05)
        }
        return m
    }

    /// Called each game tick from `ArchiveProps.update`: the wall shows nothing while no lantern is lit; while a version is shown its two figures stand on the wall (their places from `ShadowTableaux.archive`,
    /// drifting a little with `ShadowTableaux.shift`), the wall glows warm, and nothing is drawn for the other version.
    static func updateTableau(_ scene: Scene, shown: PageAuthor?, time: Float) {
        for p in TableauPosture.allCases { for i in 0..<2 { scene.update(figureName(p, i)) { $0.hidden = true } } }
        guard let version = shown else { scene.update(glowName) { $0.hidden = true }; return }
        scene.update(glowName) { $0.hidden = false }
        let w = ArchiveLayout.tableauWall, hw = ArchiveLayout.tableauHalfWidth
        let base = Placement.upright(terrain: scene.terrain, x: w.x, z: w.z, radius: hw, yaw: 0).transform.columns.3.y
        for (i, f) in ShadowTableaux.archive.figures(version).enumerated() where i < 2 {
            let x = w.x + (f.x - 0.5) * (hw * 2 - 0.8) + 0.12 * ShadowTableaux.shift(time)
            let h = f.height * (wallHeight - 0.4) / 1.0
            scene.update(figureName(f.posture, i)) { $0.hidden = false; $0.uniforms.model = translation(SIMD3(x, base + 0.15, w.z + 0.23)) * scaling(SIMD3(h, h, 1)) }
        }
    }

    // MARK: The way back (F09.1)

    /// The lens on each quay that takes the player back to Varrow (#107, #115: the prompt "Return through the lens" showed with nothing there). A pale-stone post with a brass collar holds a lens ring
    /// upright (the lens-portal look of Varrow's lens room and the Glass Wood: a glass torus, a luminous disc, a soft core), at the spot of `TideSpots.quayReturn`; the box sits on the ring.
    static func addReturns(_ scene: Scene, device: MTLDevice) {
        for side in [PageAuthor.ilse, .oren] {
            let c = TideSpots.quayReturn(side)
            let name = side == .oren ? "oren" : "ilse"
            var post = MeshBuilder()
            let base = scene.groundHeight(x: c.x, z: c.z), h = c.y - base
            // The plinth stops under the ring (the ring's lowest point is 1.07 m below its centre): nothing stands in front of the lens.
            let top = c.y - 1.1, ph = max(top - base, 0.3)
            post.chamferBox(size: SIMD3(0.6, ph + 0.3, 0.6), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(c.x, top - ph / 2 - 0.15 + 0.15 - 0.15 + 0.15, c.z)))
            post.chamferBox(size: SIMD3(0.8, 0.1, 0.8), chamfer: 0.02, surface: ArchiveProps.brass, transform: translation(SIMD3(c.x, top + 0.05, c.z)))
            scene.colliders.addCylinder(center: SIMD2(c.x, c.z), radius: 0.4, minY: base - 1, maxY: c.y + 1)
            scene.add("ta_return_post_\(name)", mesh: post.build(device: device, label: "return post"), uniforms: ObjectUniforms(model: matrix_identity_float4x4))
            LensLook.add(to: scene, device: device, ringName: "ta_return_ring_\(name)", coreName: "ta_return_core_\(name)", model: translation(c), tint: side == .oren ? SIMD3(0.6, 0.8, 1.0) : SIMD3(1.0, 0.8, 0.5))
        }
    }

    // MARK: The tools lying in the world

    static func addFinds(_ scene: Scene, device: MTLDevice) {
        // The tuning fork (`ti_find_fork`): a brass fork on a small slate stand, laid on a ledger-stack's end plinth; the lens (`ti_find_lens`): a glass disc in a brass ring on a stone block. Neither glows.
        func stand(at p: SIMD3<Float>, build: (inout MeshBuilder) -> Void, name: String, kind: String) {
            let up = Placement.upright(terrain: scene.terrain, x: p.x, z: p.z, radius: 0.5, yaw: Float(p.x))
            var b = MeshBuilder()
            let d = up.depth + 0.3
            b.chamferBox(size: SIMD3(0.7, d + 0.7, 0.5), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(0, (0.7 - d) / 2, 0)))
            var tool = MeshBuilder()          // F11 A8 (#134): the tool is its own item, so taking it leaves the stand and nothing else
            build(&tool)
            var all = b; build(&all)
            scene.placed.append(Placement.record(kind: kind, mesh: all, transform: up.transform))
            scene.colliders.addCylinder(center: SIMD2(p.x, p.z), radius: 0.4, minY: p.y - 2, maxY: p.y + 2)
            scene.add(name + "_stand", mesh: b.build(device: device, label: name + "_stand"), uniforms: ObjectUniforms(model: up.transform))
            scene.add(name, mesh: tool.build(device: device, label: name), uniforms: ObjectUniforms(model: up.transform))
        }
        stand(at: ArchiveLayout.findFork, build: { b in
            let y: Float = 0.70                      // the stand's top (F11 A3)
            b.cylinder(radiusTop: 0.012, radiusBottom: 0.014, height: 0.16, segments: 8, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(0, y, 0)))
            for sx: Float in [-1, 1] { b.cylinder(radiusTop: 0.011, radiusBottom: 0.011, height: 0.26, segments: 8, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(sx * 0.03, y + 0.16, 0))) }
            b.torus(major: 0.03, minor: 0.011, segments: 12, sides: 6, surface: ArchiveProps.brass, transform: translation(SIMD3(0, y + 0.16, 0)) * rotationZ(Float.pi / 2) * rotationX(Float.pi / 2))
        }, name: "ti_find_fork", kind: "ta_find")
        stand(at: ArchiveLayout.findLens, build: { b in
            // A round glass standing IN its brass rim (it lay flat through an upright ring and read as a valve wheel: #134, #109), on a short brass foot.
            let tilt = translation(SIMD3(0, 0.97, 0)) * rotationX(Float.pi / 2 - 0.25)
            b.torus(major: 0.2, minor: 0.025, segments: 24, sides: 6, surface: ArchiveProps.brass, transform: tilt)
            b.cylinder(radiusTop: 0.19, radiusBottom: 0.19, height: 0.02, segments: 24, smooth: false, surface: Surface(color: SIMD3(0.55, 0.8, 1.0), roughness: 0.05, material: .emissiveGlass), transform: tilt * translation(SIMD3(0, -0.01, 0)))
            b.cylinder(radiusTop: 0.025, radiusBottom: 0.05, height: 0.06, segments: 8, smooth: true, surface: ArchiveProps.brass, transform: translation(SIMD3(0, 0.695, 0)))
        }, name: "ti_find_lens", kind: "ta_find")
    }

    // MARK: The Great Ledger gallery

    /// The court's stone lining (a wall round the pit with the ramp's opening on the west, a coping), its slate floor, and its water: the water is an item drawn by the water pass (see `DrawItem.isWaterBody`).
    static func addGallery(_ scene: Scene, device: MTLDevice) {
        let g = ArchiveTerrain.gallery
        let c = g.centre, hx = g.half.x, hz = g.half.y
        let top = ArchiveTerrain.levels[2], floorY = galleryFloor
        var b = MeshBuilder()
        let lining = Surface(color: SIMD3(0.34, 0.37, 0.37), roughness: 0.9, material: .masonry)
        let wallH = top - floorY + 0.5
        // Walls are axis-aligned boxes (no rotation: the masonry mapping streaks on a box turned about Y), each with a row of collider posts so the lining holds the player out of the court.
        func wall(from a: SIMD2<Float>, to bb: SIMD2<Float>) {
            let d = bb - a, len = simd_length(d), mid = (a + bb) / 2
            let alongX = abs(d.x) > abs(d.y)
            let t = alongX ? SIMD3<Float>(len, wallH + 3.0, 0.7) : SIMD3<Float>(0.7, wallH + 3.0, len)
            let cap = alongX ? SIMD3<Float>(len + 0.4, 0.25, 1.0) : SIMD3<Float>(1.0, 0.25, len + 0.4)
            b.chamferBox(size: t, chamfer: 0.04, surface: lining, transform: translation(SIMD3(mid.x, floorY - 3.0 + (wallH + 3.0) / 2, mid.y)))
            b.chamferBox(size: cap, chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(mid.x, floorY + wallH + 0.1, mid.y)))
            let n = Int((len / 0.8).rounded(.up))
            for k in 0...n { let q = a + d * (Float(k) / Float(n)); scene.colliders.addCylinder(center: q, radius: 0.55, minY: floorY - 3, maxY: floorY + wallH + 2) }
        }
        // North, south and east walls whole; the west wall in two pieces with a 7 m opening where the route's ramp enters (at the route's z).
        let open: Float = 3.5, ramp = ArchiveLayout.greatLedger.z
        wall(from: SIMD2(c.x - hx, c.y - hz), to: SIMD2(c.x + hx, c.y - hz)); wall(from: SIMD2(c.x - hx, c.y + hz), to: SIMD2(c.x + hx, c.y + hz)); wall(from: SIMD2(c.x + hx, c.y - hz), to: SIMD2(c.x + hx, c.y + hz))
        wall(from: SIMD2(c.x - hx, c.y - hz), to: SIMD2(c.x - hx, ramp - open)); wall(from: SIMD2(c.x - hx, ramp + open), to: SIMD2(c.x - hx, c.y + hz))
        // The floor: dark slate slabs (one dressed slab, a darker joint grid of boxes).
        b.chamferBox(size: SIMD3(hx * 2, 0.12, hz * 2), chamfer: 0.02, surface: Surface(color: SIMD3(0.20, 0.23, 0.24), roughness: 0.85, material: .slab), transform: translation(SIMD3(c.x, galleryPaving - 0.06, c.y)))
        // F09.7 (#101): what the water was hiding. The lamp on its stand beside the Great Ledger ("At the stand beside it a lamp is burning", page 15): the stand is part of the court, the lamp is an item that
        // `TideArchivePuzzle` lights as the water goes down (cold while the court is flooded), so the gain of opening the gates is a light you can see on the revealed floor.
        let ledger = ledgerLamp
        b.chamferBox(size: SIMD3(0.5, 1.1, 0.5), chamfer: 0.03, surface: ArchiveProps.slateLight, transform: translation(SIMD3(ledger.x, floorY + 0.5, ledger.z)))
        b.chamferBox(size: SIMD3(0.7, 0.1, 0.7), chamfer: 0.02, surface: ArchiveProps.slate, transform: translation(SIMD3(ledger.x, floorY + 1.1, ledger.z)))
        scene.colliders.addCylinder(center: SIMD2(ledger.x, ledger.z), radius: 0.4, minY: floorY - 1, maxY: floorY + 2)
        var lamp = MeshBuilder()
        lamp.box(size: SIMD3(0.34, 0.46, 0.34), surface: Surface(color: SIMD3(0.9, 0.78, 0.5), roughness: 0.3, material: .emissiveGlass), transform: translation(SIMD3(0, 0.23, 0)))
        lamp.cone(radius: 0.26, height: 0.18, segments: 4, smooth: false, surface: ArchiveProps.iron, transform: translation(SIMD3(0, 0.46, 0)) * rotationY(Float.pi / 4))
        scene.add(ledgerLampName, mesh: lamp.build(device: device, label: "ledger lamp"), uniforms: ObjectUniforms(model: translation(SIMD3(ledger.x, floorY + 1.2, ledger.z)), tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(1.0, 0.72, 0.3, 0)))
        scene.add("ta_court", mesh: b.build(device: device, label: "gallery court"), uniforms: ObjectUniforms(model: matrix_identity_float4x4))
        // The water: a flat grid over the court at its full level; B lowers it by moving the model down (`drainDepth`); the water pass draws it as a calm pool and lifts it a little with the tide.
        var w = MeshBuilder()
        let nx = Int(hx * 2), nz = Int(hz * 2)
        var pos: [SIMD3<Float>] = [], nrm: [SIMD3<Float>] = [], idx: [UInt32] = []
        for j in 0...nz { for i in 0...nx { pos.append(SIMD3(c.x - hx + Float(i), galleryFull, c.y - hz + Float(j))); nrm.append(SIMD3(0, 1, 0)) } }
        for j in 0..<nz { for i in 0..<nx { let a = UInt32(j * (nx + 1) + i), b2 = a + 1, c2 = a + UInt32(nx + 1), d = c2 + 1; idx.append(contentsOf: [a, c2, d, a, d, b2]) } }
        w.addIndexed(positions: pos, indices: idx, smoothNormals: nrm, surface: Surface(color: SIMD3(0.5, 0.7, 0.7), roughness: 0.1), transform: matrix_identity_float4x4)
        scene.add(waterName, mesh: w.build(device: device, label: "gallery water"), uniforms: ObjectUniforms(model: matrix_identity_float4x4), refractive: true)
    }

    /// F09.4 (#108: "I am standing at least partway in the water but my footsteps sound like dry sand"): metres of water over the ground at `p` (x, z) inside the Great Ledger gallery's court, the same surface
    /// the water pass draws and the wading limit uses (`Player.galleryWater`: where the court is and how high the water stands now); 0 outside the court or on dry ground. The gallery's water is a body of its
    /// own, higher than the sea the Tide moves in the channels: `Game.archiveWaterDepth` takes the larger of the two.
    static func galleryDepth(at p: SIMD2<Float>, ground: Float) -> Float {
        guard let g = Player.galleryWater else { return 0 }
        let d = simd_abs(p - g.centre)
        guard d.x < g.half.x && d.y < g.half.y else { return 0 }
        return max(0, g.level - ground)
    }

    /// The gallery water's surface height now: its full level, lowered by the drain (B moves its model down), raised a little by the tide while it is held. For the wading limit (`Player`).
    static func waterLevel(_ scene: Scene, clock: Float) -> Float {
        let y = scene.items.first { $0.name == waterName }?.uniforms.model.columns.3.y ?? 0
        let held = max(0, 1 + y / drainDepth)
        return galleryFull + y + galleryTideRise(clock: clock) * held
    }
}

extension float4x4 {
    /// The point `p` transformed by this matrix (w = 1).
    func act(_ p: SIMD3<Float>) -> SIMD3<Float> { let q = self * SIMD4(p, 1); return SIMD3(q.x, q.y, q.z) }
}
