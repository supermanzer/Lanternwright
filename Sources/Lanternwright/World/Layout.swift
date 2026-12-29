import simd

/// Every landmark position lives here (docs/TASKS.md §0). Terrain flattens a pad around each landmark
/// so props sit on solid ground. Units are metres; +Y up, north = -Z, east = +X.
enum Layout {
    struct Pad {
        var center: SIMD3<Float>    // y is the exact ground height at the centre
        var radius: Float           // flat radius
        var blend: Float = Terrain.padBlend   // terrain eases back to its natural shape over this many metres beyond it
    }

    // Landmarks
    static let dockEnd = SIMD3<Float>(175, 0.8, 205)        // spawn: walking surface at the dock's seaward end
    static let dockShore = SIMD3<Float>(150, 1.5, 172)      // where the dock meets the beach
    /// F11 A2 (#122): the lantern path's corners (its waypoints, the pads and the plazas). The resonance stones stand OFF the path, a few metres to one side of each corner, just past its edge, where the ground is still level.
    static let tideWaypoint = SIMD3<Float>(118, 3, 118)
    static let windWaypoint = SIMD3<Float>(40, 34, 55)
    static let summitWaypoint = SIMD3<Float>(-5, 66, -18)
    static let tideStone = SIMD3<Float>(123.0, 3, 113.75)
    static let windStone = SIMD3<Float>(35.0, 34, 59.25)
    static let summitStone = SIMD3<Float>(0.4, 66, -21.6)

    /// The worn earth spurs, one to each stone (tide, wind, stone): from the path (`junction`, on the leg coming in) to the stone's foot, as if keepers walked to the stones before the path to the lighthouse was laid.
    static let stoneSpurs: [(junction: SIMD2<Float>, foot: SIMD2<Float>)] = [(dockShore, tideWaypoint, tideStone), (tideWaypoint, windWaypoint, windStone), (windWaypoint, summitWaypoint, summitStone)].map { from, corner, stone in
        let c = SIMD2(corner.x, corner.z), u = simd_normalize(c - SIMD2(from.x, from.z)), junction = c - u * 9
        let s = SIMD2(stone.x, stone.z)
        return (junction, s + simd_normalize(junction - s) * 0.9)
    }
    /// Where the player comes from to stone k along the path: the point its glyph faces (10 m back along the incoming leg).
    static func stoneApproach(_ k: Int) -> SIMD3<Float> {
        let from = [dockShore, tideWaypoint, windWaypoint][k], corner = [tideWaypoint, windWaypoint, summitWaypoint][k]
        return corner + simd_normalize(from - corner) * 10
    }
    /// The half width of a spur's trodden earth (m), where its edge has faded out.
    static let spurHalfWidth: Float = 0.7, spurFade: Float = 0.55
    /// 1 on a spur's trodden earth, easing to 0 over `spurFade` m beyond `spurHalfWidth` (the terrain shader draws the same from these numbers).
    static func spurWeight(x: Float, z: Float, half: Float = spurHalfWidth, fade: Float = spurFade) -> Float {
        let p = SIMD2(x, z)
        var best: Float = .infinity
        for s in stoneSpurs {
            let ab = s.foot - s.junction, t = min(max(simd_dot(p - s.junction, ab) / simd_dot(ab, ab), 0), 1)
            best = min(best, simd_length(p - (s.junction + ab * t)))
        }
        return 1 - smoothstep(half, half + fade, best)
    }
    static let lighthouse = SIMD3<Float>(-30, 68, -48)
    static let causewayStart = SIMD3<Float>(-35, 1.5, -225)
    static let isletCenter = SIMD3<Float>(-40, 5, -320)
    /// A bell buoy out at sea, east of the dock (sound only, plus a small floating mesh). y = the waterline.
    static let buoy = SIMD3<Float>(262, 0, 222)
    /// Faces along the dock toward the shore (north-west), so walking forward stays on the planks.
    /// = atan2(dx, -dz) for dockEnd -> dockShore.
    static let spawnYaw: Float = -0.65

    static let pads: [Pad] = [
        Pad(center: dockShore, radius: 5, blend: 8),       // short ramp: the beach must end near here so the dock reaches water
        Pad(center: tideWaypoint, radius: 6),
        Pad(center: windWaypoint, radius: 6),
        Pad(center: summitWaypoint, radius: 6),
        Pad(center: lighthouse, radius: 14),
        Pad(center: causewayStart, radius: 8),
        Pad(center: isletCenter, radius: 30),
    ]

    /// The dock's walkable strip: dockShore -> dockEnd, extended 1.5 m landward and 2 m seaward so that the spawn
    /// point (exactly at dockEnd) is safely inside it rather than on a floating-point knife edge.
    static func dockStrip() -> (a: SIMD2<Float>, b: SIMD2<Float>, y0: Float, y1: Float) {
        let s = SIMD2(dockShore.x, dockShore.z), e = SIMD2(dockEnd.x, dockEnd.z)
        let len = simd_length(e - s), dir = (e - s) / len
        let slope = (dockEnd.y - dockShore.y) / len
        return (s - dir * 1.5, e + dir * 2, dockShore.y - slope * 1.5, dockEnd.y + slope * 2)
    }

    /// Lantern path, in walking order.
    static let lanternPath: [SIMD3<Float>] = [dockShore, tideWaypoint, windWaypoint, summitWaypoint, lighthouse]
    /// The lit route the player is led along (F01 W5): the stones' path plus a graded descent from the lighthouse to the causeway's start on the north shore, whose
    /// hillside is a cliff (a 1.0 grade) that the 40 degree walking limit no longer lets anyone climb. The terrain cuts a graded bench along it and lanterns follow it.
    static let route: [SIMD3<Float>] = lanternPath + [causewayStart]

