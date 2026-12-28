import Foundation
import simd

/// The tuned look of the game (T1.18). Everything an art pass touches lives here so it can be adjusted in one place.
enum LookDefaults {
    static let sunElevation: Float = 8
    static let sunAzimuth: Float = 250
    static let exposure: Float = 1.15
    static let bloomStrength: Float = 0.06
    static let fogDensity: Float = 0.0016
    static let fogHeightFalloff: Float = 0.010
    static let waveStrength: Float = 1.0
    static let grassRadius: Float = 42
    static let godRayStrength: Float = 0.32
    static let aoStrength: Float = 0.9
    static let aoRadius: Float = 1.6
    static let grassCell: Float = 0.31
}

/// Command-line options. Parsed once in main.swift.
struct LaunchOptions {
    var screenshotPath: String?
    var viewName: String?
    var camera: Camera?
    var width = 1600
    var height = 900
    var frames = 3
    /// Eye adaptation is always on in the game; screenshots keep a fixed exposure (deterministic) unless this is set.
    var autoExposure = false
    /// Sun elevation / azimuth in degrees (azimuth measured clockwise from north).
    var sunElevation: Float = LookDefaults.sunElevation
    var sunAzimuth: Float = LookDefaults.sunAzimuth
    var selftest: String?
    var dumpLUTPath: String?
    var debugView: String?
    var dumpAudioPath: String?
    var showFPS = false
    var state: String?
    var world: WorldKind?
    var newGame = false
    var showFeedback = false
    var showFeedbackDir = false
    var dumpOverlayBase: String?
    var dumpShadersPath: String?
    var benchFrames: Int?
    var auditPropsOut: String?
    var auditProps = false
    var listPages = false
    var navOverlayPath: String?
    var navAudit = false
    var auditInteractables = false
    var auditInteractablesOut: String?
    var puzzleGraph = false
    var puzzleGraphOut: String?
    var freeRoam = false
    var navAuditOut: String?
    var parallax = false
    var taa = false
    var shimmer: Int?
    var shimmerLayers: Int?
    var banding = false
    var beamSignal = false
    var interiorOpen = false
    var tableau: PageAuthor?
    var ringDegrees: Float?
    var gatesOpen = false
    var renderScale: Float = 1
    var parallaxSea = false
    var clock: Float = 12
    var auditSlopes = false
    var approachTarget: String?
    var approachRange: (start: Float, min: Float, factor: Float)?
    var hardLOD = false
    var approachOut: String?

    static let usage = """
    Lanternwright: an exploration and puzzle game.

    Usage: Lanternwright [options]
      --screenshot <path.png>      Render headless to a PNG and exit (no window)
      --view <name>                Viewpoint: dock overview summit shore islet; ta-overview ta-quay ta-terraces ta-stacks ta-gallery ta-sluice ta-dome ta-chamber ta-prism ta-bays ta-bay1 ta-ledger ta-ledger-in ta-pipe0 ta-pipe2 ta-col0..3 ta-col1-gate..3 ta-columns ta-page10..15 ta-map (the Tide Archive); gw-arrival gw-overview gw-court gw-court-high gw-chimes gw-altar
      --camera x,y,z,yaw,pitch     Explicit camera (radians for yaw/pitch)
      --size WxH                   Output size for --screenshot (default 1600x900)
      --auto-exposure              Let screenshots adapt their exposure to the scene (default: fixed)
      --frames N                   Frames rendered before capture (default 3)
      --sun elevDeg,azimuthDeg     Sun position (default 8,250)
      --debug <name>               Debug view: depth, shadow, albedo, ambient, cascade, ao, noao
      --dump-audio <path.wav>      Render 24 s of the soundscape to a WAV (play with afplay) and exit
      --world <name>               World to render: varrow, glass (views named gw-* imply glass)
      --state <name>               World state: solved, mirrors, chimes, both, mirrorswrong, tide, tidewind, fork, forkoren (the lens room at the fork, F08.1)
      --dump-overlay <base>        Render crosshair/journal/end/intro overlays to <base>-*.png and exit
      --dump-shaders <path>        Write the whole Metal source (what the game compiles at launch) to <path> and exit, with no device or window (scripts/validate-shaders.sh)
      --approach <target|all> <out>  Continuous-detail measurement: walk toward a target, write a contact sheet and luma/high-frequency numbers
      --approach-range <start> <min> <factor>  with --approach: override the distances (e.g. 90 30 0.97 to walk through the tree LOD band)
      --hard-lod                   Debug: switch tree LODs instantly (the pre-R09 behaviour), for before/after measurements
      --parallax                   Walk 40 m north from (-39, 140) and report how far the rendered depth disagrees with a pinhole camera (F02 R2)
      --parallax-sea               Walk toward the sea and report how much the far water changes at the ocean disc's snap steps versus the others
      --shimmer-layers [N]         Shimmer attribution (G10.0.2): the same moving-world walk (wind on, clock advancing, TAA on) with each layer switched off in turn; ranked table
      --render-scale <0.4-1>       Draw the scene at this fraction of the output size and upscale with MetalFX's temporal scaler (G10.4.1); 1 = native (the TAA off/on columns of --shimmer are then identical: MetalFX runs either way)
      --tableau ilse|oren          Archive screenshots: show that version of the shadow-play tableau on its wall
      --ring <degrees>             Archive screenshots: the prism ring's angle (the three components turn with it; -90, -30 and 45 rest on the gates' marks)
      --gates-open                 Archive screenshots: the three sluice gates open
      --interior-open              Draw the lighthouse's window light shafts as if the door were open (screenshots; pair with LW_LIGHTHOUSE_OPEN=1)
      --beam-signal                The lighthouse beam as the signal pattern (S03.4a; as after the Glass Wood altar), for screenshots (use --clock and --state both)
      --banding                    Banding probe (G10.0.3): distinct 8-bit levels, largest step and longest run along smooth sky strips in the final image
      --layers-off <list>          Debug: switch off layers (grass,trees,water,glass,props,sky,shadows) for any view or tool
      --shimmer [N]                Measure the crawl of fine detail with TAA off and on against a supersampled reference (N frames, default 60)
      --taa                        Turn temporal anti-aliasing on for screenshots, benchmarks and tools (always on in the game; use --frames N to let it converge)
      --clock T                    Screenshot clock in seconds (default 12): the wind, the grass and the trees depend on it
      --list-pages                 Print where each of the nine journal pages stands (world, lectern foot, what makes it appear)
      --freeroam                   Ignore the navigation corridors (free roam), whatever the saved Guidance setting says (M10.7)
      --nav-audit [out.txt]        Check that every interactable, page and vantage is reachable and visible inside the navigation corridors; print the region numbers (M10.6)
      --nav-overlay <path.png>     Write a top-down map of each world's navigation corridors to <path>-varrow.png and <path>-glasswood.png (M10.3)
      --audit-interactables [out.txt]  F09.1: every interactable of every world: its prop, whether the reticle ray hits it from the corridor, PASS/FAIL
      --puzzle-graph [out.md]          P02.0: the puzzle graph of the live game, its metrics and rule breaks as markdown (a file with graph markers has its block replaced)
      --audit-props [out.md]       List every scene item with its materials and flag large props drawn flat (docs/PROPS.md)
      --controls-md                Print the README controls table, generated from App/Controls.swift
      --feedback                   Print all saved player feedback and exit
      --feedback-dir               Print the feedback folder and exit
      --no-foliage                 Debug: conifers without spray foliage (trunk and branches only; add --hide needles_ for no needle cards either)
      --no-grass                   Debug: draw no grass
      --hide <text>                Debug: draw no scene item whose name contains <text> (bisect what draws or shadows something)
      --new                        Start a new game, ignoring (and later overwriting) the save
      --fps                        Show frames per second in the window title
      --bench N                    Render N offscreen frames at --size and report GPU time
      --dump-lut <path.png>        Write the baked sky LUT (256x128) to a PNG and exit
      --selftest [name]            Run internal checks and exit
      --help                       Show this text
    """