    // Terrain shape. The island is the union of three lobes (see Terrain.height):
    //  - a hill: radial profile about `hillCenter` out to `hillRadius`;
    //  - a low shelf along the spine hillCenter -> spineEnd, which carries the south-east shore and the dock;
    //  - the islet, a small hill about isletCenter.
    static let hillCenter = SIMD2<Float>(-15, -35)
    static let hillRadius: Float = 215
    static let hillPeak: Float = 72
    static let spineEnd = SIMD2<Float>(125, 125)
    static let shelfRadius: Float = 75
    static let shelfHeight: Float = 3.5
    static let isletRadius: Float = 42
    static let isletPeak: Float = 7
    static let seaFloor: Float = -24
    /// F09.8: how much the seabed of the strait between the north shore and the lens islet is lowered (see `TerrainSpec.varrow`).
    static let strait: Float = 2.2
}

// MARK: Navigation (M10.3, builder B)
// The soft corridors each world confines the player to (see Game/Navigation.swift for the model and M10.4 for what happens at the edge). The routes are the
// worlds' own paths: Varrow's graded lantern route (the same polyline the terrain cuts its bench along, so the trail follows the path weight) and the Glass Wood's
// walking route, plus the dock, the causeway, and the pool's rim. Every number below is built from the landmark constants above or `GlassLayout`'s; there are no new
// positions here. Widths: trails are 9 to 11 m wide, plazas 20 m round the landmarks (the plan asks for corridors that never feel like rails).
extension Layout {
    enum Navigation {
        static let trailHalfWidth: Float = 5.5
        private static func xz(_ p: SIMD3<Float>) -> SIMD2<Float> { SIMD2(p.x, p.z) }

        static func network(for kind: WorldKind) -> NavNetwork {
            switch kind {
            case .varrow: return varrow
            case .glassWood: return glassWood
            case .tideArchive: return tideArchive
            case .twoLamps: return twoLamps
            }
        }

        /// M10.7: the loose versions (trails and plazas 1.6x wider), built once (a network builds its graph when it is made: never per tick).
        static let varrowLoose = varrow.widened(by: Guidance.looseWidth)
        static let glassWoodLoose = glassWood.widened(by: Guidance.looseWidth)
        static let tideArchiveLoose = tideArchive.widened(by: Guidance.looseWidth)

        /// The network for a guidance setting (nil in free roam).
        static func network(for kind: WorldKind, guidance: Guidance) -> NavNetwork? {
            switch guidance {
            case .free: return nil
            case .guided: return network(for: kind)
            case .loose: return kind == .varrow ? varrowLoose : (kind == .glassWood ? glassWoodLoose : (kind == .tideArchive ? tideArchiveLoose : twoLampsLoose))
            }
        }
        /// What the player is confined to right now (`Player.guidance`): nil in free roam.
        static func active(for kind: WorldKind) -> NavNetwork? { network(for: kind, guidance: Player.guidance) }

        /// S03.4a: where the lighthouse signal points once the altar is solved (builder A draws it from these, so nothing is spelled out twice): along the way the player comes up from the
        /// lens islet (the causeway's start), and at the door (its south face).
        static var signalTrailPoint: SIMD3<Float> { causewayStart }
        /// F11 B4 (#126): after the sweeps and the rest, the beam flashes at the door once for each note of the lamp's phrase, as the note is struck (`ToneTable.answerDelays`); `BeamSignal` has the windows.
        enum SignalPattern {
            /// Seconds each flash is lit (the notes are at least 0.55 s apart, so flashes stay apart), dark before the first (after the rest), and dark after the last before the sweeps begin again.
            static let flashSeconds: Float = 0.35, leadSeconds: Float = 0.8, tailSeconds: Float = 2.6
        }
        static var signalDoorPoint: SIMD3<Float> { lighthouse + SIMD3(0, 0, Lighthouse.wallR(2.0) + 1) }

        /// Varrow: dock -> beach -> shore path -> tide stone -> ridge -> wind stone -> summit route -> lighthouse -> north descent -> causeway -> islet.
        static let varrow: NavNetwork = {
            let r = Layout.route.map(xz)                       // dockShore, tide, wind, summit, lighthouse, causewayStart
            let w = trailHalfWidth
            let trails = [
                NavNetwork.Trail("dock", [xz(dockEnd), xz(dockShore)], halfWidth: 4.5),
                NavNetwork.Trail("shore path", [r[0], r[1]], halfWidth: w),
                NavNetwork.Trail("ridge path", [r[1], r[2]], halfWidth: w),
                NavNetwork.Trail("summit route", [r[2], r[3], r[4]], halfWidth: w),
                NavNetwork.Trail("north descent", [r[4], r[5]], halfWidth: w),
                NavNetwork.Trail("causeway", [r[5], xz(isletCenter)], halfWidth: 5),
            ] + zip(["tide", "wind", "summit"], Layout.stoneSpurs).map { name, s in NavNetwork.Trail("\(name) stone spur", [s.junction, s.foot], halfWidth: 3.5) }
            let plazas = [
                NavNetwork.Plaza(name: "beach landing", center: r[0], radius: 14),
                NavNetwork.Plaza(name: "tide stone plaza", center: r[1], radius: 20),
                NavNetwork.Plaza(name: "wind stone plaza", center: r[2], radius: 20),
                NavNetwork.Plaza(name: "summit stone plaza", center: r[3], radius: 20),
                NavNetwork.Plaza(name: "lighthouse plaza", center: r[4], radius: 26),
                NavNetwork.Plaza(name: "causeway landing", center: r[5], radius: 16),
                NavNetwork.Plaza(name: "lens islet", center: xz(isletCenter), radius: 36),
            ]
            let vantages = [
                NavNetwork.Vantage(name: "lighthouse from the dock", position: xz(dockEnd), target: lighthouse + SIMD3(0, 24, 0), tolerance: 4),
                NavNetwork.Vantage(name: "the lens from the causeway", position: xz(causewayStart), target: SIMD3(isletCenter.x - 1.2, isletCenter.y + 2.3, isletCenter.z), tolerance: 4),   // aimed 1.2 m west of the ring's centre: a trunk 7 m before the lens stands exactly on the line from the causeway (found by --nav-audit)
                // The stones pilot (M10.5; see docs/plans/M10-puzzle-notes.md). The hill is convex, so only the DOWNHILL direction shows more than one stone:
                // the climb station stands 14 m before the tide stone and frames the stone, the lantern path and the lighthouse above it; the descent station stands 10 m
                // past the summit stone and frames the wind stone and, beyond it on the beach, the tide stone (the target is halfway between their capstones).
                NavNetwork.Vantage(name: "the climb: the tide stone and the way up", position: xz(tideWaypoint) - normalize(xz(tideWaypoint) - xz(dockShore)) * 14, target: lighthouse + SIMD3(0, 24, 0), tolerance: 4),
                NavNetwork.Vantage(name: "the descent: the wind and tide stones, then the sea", position: xz(summitWaypoint) + normalize(xz(windWaypoint) - xz(summitWaypoint)) * 10,
                                   target: (windStone + tideStone) / 2 + SIMD3(0, 3, 0), tolerance: 4),
            ]
            // The player arrives from the Glass Wood beside the lens (Game.travel).
            return NavNetwork(trails: trails, plazas: plazas, vantages: vantages, spawn: xz(dockEnd), arrivals: [xz(isletCenter) + SIMD2(0, 5)])
        }()

        /// The Glass Wood: arrival -> western path -> mirror court -> junction -> chime ring, junction -> altar path -> altar, and a rim path round the pool's north bank.
        static let glassWood: NavNetwork = {
            let p = GlassLayout.path.map(xz)           // arrival, ., ., ., court, ., junction, ., ring, ., junction, altar
            let w = trailHalfWidth
            // The rim path: an arc 4 m beyond the pool's radius (the lip of its bank, which its 9 m width covers), round the pool's north side, from the mirror court to the chime ring.
            let pool = GlassTerrain.pool, rimR = GlassTerrain.poolRadius + 4
            let arc = stride(from: Float.pi, through: 2 * .pi + 0.001, by: .pi / 6).map { pool + SIMD2(cos($0), sin($0)) * rimR }
            let rim = [xz(GlassLayout.mirrorCourt)] + arc + [xz(GlassLayout.chimeRing)]
            let trails = [
                NavNetwork.Trail("western path", Array(p[0...6]), halfWidth: w),
                NavNetwork.Trail("chime path", Array(p[6...8]), halfWidth: w),
                NavNetwork.Trail("altar path", [p[10], p[11]], halfWidth: w),
                NavNetwork.Trail("pool rim path", rim, halfWidth: 4.5),
            ]
            let plazas = [
                NavNetwork.Plaza(name: "arrival pad", center: p[0], radius: 14),
                NavNetwork.Plaza(name: "mirror court", center: xz(GlassLayout.mirrorCourt), radius: 26),
                NavNetwork.Plaza(name: "junction", center: xz(GlassLayout.junction), radius: 12),
                NavNetwork.Plaza(name: "chime ring", center: xz(GlassLayout.chimeRing), radius: 22),
                NavNetwork.Plaza(name: "altar", center: xz(GlassLayout.altar), radius: 20),
            ]
            let vantages = [
                NavNetwork.Vantage(name: "the pool from its rim", position: pool + SIMD2(0, -(GlassTerrain.poolRadius + 2)), target: SIMD3(pool.x, 0, pool.y), tolerance: 4),   // the dome hides the pool from the altar path (checked): from the rim you look down into the bowl
                NavNetwork.Vantage(name: "the court from its approach", position: p[3], target: GlassLayout.mirrorCourt + SIMD3(0, 1.5, 0), tolerance: 4),
                NavNetwork.Vantage(name: "the altar from the junction", position: xz(GlassLayout.junction) + SIMD2(0, -10), target: GlassLayout.altar + SIMD3(0, 2, 0), tolerance: 4),
            ]
            return NavNetwork(trails: trails, plazas: plazas, vantages: vantages, spawn: xz(GlassLayout.arrival), arrivals: [xz(GlassLayout.arrival)])
        }()