    static func parse(_ args: [String]) -> LaunchOptions {
        var o = LaunchOptions()
        var i = 1
        func next() -> String {
            i += 1
            guard i < args.count else { fail("missing value for \(args[i - 1])") }
            return args[i]
        }
        while i < args.count {
            switch args[i] {
            case "--screenshot": o.screenshotPath = next()
            case "--view": o.viewName = next(); if o.viewName == "material-sheet" { Props.includeMaterialSheet = true }
            case "--camera":
                let v = next().split(separator: ",").compactMap { Float($0) }
                guard v.count == 5 else { fail("--camera expects x,y,z,yaw,pitch") }
                o.camera = Camera(position: SIMD3(v[0], v[1], v[2]), yaw: v[3], pitch: v[4])
            case "--size":
                let v = next().lowercased().split(separator: "x").compactMap { Int($0) }
                guard v.count == 2, v[0] > 0, v[1] > 0 else { fail("--size expects WxH") }
                (o.width, o.height) = (v[0], v[1])
            case "--frames":
                guard let n = Int(next()), n > 0 else { fail("--frames expects a positive integer") }
                o.frames = n
            case "--sun":
                let v = next().split(separator: ",").compactMap { Float($0) }
                guard v.count == 2 else { fail("--sun expects elevationDeg,azimuthDeg") }
                (o.sunElevation, o.sunAzimuth) = (v[0], v[1])
            case "--debug": o.debugView = next()
            case "--auto-exposure": o.autoExposure = true
            case "--dump-audio": o.dumpAudioPath = next()
            case "--state": o.state = next()
            case "--world":
                let w = next()
                guard let k = (w == "glass" ? WorldKind.glassWood : (w == "archive" ? WorldKind.tideArchive : (w == "lamps" ? WorldKind.twoLamps : WorldKind(rawValue: w)))) else { fail("--world expects varrow, glass, archive or lamps") }
                o.world = k
            case "--hide": Scene.hideNamed = next()
            case "--no-grass": Renderer.skipGrass = true
            case "--no-foliage": Trees.skipSprays = true
            case "--layers-off": guard let set = RenderLayer.parse(next()) else { fail("--layers-off expects a comma list of: \(RenderLayer.allCases.map(\.rawValue).joined(separator: ", "))") }; RenderLayer.off = set
            case "--render-scale": guard let v = Float(next()), v >= 0.4, v <= 1 else { fail("--render-scale expects a number from 0.4 to 1") }; o.renderScale = v
            case "--beam-signal": o.beamSignal = true
            case "--interior-open": o.interiorOpen = true
            case "--tableau": o.tableau = next() == "oren" ? .oren : .ilse
            case "--ring": guard let v = Float(next()) else { fail("--ring expects degrees") }; o.ringDegrees = v
            case "--gates-open": o.gatesOpen = true
            case "--banding": o.banding = true
            case "--shimmer-layers": if i + 1 < args.count, let n = Int(args[i + 1]) { o.shimmerLayers = n; _ = next() } else { o.shimmerLayers = 60 }
            case "--new": o.newGame = true
            case "--feedback": o.showFeedback = true
            case "--feedback-dir": o.showFeedbackDir = true
            case "--dump-overlay": o.dumpOverlayBase = next()
            case "--dump-shaders": o.dumpShadersPath = next()
            case "--audit-slopes": o.auditSlopes = true
            case "--list-pages": o.listPages = true
            case "--nav-overlay": o.navOverlayPath = next()
            case "--freeroam": o.freeRoam = true
            case "--audit-interactables": o.auditInteractables = true; if i + 1 < args.count, !args[i + 1].hasPrefix("--") { o.auditInteractablesOut = next() }
            case "--puzzle-graph": o.puzzleGraph = true; if i + 1 < args.count, !args[i + 1].hasPrefix("--") { o.puzzleGraphOut = next() }
            case "--nav-audit": o.navAudit = true; if i + 1 < args.count, !args[i + 1].hasPrefix("--") { o.navAuditOut = next() }
            case "--parallax": o.parallax = true
            case "--taa": o.taa = true
            case "--shimmer": if i + 1 < args.count, let n = Int(args[i + 1]) { o.shimmer = n; _ = next() } else { o.shimmer = 60 }
            case "--parallax-sea": o.parallaxSea = true
            case "--clock":
                guard let t = Float(next()) else { fail("--clock expects seconds") }
                o.clock = t
            case "--audit-props": o.auditProps = true; if i + 1 < args.count, !args[i + 1].hasPrefix("--") { o.auditPropsOut = next() }
            case "--approach": o.approachTarget = next(); o.approachOut = next()
            case "--approach-range": o.approachRange = (Float(next()) ?? 80, Float(next()) ?? 30, Float(next()) ?? 0.97)
            case "--hard-lod": o.hardLOD = true
            case "--controls-md": print(Controls.markdownTable()); exit(0)
            case "--fps": o.showFPS = true
            case "--bench":
                guard let n = Int(next()), n > 0 else { fail("--bench expects a positive integer") }
                o.benchFrames = n
            case "--dump-lut": o.dumpLUTPath = next()
            case "--selftest":
                if i + 1 < args.count, !args[i + 1].hasPrefix("--") { o.selftest = next() } else { o.selftest = "all" }
            case "--help", "-h":
                print(usage); exit(0)
            default:
                fail("unknown option \(args[i])")
            }
            i += 1
        }
        return o
    }