        /// The Tide Archive (S04.1, builder A's minimal network for the new world: builder B's S04.5 / S04.8 refine it): the route from the lamp end up to the prism chamber, the east quay's approach,
        /// and a plaza at each landmark.
        static let tideArchive: NavNetwork = {
            let p = ArchiveLayout.path.map(xz)
            let w = trailHalfWidth
            let trails = [
                NavNetwork.Trail("the terraces", p, halfWidth: w),
                NavNetwork.Trail("the east quay", ArchiveLayout.eastApproach.map(xz), halfWidth: w),
                NavNetwork.Trail("the sluice walk", ArchiveLayout.sluiceWalk.map(xz), halfWidth: 4.5),
                // F11 B6 (#129): the dry way along the rims to the tide and wind columns, from the landing (beside the teaching column).
                NavNetwork.Trail("the column rim", [xz(ArchiveLayout.column(1)) + SIMD2(0, -2), xz(ArchiveLayout.landing), xz(ArchiveLayout.column(2)) + SIMD2(0, -2)], halfWidth: 4),
            ]
            let plazas = [
                NavNetwork.Plaza(name: "lamp end quay", center: xz(ArchiveLayout.lampEnd), radius: 16),
                NavNetwork.Plaza(name: "open end quay", center: xz(ArchiveLayout.openEnd), radius: 16),
                NavNetwork.Plaza(name: "landing", center: xz(ArchiveLayout.landing), radius: 18),
                NavNetwork.Plaza(name: "the stacks", center: xz(ArchiveLayout.stacks), radius: 24),
                NavNetwork.Plaza(name: "the gallery and its sluices", center: xz(ArchiveLayout.greatLedger), radius: 36),
                NavNetwork.Plaza(name: "the upper lamp", center: xz(ArchiveLayout.upperLamp), radius: 16),
                NavNetwork.Plaza(name: "the dome", center: xz(ArchiveLayout.dome), radius: 24),
                NavNetwork.Plaza(name: "the prism chamber", center: xz(ArchiveLayout.prismChamber), radius: 18),
            ]
            return NavNetwork(trails: trails, plazas: plazas, vantages: [], spawn: xz(ArchiveLayout.lampEnd), arrivals: [xz(ArchiveLayout.lampEnd), xz(ArchiveLayout.openEnd)])
        }()
    }
}

// MARK: The Tide Archive (S04.1, builder A)
/// Landmark positions of the Tide Archive (S04: a half-drowned observatory of ledger terraces; docs/plans/S04-phase2-tide-archive.md). Like the Glass Wood's, every height is read from the world's own base
/// terrain function (`ArchiveTerrain.base`), so a landmark sits at the natural height of the ground round it. The world runs from the SOUTH QUAYS (where the player arrives) up four terraces to the
/// brass dome and the prism chamber at the north end; the Great Ledger gallery is a sunken court on the second terrace's east side, behind the three sluices along its west wall.
enum ArchiveLayout {
    static let noise = Noise(seed: 20_26)
    static func groundY(_ x: Float, _ z: Float) -> Float { ArchiveTerrain.base(noise, x, z) }
    static func point(_ x: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, groundY(x, z), z) }

    /// Where the two routes land (S02 section 3: the lamp end for Ilse, the open end for Oren): two quays at the south edge, either side of the tide steps.
    static let lampEnd = point(-46, 128)
    static let openEnd = point(46, 128)
    /// F11 C8 (replaces Q120's seaward view of the retired tide gauge): the yaw a player arrives at a quay with: inland, at the teaching column (column 0), the first thing to go and look at.
    static func arrivalYaw(at quay: SIMD3<Float>) -> Float { let c = column(0); return atan2(c.x - quay.x, quay.z - c.z) }
    /// The first plaza, above the quays' landing: the tide steps start here.
    static let landing = point(0, 92)
    /// The shelves of ledgers on the second terrace, west.
    static let stacks = point(-58, 30)
    /// The Great Ledger gallery's floor (a sunken court on the second terrace, east). The three SLUICE ROOMS are sunken stone chambers on the lowest terrace, open to the sea: the tide floods them by
    /// depth, so each can be reached only while the water in it is wadeable (S04.2): the tide room's floor is just under the terrace (reachable most of the cycle), the wind room's lower, the stone room's lowest
    /// (reachable only near low tide). `sluiceFloors` are their floor heights (the ground there is flat at that height: pads with a short blend).
    static let greatLedgerXZ = SIMD2<Float>(70, -30)
    static let greatLedger = point(greatLedgerXZ.x, greatLedgerXZ.y)
    static let sluiceFloors: [Float] = [0.8, -0.2, -0.9]      // the source of truth: `Tide.windows` (B's Q33) are derived from these
    /// A sluice room is flat to `sluiceFlat` m round its centre and eases back into the terrace over `sluiceBlend` m more (the pad and the terrain's pit use the same two numbers: walls under 0.5).
    static let sluiceFlat: Float = 6, sluiceBlend: Float = 10
    static let sluiceSites: [SIMD2<Float>] = [SIMD2(-72, 108), SIMD2(72, 108), SIMD2(0, 118)]
    static let sluices: [SIMD3<Float>] = zip(sluiceSites, sluiceFloors).map { SIMD3($0.x, $1, $0.y) }      // not read from the terrain: the terrain is sunk to these heights
    /// S04.3 follow-up: where builder B's interactables stand (the Pending-A items): the six pages (10-15) in the order the route meets them, the chain map's plinth, the shadow-play wall and the lantern at
    /// each side of it (`tableauLantern[0]` Ilse's side, west; `[1]` Oren's, east), the two tools lying in the world, and the prism ring (the prism's own position).
    /// F09.1: every spot is ON the guided route (within ~3 m of its centreline) and in story order: 10 landing, 11 lectern at the stacks, 12 the Roll of Keepers' desk on the way to the gallery, 13 outside the prism chamber,
    /// 14 under the dome, 15 on the Great Ledger gallery's floor (appears once the water is down). `TideSpots` derives the interaction boxes from these, so a prop and its box cannot drift apart again.
    static let pageSpots: [SIMD3<Float>] = [besideRoute(9, 98), besideRoute(-54, 27), besideRoute(35, -23), besideRoute(3, -120), besideRoute(-7, -88), point(greatLedgerXZ.x - 4, greatLedgerXZ.y)]
    /// The spot on the route's graded strip nearest (x, z), then `offset` m across it from the centreline (towards the original spot): grass does not grow within 1.2 m of the route (`Terrain.pathWeight`), so a page lying
    /// there has no blade through it (#95), and the player passes it at arm's length.
    static func besideRoute(_ x: Float, _ z: Float, offset: Float = 0.8) -> SIMD3<Float> {
        let p = SIMD2<Float>(x, z)
        var best = (d: Float.infinity, q: p)
        for k in 0..<(path.count - 1) {
            let a = SIMD2(path[k].x, path[k].z), b = SIMD2(path[k + 1].x, path[k + 1].z), ab = b - a
            let t = min(max(simd_dot(p - a, ab) / max(simd_dot(ab, ab), 1e-6), 0), 1), q = a + ab * t
            if simd_length(p - q) < best.d { best = (simd_length(p - q), q) }
        }
        let away = p - best.q, d = simd_length(away)
        let q = d > 1e-3 ? best.q + away / d * offset : best.q + SIMD2(offset, 0)
        return point(q.x, q.y)
    }
    /// F12.6 (#150): clear of the dome's drum (9.65 m round (0, -104)) and west of the way to its door; it stood 8.8 m from the axis, inside the wall.
    static let chainMap = besideRoute(-11, -92, offset: 2.4)
    static let tableauWall = point(40, -44), tableauHalfWidth: Float = 4.0          // F11 C6: 4 m west of where it was, clear of the gallery court (x >= 48), whose water stood over Oren's lantern
    static let tableauLantern: [SIMD3<Float>] = [point(40 - 5.6, -42), point(40 + 5.6, -42)]
    static let findFork = point(-42, 43), findLens = point(-27, -62)
    static let prismRing = prismChamber + SIMD3(0, 1.75, 0)
    /// The third terrace's lamp stand and the way up to the dome.
    static let upperLamp = point(-36, -56)
    static let dome = point(0, -104)
    static let prismChamber = point(0, -132)

    /// The walking route, in order: either quay -> landing -> the stacks -> the sluices' approach -> the gallery -> the third terrace -> the dome -> the prism chamber.
    static let path: [SIMD3<Float>] = [
        lampEnd, point(-24, 110), landing, point(-30, 60), stacks, point(-14, 0), point(20, -20), point(44, -30), greatLedger, point(44, -30), point(10, -44), upperLamp, point(-12, -80), dome, prismChamber,
    ]
    /// The east quay's approach joins the route at the landing.
    static let eastApproach: [SIMD3<Float>] = [openEnd, point(24, 110), landing]
    /// The sluice walk: the three sluice rooms in a loop off the landing (tide room west, wind room east, stone room between, a little up the first rise).
    static let sluiceWalk: [SIMD3<Float>] = [landing, sluices[0], sluices[2], sluices[1], landing]

    static let pads: [Layout.Pad] = [
        Layout.Pad(center: lampEnd, radius: 9), Layout.Pad(center: openEnd, radius: 9), Layout.Pad(center: landing, radius: 12),
        Layout.Pad(center: stacks, radius: 16), Layout.Pad(center: greatLedger, radius: 22), Layout.Pad(center: upperLamp, radius: 9),
        Layout.Pad(center: dome, radius: 18), Layout.Pad(center: prismChamber, radius: 12),
    ] + sluices.map { Layout.Pad(center: $0, radius: sluiceFlat, blend: sluiceBlend) }
}