    private static func fail(_ msg: String) -> Never {
        FileHandle.standardError.write(Data("error: \(msg)\n\n\(usage)\n".utf8))
        exit(2)
    }
}

/// Named viewpoints used for screenshots and acceptance checks (see docs/TASKS.md §0).
/// Positions are placeholders until the terrain exists (T1.5); refine them in T1.18.
enum Viewpoints {
    /// `tree-close`: eye height, 4.5 m from a real conifer on the lower slope (the nearest site to the dock that is at least 25 m inland),
    /// looking at its crown. Needs the terrain, so it is not a fixed viewpoint.
    static func treeClose(terrain: Terrain) -> Camera {
        let sites = Island.treeSites(terrain: terrain).prefix(420).filter { terrain.sampleHeight(x: $0.x, z: $0.y) > 6 && terrain.sampleHeight(x: $0.x, z: $0.y) < 26 }
        let from = SIMD2(Layout.dockShore.x, Layout.dockShore.z)
        let tree = sites.filter { simd_length($0 - from) > 25 }.min { simd_length($0 - from) < simd_length($1 - from) } ?? SIMD2(Layout.tideStone.x, Layout.tideStone.z)
        let toward = simd_normalize(from - tree)                     // stand on the dock side of the tree so the light reaches the crown
        let cam = tree + toward * 5.5
        let g = terrain.sampleHeight(x: cam.x, z: cam.y)
        let d = SIMD2(tree.x - cam.x, tree.y - cam.y)
        let cam3 = Camera(position: SIMD3(cam.x, g + 1.7, cam.y), yaw: atan2(d.x, -d.y), pitch: 0.55)
        return cam3
    }

    /// `tree-base-up` / `tree-base-down` (+ `-2m`): the foot of the conifer on the steepest ground (at most about 35 degrees), seen from 0.5 m (or 2 m) clear
    /// of the trunk's surface, on the uphill or the downhill side, at knee height, looking at the trunk's base (F02 G1: no collar, no gap).
    static func treeBase(terrain t: Terrain, name: String) -> Camera? {
        guard name.hasPrefix("tree-base-") else { return nil }
        let up = name.hasPrefix("tree-base-up"), far = name.hasSuffix("-2m")
        let sites = Island.treeSites(terrain: t).prefix(420).filter { t.normal(x: $0.x, z: $0.y).y > 0.80 && t.sampleHeight(x: $0.x, z: $0.y) > 3 }
        guard let tree = sites.min(by: { t.normal(x: $0.x, z: $0.y).y < t.normal(x: $1.x, z: $1.y).y }) else { return nil }
        let n = t.normal(x: tree.x, z: tree.y)
        let down = simd_normalize(SIMD2(n.x, n.z) + SIMD2(1e-5, 0))               // the horizontal part of the normal points downhill
        let dist: Float = (far ? 2.0 : 0.5) + 0.5
        let cam = tree + down * (up ? -dist : dist)
        let eye = t.sampleHeight(x: cam.x, z: cam.y) + (far ? 0.9 : 0.45)
        let target = SIMD3(tree.x, t.sampleHeight(x: tree.x, z: tree.y) + 0.1, tree.y)
        let d = target - SIMD3(cam.x, eye, cam.y)
        return Camera(position: SIMD3(cam.x, eye, cam.y), yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    /// `pillar-close` / `pillar-far`: the islet's broken pillar, its stump and fallen drum, from the lens side at 0.9 m (or 3 m) from the break (F02 G2).
    static func pillarClose(terrain t: Terrain, far: Bool) -> Camera {
        let c = Layout.isletCenter
        let a = Float(3) / 5 * 2 * .pi + 0.3
        let out = SIMD3<Float>(cos(a), 0, sin(a)), side = SIMD3<Float>(-sin(a), 0, cos(a))
        let focus = c + out * 7.4 + SIMD3(0, 0.3, 0)
        let cam = focus + out * (far ? 2.6 : 0.6) - side * (far ? 3.0 : 1.9)
        let eye = SIMD3(cam.x, t.sampleHeight(x: cam.x, z: cam.z) + (far ? 1.5 : 0.9), cam.z)
        let d = focus - eye
        return Camera(position: eye, yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    /// Where a player comes to each page from (the side that is looked at first): the dock's seaward end, the stones' approach points, the summit, the Glass Wood's path.
    static func pageApproach(_ n: Int) -> SIMD3<Float> {
        switch n {
        case 1: let s = Layout.dockStrip(); return SIMD3(s.b.x, 0, s.b.y)
        case 2: return SIMD3(StoneID.tide.approachFrom.x, 0, StoneID.tide.approachFrom.z)
        case 3: return SIMD3(StoneID.wind.approachFrom.x, 0, StoneID.wind.approachFrom.z)
        case 4: return SIMD3(Layout.summitStone.x, 0, Layout.summitStone.z)
        case 9: let s = Layout.dockStrip(); return SIMD3(s.a.x, 0, s.a.y)           // S03.10: seen from the landward side, looking out along the boards toward the dock's end
        case 5: return GlassLayout.arrival
        case 6: return GlassLayout.path[min(3, GlassLayout.path.count - 1)]
        case 7: return GlassLayout.path[min(6, GlassLayout.path.count - 1)]
        default: return GlassLayout.path[min(max(GlassLayout.path.count - 2, 0), GlassLayout.path.count - 1)]
        }
    }

    /// `page-stand-N` / `page-far-N` / `page-close-N` / `page-back-N` (Varrow pages 1-4 and 9) and the same with a `gw-` prefix (Glass Wood pages 5-8): the dropped page seen from 3 m or
    /// 14 m on the side a player arrives from, from 0.7 m up and 0.5 m off looking down at it (`close`), and the same from the opposite side (`back`). F03 P1: could a player
    /// walking past miss it, and does it lie ON what it rests on?
    static func pageView(scene: Scene, name: String) -> Camera? {
        var n = name
        if n.hasPrefix("gw-") { n.removeFirst(3) }
        guard n.hasPrefix("page-stand-") || n.hasPrefix("page-far-") || n.hasPrefix("page-close-") || n.hasPrefix("page-back-"), let number = Int(n.split(separator: "-").last ?? "") else { return nil }
        let home = StoryPages.varrowIDs.contains(number)
        let pos = home ? PuzzleProps.pagePosition(number, scene: scene) : GlassPuzzleProps.pagePosition(number, scene: scene)
        let from = pageApproach(number)
        var out = SIMD2(from.x - pos.x, from.z - pos.z)
        out = simd_length(out) > 1e-3 ? simd_normalize(out) : SIMD2(0, 1)
        if n.hasPrefix("page-back-") { out = -out }
        let close = n.hasPrefix("page-close-") || n.hasPrefix("page-back-")
        let d: Float = close ? 0.55 : (n.hasPrefix("page-far-") ? 14 : 3)
        let cam = SIMD2(pos.x, pos.z) + out * d
        let eye = close ? SIMD3(cam.x, scene.groundHeight(x: cam.x, z: cam.y) + 0.75, cam.y) : SIMD3(cam.x, scene.groundHeight(x: cam.x, z: cam.y) + 1.7, cam.y)
        let v = pos - eye
        return Camera(position: eye, yaw: atan2(v.x, -v.z), pitch: asin(v.y / simd_length(v)))
    }

    /// A camera at `eye` aimed at `target`.
    static func lookFrom(_ eye: SIMD3<Float>, at target: SIMD3<Float>) -> Camera {
        let d = target - eye
        return Camera(position: eye, yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    /// The Glass Wood's pool (F02 G3, note #29): `gw-pool-user` is the user's own spot and view (4.7, -3.4, looking down at the waterline), `gw-pool` stands on the bank
    /// 4 m from the water looking across it, `gw-pool-shelf` stands in the shallows looking along the shore, `gw-pool-far` is the view from the path to the pool.
    static func poolView(terrain t: Terrain, name: String) -> Camera? {
        func ground(_ x: Float, _ z: Float) -> Float { t.sampleHeight(x: x, z: z) }
        let c = GlassTerrain.pool
        switch name {
        case "gw-pool-user": return Camera(position: SIMD3(4.7, ground(4.7, -3.4) + Player.eyeHeight, -3.4), yaw: -2.94, pitch: -1.09)
        case "gw-pool":
            let p = SIMD2(c.x, c.y) + SIMD2(0, -33)
            return Camera(position: SIMD3(p.x, ground(p.x, p.y) + Player.eyeHeight, p.y), yaw: .pi, pitch: -0.42)
        case "gw-pool-shelf":
            let p = SIMD2(c.x, c.y) + SIMD2(0, -26)
            return Camera(position: SIMD3(p.x, ground(p.x, p.y) + 1.4, p.y), yaw: -1.2, pitch: -0.35)
        case "gw-pool-far":
            let p = SIMD2(c.x, c.y) + SIMD2(-12, -70)
            return Camera(position: SIMD3(p.x, ground(p.x, p.y) + 3.0, p.y), yaw: 2.9, pitch: -0.12)
        default: return nil
        }
    }

    /// `tree-needle-05` (0.5 m), `-near` (1.5 m), `-2m`, `-mid` (3.5 m), `-5m` and `-far` (6 m): a conifer's lower crown seen from that far, at the height of its lowest whorl, looking at the foliage
    /// (F02 T66.13: the needle-level foliage and its dissolve into the stylised sprays).
    /// `tree-trunk-sun` / `tree-trunk-away`: a conifer's trunk seen from 0.5 m clear of its bark at chest height, from the side the sun is on and from the side it is not (F03 G3: solid, convex,
    /// furrowed bark; no light on the far side). The same tree as `tree-needle-*`.
    static func treeTrunk(terrain t: Terrain, name: String, sun: SIMD3<Float>) -> Camera? {
        guard name == "tree-trunk-sun" || name == "tree-trunk-away" else { return nil }
        let sites = Island.treeSites(terrain: t).prefix(420).filter { t.sampleHeight(x: $0.x, z: $0.y) > 6 && t.sampleHeight(x: $0.x, z: $0.y) < 26 && t.normal(x: $0.x, z: $0.y).y > 0.93 }
        let from = SIMD2(Layout.dockShore.x, Layout.dockShore.z)
        guard let tree = sites.filter({ simd_length($0 - from) > 25 }).min(by: { simd_length($0 - from) < simd_length($1 - from) }) else { return nil }
        var toSun = SIMD2(sun.x, sun.z); toSun = simd_length(toSun) > 1e-4 ? simd_normalize(toSun) : SIMD2(1, 0)
        let side: Float = name == "tree-trunk-sun" ? 1 : -1
        let cam2 = tree + toSun * side * 1.0
        let g = t.sampleHeight(x: cam2.x, z: cam2.y)
        let target = SIMD3(tree.x, t.sampleHeight(x: tree.x, z: tree.y) + 1.5, tree.y)
        let eye = SIMD3(cam2.x, g + 1.5, cam2.y)
        let d = target - eye
        return Camera(position: eye, yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    static func treeNeedle(terrain t: Terrain, name: String) -> Camera? {
        let dist: Float
        switch name { case "tree-needle-05": dist = 0.5; case "tree-needle-near": dist = 1.5; case "tree-needle-2m": dist = 2; case "tree-needle-mid": dist = 3.5; case "tree-needle-5m": dist = 5; case "tree-needle-far": dist = 6; default:
            // `tree-at-N`: N metres from the trunk (10, 13, 16, 20: through the needle dissolve, F02 T66.13)
            guard name.hasPrefix("tree-at-"), let n = Float(name.dropFirst(8)) else { return nil }
            dist = n - 2.2
        }
        let sites = Island.treeSites(terrain: t).prefix(420).filter { t.sampleHeight(x: $0.x, z: $0.y) > 6 && t.sampleHeight(x: $0.x, z: $0.y) < 26 && t.normal(x: $0.x, z: $0.y).y > 0.93 }
        let from = SIMD2(Layout.dockShore.x, Layout.dockShore.z)
        guard let tree = sites.filter({ simd_length($0 - from) > 25 }).min(by: { simd_length($0 - from) < simd_length($1 - from) }) else { return nil }
        let toward = simd_normalize(from - tree)
        let reach: Float = 2.2                                              // roughly the lowest whorl's reach: the camera stands this far PAST the foliage edge
        let cam = tree + toward * (reach + dist)
        let g = t.sampleHeight(x: cam.x, z: cam.y)
        let target = SIMD3(tree.x, t.sampleHeight(x: tree.x, z: tree.y) + 3.2, tree.y)
        let eye = SIMD3(cam.x, g + 3.0, cam.y)
        let d = target - eye
        return Camera(position: eye, yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    /// `page-close`: 0.8 m above the journal page by the tide stone, looking down at it (R06; F03: the dropped page).
    static func pageClose(scene: Scene) -> Camera {
        let p = PuzzleProps.pagePosition(2, scene: scene)
        return Camera(position: p + SIMD3(0.0, 0.8, 0.45), yaw: 0, pitch: -1.0)
    }

    /// `lantern-close`: 1.6 m from the stone lantern that stands on the steepest ground, at eye height, looking at its base (F01 W3.5).
    static func lanternClose(scene: Scene) -> Camera {
        let t = scene.terrain!
        let lanterns = scene.placed.filter { $0.kind == "lantern" }.map { p -> SIMD2<Float> in
            let n = Float(p.low.count); return SIMD2(p.low.map(\.x).reduce(0, +) / n, p.low.map(\.z).reduce(0, +) / n)
        }
        let c = lanterns.min { t.normal(x: $0.x, z: $0.y).y < t.normal(x: $1.x, z: $1.y).y } ?? SIMD2(0, 0)
        let down = simd_normalize(SIMD2(-t.normal(x: c.x, z: c.y).x, -t.normal(x: c.x, z: c.y).z) + SIMD2(1e-4, 0))       // the way the ground falls away
        let cam = c + down * 1.7
        let y = t.sampleHeight(x: cam.x, z: cam.y) + 1.1
        let target = SIMD3<Float>(c.x, t.sampleHeight(x: c.x, z: c.y) + 0.3, c.y)
        let d = target - SIMD3(cam.x, y, cam.y)
        return Camera(position: SIMD3(cam.x, y, cam.y), yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    /// `ground-grass`, `ground-sand`, `ground-edge` (the grass-sand interface), `ground-slope`, `ground-islet`, each optionally followed by `-1m` or `-5m`
    /// (default: eye 0.3 m above the ground looking down). F01 W0/W1: the user lies close to things, so the ground is judged at 0.3, 1 and 5 m.
    static func ground(_ name: String, terrain t: Terrain) -> Camera? {
        guard name.hasPrefix("ground-") else { return nil }
        var kind = String(name.dropFirst(7)), h: Float = 0.3, pitch: Float = -0.95
        if kind.hasSuffix("-1m") { kind = String(kind.dropLast(3)); h = 1.0; pitch = -0.62 }
        else if kind.hasSuffix("-5m") { kind = String(kind.dropLast(3)); h = 5.0; pitch = -0.30 }
        func find(near: SIMD2<Float>, radius: Float, _ ok: (Float, Float, Float, Float) -> Bool) -> SIMD2<Float> {
            var best = near, bestD = Float.infinity
            var x = near.x - radius
            while x <= near.x + radius {
                var z = near.y - radius
                while z <= near.y + radius {
                    let d = simd_length(SIMD2(x, z) - near)
                    if d < bestD, ok(x, z, t.sampleHeight(x: x, z: z), t.normal(x: x, z: z).y) { bestD = d; best = SIMD2(x, z) }
                    z += 2
                }
                x += 2
            }
            return best
        }
        let p: SIMD2<Float>
        switch kind {
        case "grass": p = find(near: SIMD2(20, 40), radius: 150) { x, z, y, ny in y > 8 && y < 30 && ny > 0.96 && t.pathDistance(x: x, z: z) > 10 && t.duffAt(x: x, z: z) < 0.01 }
        case "sand": p = find(near: SIMD2(Layout.dockShore.x - 25, Layout.dockShore.z - 12), radius: 80) { x, z, y, ny in y > 0.5 && y < 1.4 && ny > 0.985 && t.pathDistance(x: x, z: z) > 6 }
        case "edge": p = find(near: SIMD2(Layout.dockShore.x - 30, Layout.dockShore.z - 25), radius: 90) { x, z, y, ny in y > 2.2 && y < 2.5 && ny > 0.97 && t.pathDistance(x: x, z: z) > 6 }
        case "slope": p = find(near: SIMD2(-60, -10), radius: 200) { x, z, y, ny in y > 10 && ny > 0.55 && ny < 0.75 && t.pathDistance(x: x, z: z) > 6 }
        case "islet": p = SIMD2(Layout.isletCenter.x + 6, Layout.isletCenter.z + 4)
        default: return nil
        }
        let y = t.sampleHeight(x: p.x, z: p.y) + h
        return Camera(position: SIMD3(p.x, y, p.y), yaw: 0.6, pitch: pitch)
    }

    /// `rock-close`: 2.2 m from the biggest-looking rock nearest the dock path, at 1.2 m height (F01 W3.2).
    static func rockClose(scene: Scene) -> Camera {
        let t = scene.terrain!
        let from = SIMD2(Layout.dockShore.x, Layout.dockShore.z)
        let rocks = scene.placed.filter { $0.kind == "rock" }.map { p -> (c: SIMD2<Float>, w: Float) in
            let xs = p.low.map(\.x), zs = p.low.map(\.z)
            return (SIMD2((xs.min()! + xs.max()!) / 2, (zs.min()! + zs.max()!) / 2), (xs.max()! - xs.min()!) + (zs.max()! - zs.min()!))
        }.filter { $0.w > 1.2 }
        let r = rocks.min { simd_length($0.c - from) < simd_length($1.c - from) }?.c ?? from
        let away = simd_normalize(from - r + SIMD2(1e-3, 0))
        let cam = r + away * 3.2
        let y = t.sampleHeight(x: cam.x, z: cam.y) + 1.3
        let d = SIMD3(r.x, t.sampleHeight(x: r.x, z: r.y) + 0.5, r.y) - SIMD3(cam.x, y, cam.y)
        return Camera(position: SIMD3(cam.x, y, cam.y), yaw: atan2(d.x, -d.z), pitch: asin(d.y / simd_length(d)))
    }

    static func named(_ name: String) -> Camera? {
        switch name {
        case "dock":     return Camera(position: SIMD3(175, 2.5, 205), yaw: -0.75, pitch: 0.02)
        // P02.5: the first stretch of the lantern path from just inside the first lantern (the planted lit-lantern count: the 3rd and 6th of the first eight are unlit)
        case "lantern-count":
            let a = Layout.route[0], b = Layout.route[1], d = normalize(SIMD2(b.x - a.x, b.z - a.z))
            return Camera(position: SIMD3(a.x - d.x * 4, a.y + 2.2, a.z - d.y * 4), yaw: atan2(d.x, -d.y), pitch: -0.08)
        // Lighthouse close-ups (R03). The tower stands at Layout.lighthouse with its door on the +Z (south) side; ground y = 68.
        case "lh-plates3", "lh-plates8":    // A6: the plates from 3 m and 8 m out on the door's axis side (what a player sees walking up to the door)
            let c = TonePlates.world(1), out = simd_normalize(SIMD3(c.x - Layout.lighthouse.x, 0, c.z - Layout.lighthouse.z))
            return Self.lookFrom(c + out * (name == "lh-plates3" ? 3 : 8) + SIMD3(0, 0.3, 0), at: c)
        case "lh-plates":    // A5: the three door plates, from 1.5 m out
            let c = TonePlates.world(1), out = simd_normalize(SIMD3(c.x - Layout.lighthouse.x, 0, c.z - Layout.lighthouse.z))
            return Self.lookFrom(c + out * 1.5 + SIMD3(0, 0.05, 0), at: c)
        case "lh-door":  return Camera(position: SIMD3(-30, 70.75, -41.0), yaw: 0, pitch: 0.06)        // 2.8 m back from the door, on the approach: the arch, jambs, threshold and steps in frame (R06; the 0.8 m view showed only planks)
        case "lh-arch":  return Camera(position: SIMD3(-30, 69.7, -40.0), yaw: 0, pitch: 0.12)         // 3.8 m back: the whole arched doorway
        case "lh-base":  return Camera(position: SIMD3(-25.85, 69.4, -43.85), yaw: -0.38, pitch: 0.05)
        case "lh-mid":   return Camera(position: SIMD3(-30, 69.7, -32), yaw: 0, pitch: 0.55)
        case "lh-top":   return Camera(position: SIMD3(-12, 69.7, -20), yaw: -0.57, pitch: 0.65)
        case "lh-glass": return Camera(position: SIMD3(-24, 95.5, -42), yaw: -0.785, pitch: -0.07)
        // A resonance stone seen from 3 m, at the height of its glyph (R04-7).
        case "stone-close": return Camera(position: Layout.tideStone + SIMD3(1.2, 1.9, 3.2), yaw: -0.3, pitch: -0.12)
        case "material-sheet": return Camera(position: Props.sheetOrigin + SIMD3(10.5, 0.25, 12.5), yaw: 0, pitch: 0, fovY: 38 * .pi / 180)     // every material, a sphere and a slab (F01 W0)
        // The dock for F01 W2: 1 m above the planks looking down, low from the beach, and from the water under the deck.
        case "dock-close": return Camera(position: SIMD3(168.5, 1.9, 198.0), yaw: -0.74, pitch: -0.75)
        case "dock-plank": return Camera(position: SIMD3(167.2, 2.05, 196.4), yaw: -0.74, pitch: -1.15)          // 0.5 m over the planks, looking down (F02 G4: grain, edges, nails)
        case "dock-top": return Camera(position: SIMD3(166.5, 2.4, 195.5), yaw: -0.74, pitch: -1.0)          // looking straight down at the planks: no water in frame (F02 R1 shimmer)
        // R11: the mooring post at the seaward end, from the water side at 1.5 m, from above its cap, and the cleat beside it from the deck.
        case "dock-post": return Camera(position: SIMD3(166.8, 1.55, 198.5), yaw: 0.924, pitch: -0.15)
        case "dock-posttop": return Camera(position: SIMD3(168.42, 2.07, 197.31), yaw: -2.218, pitch: -0.95)
        case "dock-cleat": return Camera(position: SIMD3(168.66, 1.42, 197.13), yaw: -2.218, pitch: -0.75)
        case "dock-side":  return Camera(position: SIMD3(150, 1.0, 196), yaw: 1.08, pitch: 0.03)
        case "dock-under": return Camera(position: SIMD3(170.5, -0.1, 199.5), yaw: -0.74, pitch: 0.28)
        case "overview": return Camera(position: SIMD3(330, 150, 330), yaw: -0.76, pitch: -0.19)
        case "summit":   return Camera(position: SIMD3(-30, 70, -32), yaw: .pi, pitch: -0.05)
        case "shore":    return Camera(position: SIMD3(150, 3.2, 172), yaw: -1.95, pitch: 0.03)
        case "islet":    return Camera(position: SIMD3(-35, 3.5, -222), yaw: 0.0, pitch: 0.0)
        // S04.1: the Tide Archive's six vantage points (and an overview from the sea). `lookFrom(eye, at:)` aims at a point.
        // F13: the Two Lamps, as a player stands there (the `-oren` views are the mirror side).
        case let s where s.hasPrefix("tl-"): return TwoLamps.view(s)
        case "ta-overview": return Self.lookFrom(SIMD3(60, 42, 300), at: SIMD3(0, 6, -20))
        case "ta-quay":     return Self.lookFrom(ArchiveLayout.lampEnd + SIMD3(5, Player.eyeHeight, 8), at: ArchiveLayout.landing + SIMD3(0, 2.5, 0))
        case "ta-terraces": return Self.lookFrom(ArchiveLayout.landing + SIMD3(26, 3.2, 26), at: ArchiveLayout.stacks + SIMD3(0, 4, 0))
        // S05.1: Ilse's site at walking distance: the shelf bays from the route, one bay and its bell close, the ledger room's door from the route and its desk from inside, a sluice room's pipe.
        case "stone-tide", "stone-wind", "stone-summit":          // F11 A2: each Varrow stone and its spur as seen coming along the path
            let k = ["stone-tide", "stone-wind", "stone-summit"].firstIndex(of: name)!
            let corner = [Layout.tideWaypoint, Layout.windWaypoint, Layout.summitWaypoint][k], stone = StoneID.allCases[k].position
            let back = simd_normalize(Layout.stoneApproach(k) - corner)
            return Self.lookFrom(corner + back * 10 + SIMD3(0, k == 0 ? 3.6 : 7.0, 0), at: (corner + stone) * 0.5 + SIMD3(0, 0.3, 0))
        case "ta-col0", "ta-col1", "ta-col2", "ta-col3":          // P03: each column as the player meets it, from the north, the gate beyond
            let i = Int(name.suffix(1))!, c = ArchiveLayout.column(i)
            let at = i == 0 ? c + SIMD3(0, 1.7, 0) : c + (ArchiveLayout.sluices[i - 1] + SIMD3(0, 3.0, 0) - c) * 0.3
            let side: Float = i == 0 ? -1.4 : (ArchiveLayout.sluices[i - 1].x > c.x ? 2.4 : -2.4)          // on the gate's side of the column, so the column does not hide the gate
            return Self.lookFrom(c + SIMD3(side, 2.3, -4.4), at: at)
        case "ta-col1-gate", "ta-col2-gate", "ta-col3-gate":      // the carving and its light, from between the column and the gate
            let i = Int(String(name.dropFirst(6).prefix(1)))!
            return Self.lookFrom(ArchiveLayout.sluices[i - 1] + SIMD3(1.2, 4.4, -7.0), at: ArchiveLayout.sluices[i - 1] + SIMD3(0, 4.3, 0))
        case "ta-columns":  return Self.lookFrom(ArchiveLayout.landing + SIMD3(5, 8, -12), at: ArchiveLayout.column(3) + SIMD3(0, 0.5, -3))
        case "ta-bays":     return Self.lookFrom(ArchiveLayout.bay(2) + SIMD3(7.0, 1.7 + 0.3, 1.2), at: ArchiveLayout.bay(2) + SIMD3(0, 2.7, -0.4))
        case "ta-bay1":     return Self.lookFrom(ArchiveLayout.bay(1) + SIMD3(3.4, 1.7 + 0.3, 0.6), at: ArchiveLayout.bay(1) + SIMD3(0, 2.6, -0.5))
        case "ta-ledger":   return Self.lookFrom(ArchiveLayout.ledgerDoor + SIMD3(-1.5, 1.7, 6.5), at: ArchiveLayout.ledgerDoor + SIMD3(0, 1.4, 0))
        case "ta-ledger-in": return Self.lookFrom(ArchiveLayout.ledgerRoom + SIMD3(0.2, 1.7, 2.5), at: ArchiveLayout.ledgerRoom + SIMD3(0, 1.6, -1.75))
        case "ta-ledger-cock": return Self.lookFrom(ArchiveLayout.ledgerRoom + SIMD3(-0.6, 1.7, 0.9), at: ArchiveLayout.ledgerRoom + SIMD3(-2.2, 1.1, -1.2))
        case "ta-gallery-out": return Self.lookFrom(SIMD3(TideSpots.galleryDoor.x - 6, 0, TideSpots.galleryDoor.y) * SIMD3(1, 0, 1) + SIMD3(0, ArchiveLayout.groundY(TideSpots.galleryDoor.x - 6, TideSpots.galleryDoor.y) + 1.7, 0), at: ArchiveLayout.ledgerDoor + SIMD3(0, 1.5, 0))
        case "ta-ledger-out": return Self.lookFrom(ArchiveLayout.ledgerDoor + SIMD3(5, 1.8, 4), at: ArchiveLayout.dome + SIMD3(0, 10, 0))
        case "ta-dome-door": return Self.lookFrom(ArchiveLayout.dome + SIMD3(-3.5, 1.7, 19), at: ArchiveLayout.dome + SIMD3(0, 3.0, 9))
        case "ta-dome-in":  return Self.lookFrom(ArchiveLayout.dome + SIMD3(0.0, 1.75, 7.0), at: ArchiveLayout.dome + SIMD3(0.4, 1.9, 0))
        case "ta-dome-board": return Self.lookFrom(ArchiveLayout.dome + SIMD3(2.6, 1.75, -3.0), at: ArchiveLayout.dome + SIMD3(6.3, 2.0, -4.9))
        case "ta-dome-crown": return Self.lookFrom(ArchiveLayout.dome + SIMD3(0.5, 1.75, 4.0), at: ArchiveLayout.dome + SIMD3(0, 9, 0))
        case "ta-dome-up":  return Self.lookFrom(ArchiveLayout.dome + SIMD3(-9, 1.75, 34), at: ArchiveLayout.dome + SIMD3(0, 10, 4))
        case "ta-pipe0":    return Self.lookFrom(BellPipes.holdPoint(0) + SIMD3(2.0, 0.1, 3.4), at: BellPipes.holdPoint(0))
        case "ta-pipe2":    return Self.lookFrom(BellPipes.holdPoint(2) + SIMD3(2.0, 0.1, 3.4), at: BellPipes.holdPoint(2))
        // S05.2: Oren's site at walking distance: the orrery from the route side, its collar close, the dome's three windows from the orrery, the prism chamber's components; and the dormant views from the quays.
        case "ta-orrery":   return Self.lookFrom(ArchiveLayout.orrery + SIMD3(-3.6, 1.7, 2.6), at: ArchiveLayout.orrery + SIMD3(0, 1.3, 0))
        case "ta-orrery-top": return Self.lookFrom(ArchiveLayout.orrery + SIMD3(-1.5, 1.7, 1.7), at: ArchiveLayout.orrery + SIMD3(0, 1.2, 0))
        case "ta-collar":   return Self.lookFrom(ArchiveLayout.orrery + SIMD3(-1.0, 1.55, 1.3), at: Orrery.collarPoint + SIMD3(0.1, 0, 0))
        case "ta-windows":  return Self.lookFrom(ArchiveLayout.orrery + SIMD3(-1.5, 1.7, 2.0), at: ArchiveLayout.dome + SIMD3(0, 4.0, ArchiveLayout.domeDrum))
        case "ta-prism-inputs": return Self.lookFrom(ArchiveProps.prismPosition + SIMD3(-1.6, 0.4, 5.6), at: ArchiveProps.prismPosition + SIMD3(1.8, 0, 0))
        // S05.4 (start): what each route sees of the other's site from its own quay: from the east (Oren's) quay the stacks, from the west (Ilse's) quay the dome and orrery, both at eye height on the quay.
        case "ta-vantage0", "ta-vantage0-zoom", "ta-vantage1", "ta-vantage1-zoom":     // A5: what each station looks at, as the player sees it (the -zoom views at full LookCloser)
            let k = name.hasPrefix("ta-vantage0") ? 0 : 1
            var cam = Self.lookFrom(Vantage.eye(k), at: ArchiveLayout.vantageAim[k])
            if name.hasSuffix("-zoom") { cam.fovY = LookCloser.fov(zoom: 1) }
            return cam
        case "ta-quay-stacks": return Self.lookFrom(ArchiveLayout.openEnd + SIMD3(-4, Player.eyeHeight, -6), at: ArchiveLayout.bellMast + SIMD3(0, 8, 0))
        case "ta-quay-dome":   return Self.lookFrom(ArchiveLayout.lampEnd + SIMD3(4, Player.eyeHeight, -6), at: ArchiveLayout.dome + SIMD3(8, 6, 0))
        case "ta-stacks":   return Self.lookFrom(ArchiveLayout.stacks + SIMD3(-3.0, 1.7, 7.5), at: ArchiveLayout.stacks + SIMD3(-9.5, 1.2, -3.0))
        case "ta-gallery":  return Self.lookFrom(ArchiveLayout.greatLedger + SIMD3(-27, 17, 9), at: ArchiveLayout.greatLedger + SIMD3(0, -1, 0))
        // A6: the tide gauges from the quay (far) and from the plaza's edge (near), and a sluice room's answer line and lamp.
        case "ta-marks0", "ta-marks1", "ta-marks0-far", "ta-marks1-far":
            let site = name.hasPrefix("ta-marks0") ? 0 : 1, f = TideMarks.foot(site, terrain: Terrain(spec: .tideArchive)), far = name.hasSuffix("-far")
            let from = SIMD3(f.x + (site == 0 ? 3 : -3), 0, far ? TideMarks.quay(site).z + 2 : f.z - 14)
            return Self.lookFrom(SIMD3(from.x, Player.eyeHeight + ArchiveLayout.groundY(from.x, from.z), from.z), at: SIMD3(f.x, 0.4, f.z))
        // A8: the arrival frame as the player gets it: standing on the quay at the route's entry pose (position and yaw from `Game.routeEntry`), level gaze.
        case "ta-arrive0", "ta-arrive1":
            let e = Game.routeEntry(name.hasSuffix("0") ? .ilse : .oren, in: .tideArchive)
            return Camera(position: e.position + SIMD3(0, Player.eyeHeight, 0), yaw: e.yaw, pitch: 0)
        case "ta-sluice-line2", "ta-sluice-line0":
            let k = name.hasSuffix("0") ? 0 : 2, c = ArchiveLayout.sluices[k]
            return Self.lookFrom(c + SIMD3(2.0, 1.5, 7.0), at: c + SIMD3(-0.9, 0.6, 1.0))
        case "ta-lamp2", "ta-lamp2-far":
            let p = WadeLamps.position(2, terrain: Terrain(spec: .tideArchive)), far = name.hasSuffix("-far")
            let e = far ? ArchiveLayout.landing + SIMD3(0, Player.eyeHeight, 0) : p + SIMD3(2.5, 1.7, -5.0)
            return Self.lookFrom(e, at: p + SIMD3(0, 2.4, 0))
        case "ta-sluice":   return Self.lookFrom(ArchiveLayout.sluices[0] + SIMD3(0, 6.5, 17), at: ArchiveLayout.sluices[0] + SIMD3(0, 0.8, 0))
        case "ta-dome":     return Self.lookFrom(ArchiveLayout.upperLamp + SIMD3(30, 3.0, 24), at: ArchiveLayout.dome + SIMD3(0, 5, 0))
        case "ta-prism":    return Self.lookFrom(ArchiveProps.prismPosition + SIMD3(1.0, 0.2, 5.4), at: ArchiveProps.prismPosition + SIMD3(0.3, 0, 0))
        case "ta-mark0", "ta-mark1", "ta-mark2":          // F10.3: the prism chamber's mark k seen from inside, for the charge meter frames
            let k = Int(name.dropFirst(7)) ?? 0, a = ArchiveProps.markAngle(k), d = SIMD3<Float>(cos(a), 0, sin(a))
            return Self.lookFrom(ArchiveProps.prismPosition + d * 3.2, at: ArchiveProps.prismPosition + d * 6.4)
        case "lh-receiver":          // F10.3: the lens room's receiver plate from a metre away (use with LW_LIGHTHOUSE_OPEN=1)
            let a = LensPortalProps.receiverAngle, y = Layout.lighthouse.y + LensPortalProps.ringY
            return Self.lookFrom(SIMD3(Layout.lighthouse.x + cos(a) * 0.9, y, Layout.lighthouse.z + sin(a) * 0.9), at: SIMD3(Layout.lighthouse.x + cos(a) * 1.92, y, Layout.lighthouse.z + sin(a) * 1.92))
        case "ta-tableau":  return Self.lookFrom(ArchiveLayout.tableauWall + SIMD3(0, 3.2, 12), at: ArchiveLayout.tableauWall + SIMD3(0, 1.7, 0))
        case "ta-pages":    return Self.lookFrom(ArchiveLayout.pageSpots[1] + SIMD3(0.4, 2.6, 2.2), at: ArchiveLayout.pageSpots[1])
        case "ta-page10", "ta-page11", "ta-page12", "ta-page13", "ta-page14", "ta-page15":          // F12.15: each sheet where it lies (15 is under the gallery's water until `--hide ti_gallery_water`)
            var p = ArchiveLayout.pageSpots[Int(name.suffix(2))! - 10]
            p.y = name == "ta-page15" ? ArchiveStory.galleryPaving : Terrain(spec: .tideArchive).sampleHeight(x: p.x, z: p.z)          // the sheet's own height: a spot's y can be metres off on a riser
            return Self.lookFrom(p + SIMD3(0.3, 1.3, 1.0), at: p)
        case "ta-map":      return Self.lookFrom(ArchiveLayout.chainMap + SIMD3(0, 1.9, 2.4), at: ArchiveLayout.chainMap + SIMD3(0, 1.05, 0))
        case "ta-chamber":  return Self.lookFrom(ArchiveLayout.prismChamber + SIMD3(0, Player.eyeHeight, 16), at: ArchiveLayout.prismChamber + SIMD3(0, 2.0, 0))
        case "gw-arrival":  return Camera(position: GlassLayout.arrival + SIMD3(0, Player.eyeHeight, 4), yaw: 0, pitch: 0.06)
        case "gw-overview": return Camera(position: SIMD3(0, 70, 330), yaw: 0, pitch: -0.2)
        case "gw-court":    return Camera(position: GlassLayout.mirrorCourt + SIMD3(26, 3.0, 30), yaw: -0.8, pitch: -0.05)
        case "gw-crystals-live":          // A10: the three receiving crystals where B's court puts them (MirrorCourt.receivers), seen from the court's open side
            let c = (0..<ReceiverGlow.count).map { ReceiverGlow.position($0) }.reduce(SIMD3<Float>(0, 0, 0), +) / Float(ReceiverGlow.count)
            return Self.lookFrom(c + SIMD3(0, 9, -14), at: c + SIMD3(0, 0.5, 0))
        case "gw-crystal1-near", "gw-crystal0-near", "gw-crystal2-near":          // A10: one crystal at walking distance (4 m)
            let k = Int(name.dropFirst(10).prefix(1)) ?? 0, p = ReceiverGlow.position(k)
            return Self.lookFrom(p + SIMD3(2.5, 1.6, -3.5), at: p + SIMD3(0, 1.6, 0))
        case "gw-crystals": return Camera(position: GlassLayout.mirrorCourt + SIMD3(2, 3.2, 17), yaw: 1.1, pitch: -0.12)        // F10 A2: the three receiving crystals along the court's east side
        case "gw-crystal0": return Camera(position: ReceiverGlow.position(0) + SIMD3(-4.5, 2.2, -4.5), yaw: 2.356, pitch: -0.12)         // one crystal from 6 m
        case "gw-court-high": return Camera(position: GlassLayout.mirrorCourt + SIMD3(0, 22, 20), yaw: 0.0, pitch: -1.05)
        case "gw-mirrors":  return Camera(position: GlassPuzzleProps.mirrorPosition(1) + SIMD3(4.0, 1.4, 4.5), yaw: -0.727, pitch: -0.04)   // a mirror stand from 6 m (R06)
        case "gw-chimes":   return Camera(position: GlassLayout.chimeRing + SIMD3(-22, 3.0, -24), yaw: 2.4, pitch: -0.02)
        case "gw-altar":    return Camera(position: GlassLayout.altar + SIMD3(0, 3.0, 28), yaw: 0, pitch: 0.05)
        default:         return nil
        }
    }
}