/// S05.1 (builder A): Ilse's site in the Tide Archive, the landmarks the props and builder B's interaction boxes both read (nothing is spelled out twice). The SHELF BAYS are the five units of the
/// stacks' first row (the row that faces the route: `ArchiveProps.addStacks` puts row 0 at `stacks.x - 9`, five units `stackSpacing` apart); the LEDGER ROOM is a small walled room off the route
/// on the stacks' pad north-west of the bays, where the ground is flat and clear of the walked route, its door in the south wall (towards the bays and the route); the three PIPES stand in the sluice rooms, in front of the gate and clear of the wheel, the lamp and the walking line.
extension ArchiveLayout {
    static let bayCount = 5
    static let stackSpacing: Float = 2.6
    /// Bay k's unit centre on the ground (x, z); the unit faces east (toward the route).
    static func bayXZ(_ k: Int) -> SIMD2<Float> { SIMD2(stacks.x - 9, stacks.z + (Float(k) - Float(bayCount - 1) / 2) * stackSpacing) }
    static func bay(_ k: Int) -> SIMD3<Float> { let p = bayXZ(k); return point(p.x, p.y) }
    /// The ledger room: centre of its floor, half sizes (x, z), the door's half width. The door is in the south wall (+z).
    static let ledgerRoom = point(-63, 16)
    static let ledgerHalf = SIMD2<Float>(3.4, 2.9)          // F12.11: wide enough for the Ledger Lift and its two columns (was 2.6 x 2.1)
    static let ledgerDoorHalf: Float = 0.9
    /// The middle of the door's opening on the floor, and the two things inside: the page on its desk and the sluice-room key's stand.
    static var ledgerDoor: SIMD3<Float> { ledgerRoom + SIMD3(0, 0, ledgerHalf.y) }
    static var ledgerPage: SIMD3<Float> { ledgerRoom + SIMD3(0, 1.0, -1.2) }
    static var ledgerKey: SIMD3<Float> { ledgerRoom + SIMD3(1.2, 0.95, -1.3) }
    /// Where pipe k stands in its sluice room (the gate faces south; the wheel is east, the lamp west, so the pipe is in front of the gate's west side).
    static let pipeOffset = SIMD3<Float>(-1.9, 0, 3.2)
    static func pipe(_ k: Int) -> SIMD3<Float> { sluices[k] + pipeOffset }
}

/// S05.2 (builder A): Oren's site in the Tide Archive. The ORRERY stands on the dome's pad, in front of the dome's south face (the door side), off the walked route (the route's last leg runs about 13 m to its
/// west); the three dome WINDOWS are portholes in the drum above the door, at the bearings below (radians from south, + east), 9.2 m from the dome's axis (`ArchiveProps.addDome`'s drum radius).
extension ArchiveLayout {
    static let orrery = point(5, -88)
    static let domeDrum: Float = 9.2
    static let domeWindowBearing: [Float] = [-0.46, 0, 0.46]
    /// Window k's (x, z) on the drum's surface.
    static func domeWindowXZ(_ k: Int) -> SIMD2<Float> { let b = domeWindowBearing[k]; return SIMD2(dome.x + sin(b) * domeDrum, dome.z + cos(b) * domeDrum) }
}

/// S05.4 (start, builder A): the DORMANT MODELS each route sees of the other's site from its own quay. Ilse's site is the stacks (the east quay, Oren's, looks across the terraces at them): a tall BELL MAST
/// stands behind the bays, an unlit lantern and a bell at its top. Oren's site is the dome (the west quay, Ilse's, sees the brass dome on the third terrace): a slender dark glass SPIRE stands beside it, the prism
/// chamber's glass in miniature, and it glows as the dome's windows light (`DomeWindows.set`). Both stand clear of every walked line.
extension ArchiveLayout {
    static let bellMast = point(-72, 36)
    static let prismSpire = point(18, -114)
}

extension ArchiveLayout {
    /// Grass-free discs beyond the pads' own (`Renderer`'s terrain texture reads them): the ledger room's floor (S05.2: grass came up through the slab, Q62) with a short soft edge.
    /// A8 (Q123): and a second disc for the apron in front of the ledger room's door (blades stood right at the sill, a8-ledger-before.png): centred 1.2 m out from the door's line, 2.4 m radius.
    static var bareDiscs: [(center: SIMD2<Float>, radius: Float)] {
        [(SIMD2(ledgerRoom.x, ledgerRoom.z), simd_length(ledgerHalf) + 0.6), (SIMD2(ledgerDoor.x, ledgerDoor.z + ledgerApron.offset), ledgerApron.radius),
         (SIMD2(dome.x, dome.z + 12), 2.6)]          // F12.12: the ramp to the dome's door
    }
    static let ledgerApron: (offset: Float, radius: Float) = (1.2, 2.4)
}

/// S05.4 (A5, builder A): the two VANTAGE STATIONS, one for each route, where the other route's site can be read across the island's terraces (Q91). Station 0 is Ilse's: where the way to the dome climbs onto the third terrace's rim,
/// the first place on the walked line from which the WHOLE orrery (its dial's edge, the highest arm's tip) and the dome's three windows clear the rim by 0.3 m, 30 m off (from the plain below, the orrery's hub is in sight at 80 m but the machine is hidden by the rim); station 1 is Oren's: on the landing's way up to the stacks,
/// where the five shelf bays and the bell mast are in line of sight (about 45 m off). `vantageStand` is the walked line; the post (a stone pedestal with a brass far-glass aimed at the target) stands `vantageSide` m
/// to the side that faces the target. Both numbers are checked by a terrain ray test in the selftest (`vantage`), so a change to the terraces cannot silently close a view.
extension ArchiveLayout {
    static let vantageStand: [SIMD3<Float>] = [point(-21.3, -70.7), point(-34, 55.7)]
    static let vantageSide: Float = 2.3, vantageAhead: Float = 3.0       // beside the walked line and a little ahead along the sight line, so the post is in the picture when the player looks at the target
    /// What station k looks at: the orrery's arms, and the middle of the five bays.
    static var vantageAim: [SIMD3<Float>] {
        return [SIMD3(orrery.x, orrery.y + 1.3, orrery.z), bay(2) + SIMD3(0, 2.0, 0)]
    }
    /// The post's centre on the ground: `vantageSide` m from the stand, at right angles to the walked line there, on the side that faces the target (so the glass points across the post, not back over the path).
    static func vantagePost(_ k: Int) -> SIMD3<Float> {
        let s = vantageStand[k], p = SIMD2(s.x, s.z), a = vantageAim[k]
        var best = (d: Float.infinity, dir: SIMD2<Float>(1, 0))
        for i in 0..<(path.count - 1) {
            let u = SIMD2(path[i].x, path[i].z), v = SIMD2(path[i + 1].x, path[i + 1].z), uv = v - u
            let t = min(max(simd_dot(p - u, uv) / max(simd_dot(uv, uv), 1e-6), 0), 1), d = simd_length(p - (u + uv * t))
            if d < best.d { best = (d, simd_normalize(uv)) }
        }
        var perp = SIMD2<Float>(-best.dir.y, best.dir.x)
        if simd_dot(perp, SIMD2(a.x, a.z) - p) < 0 { perp = -perp }
        let sight = simd_normalize(SIMD2(a.x, a.z) - p)
        return point(p.x + perp.x * vantageSide + sight.x * vantageAhead, p.y + perp.y * vantageSide + sight.y * vantageAhead)
    }
}

// MARK: The water columns (P03, F11 A1, builder A)
extension ArchiveLayout {
    /// P03: column 0 teaching (the landing), 1 tide, 2 wind, 3 stone (on the north rim of its sluice room, aside from the line of sight to its gate).
    /// F14.7 (#169): the slate post beside the first column's valve, which carries the scratched fork: where both quays' paths meet, before any gate.
    static let forkPost = point(7.8, 89.6)
    static func column(_ i: Int) -> SIMD3<Float> {
        let xz: [SIMD2<Float>] = [SIMD2(4.0, 89.0), SIMD2(sluiceSites[0].x + 3.8, sluiceSites[0].y - 16.5), SIMD2(sluiceSites[1].x - 3.8, sluiceSites[1].y - 16.5), SIMD2(sluiceSites[2].x - 4.0, sluiceSites[2].y - 16.5)]
        let p = xz[min(max(i, 0), 3)]
        return point(p.x, p.y)
    }
}

// MARK: The Two Lamps (F13)
/// Landmark positions of the finale world (docs/plans/F13-finale-world.md section 3): two shallow pans of still water, one behind the other, each worked from a stone point on its south shore. Everything is flat slabs and stairs
/// over a level salt floor, so what a player can stand on is exactly this list (and a knitted road: `LampPan.onRoad`).
enum LampsLayout {
    /// The salt floor: 0.72 m under the water (the depth in which 8 m ripples run at 2.7 m/s), deeper than a player wades. A stone foot and a road stand just clear of it.
    static let floor: Float = -0.72, foot: Float = 0.08, road: Float = 0.06, pan: Float = 0.03
    static let lowerTop: Float = 1.5, upperTop: Float = 4
    static let ilseLanding = SIMD3<Float>(-14, lowerTop, 92), orenLanding = SIMD3<Float>(14, lowerTop, 92)
    static func landing(_ side: PageAuthor) -> SIMD3<Float> { side == .oren ? orenLanding : ilseLanding }
    /// Arriving, the player faces the basin.
    static func arrivalYaw(_ side: PageAuthor) -> Float { let l = landing(side); return atan2(basin.x - l.x, l.z - basin.y) }
    static func returnLens(_ side: PageAuthor) -> SIMD3<Float> { landing(side) + SIMD3(0, 1.6, 5) }

    /// The teaching basin: a raised bowl; its two floats, at 1 m to the ring.
    static let basin = SIMD2<Float>(0, 78), basinRadius: Float = 3, basinWater: Float = lowerTop + 0.45
    static let basinFloats: [SIMD2<Float>] = [SIMD2(-1, 78), SIMD2(1, 78)]
    static let basinWinch = SIMD3<Float>(1.0, lowerTop + 1.0, 81.5)

    static let first = LampPan.Shape(lampX: 4, front: 60, north: 35.2, halfWidth: 14)
    static let fog = LampPan.Shape(lampX: 10, front: 14, north: -32, halfWidth: 22)
    static let shapes = [first, fog]
    /// How far south each pan's water runs, under its point.
    static let panSouth: [Float] = [70, 23]
    /// Where each sibling stood, on the upper point (x is mirrored); the last trees; and, on the sea far off, what an ending lights.
    static let worn = SIMD2<Float>(5.6, 15.2)
    static let trees: [SIMD2<Float>] = [SIMD2(26, 14), SIMD2(29, 8), SIMD2(25.5, 2), SIMD2(31, -3), SIMD2(27, -9), SIMD2(33, 17)]
    static let farVarrow = SIMD3<Float>(-30, -1, 420), farLight = SIMD3<Float>(14, -1, -330), farStand = SIMD3<Float>(10, -1, -190)
    static let standTop: [Float] = [lowerTop, upperTop]
    /// The half-widths of the two points beside their rails.
    static let standHalf: [Float] = [3.2, 9]

    static let gateFloat = SIMD2<Float>(0, 36), gateZ: Float = 33.8, gateHalf: Float = 2, gateHeight: Float = 2.5
    /// F14.9: how high the first pan's water throws what floats on it at a full leap; its margin (m) from a shore or a stone foot, where it lies down; and the row of floats before the far wall, one from each side of the stair to the pan's
    /// edges, each a cork with a staff and a ball, which at rest stands at the dark line on the wall behind.
    static let leap: Float = 1.2, lee: Float = 0.8
    static let corks: [SIMD2<Float>] = [-1, 1].flatMap { s in (0..<6).map { SIMD2(s * (1.5 + 2.2 * Float($0)), 36.05) } }
    static let corkStaff: Float = 1.7
    /// How much the shore lets the first pan's water move at `p`: nothing at its edges and at the two stone feet, all of it `lee` metres off.
    static func open(_ p: SIMD2<Float>) -> Float {
        let foot = max(abs(p.x) - 2, 58 - p.y)          // the lower point's foot and stair: |x| <= 2, z >= 58
        return smoothstep(0, lee, min(min(first.halfWidth - abs(p.x), p.y - first.north), foot))
    }
    static let hull = SIMD2<Float>(0, -8), hullPage = SIMD2<Float>(0.75, -7.3)
    /// Maren's lantern on its block of salt: 0.3 m clear of the water, 0.3 m across (plan 5.2: reach is measured to this box).
    static let lantern = SIMD3<Float>(0, 0.45, -8), lanternHalf: Float = 0.15
    static let bell = SIMD2<Float>(0, -30), bellPivot: Float = 11, bellArm: Float = 6
    /// The bell's swing at full strength (radians): it goes in proportion to the water's.
    static let bellSwing: Float = 50 * .pi / 180

    /// Where a lamp's two controls stand, at the edge of its point beside the rail: the winch in front, the slide bar behind it.
    static func winch(_ pan: Int, _ i: Int) -> SIMD3<Float> { control(pan, i, back: pan == 0 ? 1.6 : 2.0) }
    static func slider(_ pan: Int, _ i: Int) -> SIMD3<Float> { control(pan, i, back: pan == 0 ? 3.2 : 3.6) }
    private static func control(_ pan: Int, _ i: Int, back: Float) -> SIMD3<Float> { SIMD3((i == 0 ? -1 : 1) * (standHalf[pan] - 0.35), standTop[pan] + 0.9, shapes[pan].front + back) }

    /// A flat block of stone: its corners on the ground plane and its top.
    struct Slab { var x0: Float, x1: Float, z0: Float, z1: Float, top: Float }
    static let slabs: [Slab] = [
        Slab(x0: -22, x1: 22, z0: 70, z1: 100, top: lowerTop),                                                        // the landings and the basin's ground
        Slab(x0: -3.2, x1: 3.2, z0: 63, z1: 70, top: lowerTop), Slab(x0: -3.2, x1: -1, z0: 60, z1: 63, top: lowerTop), Slab(x0: 1, x1: 3.2, z0: 60, z1: 63, top: lowerTop),      // the lower point, a stair down its tip
        Slab(x0: -2, x1: 2, z0: 58, z1: 60, top: foot),
        Slab(x0: -2, x1: 2, z0: 33.6, z1: 35.2, top: foot),                                                           // the far foot, under the gate
        Slab(x0: -20, x1: -2, z0: 23, z1: 35.2, top: upperTop), Slab(x0: 2, x1: 20, z0: 23, z1: 35.2, top: upperTop), Slab(x0: -2, x1: 2, z0: 20.5, z1: 25, top: upperTop),
        Slab(x0: -9, x1: -2, z0: 14, z1: 23, top: upperTop), Slab(x0: 2, x1: 9, z0: 14, z1: 23, top: upperTop),       // the upper point, a stair down its tip
        Slab(x0: -2, x1: 2, z0: 12, z1: 14, top: foot),
    ]
    /// Stairs down a slot: from `z0` (the top, further south or north) at height `y0` to `z1` at `y1`.
    struct Stair { var half: Float, z0: Float, z1: Float, y0: Float, y1: Float }
    static let stairs: [Stair] = [Stair(half: 1, z0: 63, z1: 60, y0: lowerTop, y1: foot), Stair(half: 2, z0: 25, z1: 33.6, y0: upperTop, y1: foot), Stair(half: 2, z0: 20.5, z1: 14, y0: upperTop, y1: foot)]
    static func steps(_ s: Stair) -> [Slab] {
        let n = Int(((s.y0 - s.y1) / 0.18).rounded(.up)), run = (s.z1 - s.z0) / Float(n), rise = (s.y1 - s.y0) / Float(n)
        return (0..<n).map { k in let a = s.z0 + run * Float(k), b = a + run; return Slab(x0: -s.half, x1: s.half, z0: min(a, b), z1: max(a, b), top: s.y0 + rise * (Float(k) + 0.5)) }
    }

    /// F14.11: a stair's walls are walls to the body too, wherever they are too high to step up on: a row of round posts sunk in the stone, flush with its face (x, z, radius, top). A body that comes too near is eased inward and goes on.
    /// Without them it would come so close that `Player.step` takes the wall for ground too steep to climb and stops it dead, and the eye would look through the stone. Smaller posts at the end carry the face to the wall's corner, close enough together to leave no pocket.
    static let wallRounds: [SIMD4<Float>] = stairs.flatMap { st -> [SIMD4<Float>] in
        let dir: Float = st.z1 > st.z0 ? 1 : -1, foot = st.z1 > st.z0 ? 35.2 : st.z1          // (the gate's walls run on past the stair, over its stone foot)
        // The lower point's walls never reach the eye, and a road runs onto its foot close along their end: there the row starts almost a body's breadth in, so that nobody on the foot is held off it.
        let inset: Float = st.y0 < Player.eyeHeight ? Player.radius - 0.05 : 0
        let posts = ([0.12, 0.2, 0.3, 0.43] as [Float]).map { SIMD2(foot - dir * ($0 + inset), $0) } + (0..<40).map { SIMD2(foot - dir * (0.6 + inset + 0.3 * Float($0)), 0.6) }
        return posts.flatMap { q -> [SIMD4<Float>] in
            let feet = st.y1 + max(0, (st.z1 - q.x) * dir) * (st.y0 - st.y1) / abs(st.z1 - st.z0)
            return feet < st.y0 - Player.maxStep ? [-1, 1].map { SIMD4($0 * (st.half + q.y), q.x, q.y, st.y0 - 0.1) } : []
        }
    }

    /// No step down of more than this: nobody walks off a point's edge onto the salt.
    static let maxDrop: Float = 0.6
    /// Pages (plan appendix): the landing (one on each side), the lower point, the upper point, the hull.
    static func page(_ n: Int, side: PageAuthor) -> SIMD2<Float> {
        let s: Float = side == .oren ? 1 : -1
        switch n {
        case 16: return SIMD2(s * 12.4, 86.4)          // beside the flags, not on them
        case 17: return SIMD2(s * 2.2, 67)
        case 18: return SIMD2(s * 5, 18)
        default: return hull
        }
    }
}

extension Layout.Navigation {
    /// The corridors hold the whole of both pans: here it is the water that says where one can walk.
    static let twoLamps: NavNetwork = {
        let trails = [
            NavNetwork.Trail("Ilse's landing path", [SIMD2(-14, 92), SIMD2(-6, 82), SIMD2(-4.5, 75), SIMD2(0, 72)], halfWidth: trailHalfWidth),
            NavNetwork.Trail("Oren's landing path", [SIMD2(14, 92), SIMD2(6, 82), SIMD2(4.5, 75), SIMD2(0, 72)], halfWidth: trailHalfWidth),
        ]
        let plazas = [
            NavNetwork.Plaza(name: "the landings", center: SIMD2(0, 84), radius: 27), NavNetwork.Plaza(name: "the first pan", center: SIMD2(0, 50), radius: 26),
            NavNetwork.Plaza(name: "the upper point", center: SIMD2(0, 24), radius: 24), NavNetwork.Plaza(name: "the fog pan", center: SIMD2(0, -9), radius: 36),
        ]
        return NavNetwork(trails: trails, plazas: plazas, vantages: [], spawn: SIMD2(-14, 92), arrivals: [SIMD2(-14, 92), SIMD2(14, 92)])
    }()
    static let twoLampsLoose = twoLamps.widened(by: Guidance.looseWidth)
}
