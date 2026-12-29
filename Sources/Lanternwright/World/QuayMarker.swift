import Metal
import simd

/// F09.8 (#113): the unfinished quay's own lamp. A stone lantern at the north landing, dark while the quay is under the water: the player who walks down to the shore finds a quay that is not there and a lamp that is
/// not lit, touches it ("The quay is not raised"), and so learns that something else on the island has to raise it. The lamp comes on when the causeway is up. Touching it is also what "wakes" the stones (F12.7): it sets
/// `Game.quaySeenFlag` (see `Game.activate`).
enum QuayMarker {
    static let lampName = "quay_lamp", bodyName = "quay_lamp_body", interactableName = "quay_lamp"
    /// F12.7: the mooring post's lantern at the water's edge is what a player facing the sea takes for "the lamp", so it answers as the quay lamp does.
    static let postInteractableName = "quay_post"
    /// West of the first slab, on the landing's flat pad.
    static var position: SIMD3<Float> { Layout.causewayStart + SIMD3(-3.2, 0, 2.4) }
    static let lit: Float = 2.4
    /// Varrow's sea. Not `Player.sea`, which is whatever world was last ticked: the post must be built, and its box placed, the same every time.
    static let sea: Float = 0

    // A12 (Q140): the lamp is 22 to 25 m behind a player who has walked to the water's edge, and by day it reads as one more path lantern. What a player facing the sea does see is the quay's own line:
    // two rows of weathered timber piles driven into the shallows either side of where the causeway will run, tall at the shore and stepping down into the water until they are stumps, as if the work
    // stopped. One taller mooring post at the shore end carries an iron cage lantern (a different form from the path's stone lanterns). The piles flank the causeway (2.4 m off its axis; the slabs
    // are 3.7 m wide), so the raised causeway runs between them.
    static let pilesName = "quay_piles", postLampName = "quay_post_lamp"
    static let pileOffset: Float = 2.4, pilePitch: Float = 3.6, pileTops: [Float] = [2.7, 2.35, 2.0, 1.6, 1.2, 0.85, 0.55], mooringTop: Float = 3.3
    /// Where the waterline meets the causeway's axis, in metres from `causewayStart` (first point whose ground is under 0.3 m above the sea).
    static func shoreDistance(terrain: Terrain) -> Float {
        let plan = PuzzleProps.causewayPlan(terrain: terrain)
        var s: Float = 0
        while s < 80, terrain.sampleHeight(x: plan.start.x + plan.dir.x * s, z: plan.start.y + plan.dir.y * s) > QuayMarker.sea + 0.3 { s += 0.5 }
        return s
    }
    /// A pile's pose (driven to slightly different heights, leaning a little) and its height from foot to top.
    static func pileTransform(_ p: (pos: SIMD2<Float>, top: Float, pair: Int, mooring: Bool), ground g: Float) -> (tr: float4x4, height: Float) {
        let top = p.mooring ? mooringTop : p.top + (Island.noise.unit(Int32(p.pair * 2 + (p.pos.x > Layout.causewayStart.x ? 1 : 0)), 413) - 0.5) * 0.3          // driven to slightly different heights
        let lean = (Island.noise.unit(Int32(p.pair * 3 + (p.mooring ? 1 : 0)), 412) - 0.5) * 0.12
        let base = g - 0.5, h = QuayMarker.sea + top - base
        let tr = translation(SIMD3(p.pos.x, base, p.pos.y)) * rotationX(lean) * rotationZ(-lean * 0.7)
        return (tr, h)
    }
    /// The piles: position on the ground (terrain), the height of the top above the sea, and the pair's index. Pair 0 is the shore pair; its west pile is the mooring post.
    static func piles(terrain: Terrain) -> [(pos: SIMD2<Float>, top: Float, pair: Int, mooring: Bool)] {
        let plan = PuzzleProps.causewayPlan(terrain: terrain)
        let across = SIMD2(plan.dir.y, -plan.dir.x)
        let s0 = shoreDistance(terrain: terrain) + 1.5
        var out: [(pos: SIMD2<Float>, top: Float, pair: Int, mooring: Bool)] = []
        for (k, top) in pileTops.enumerated() {
            for side: Float in [-1, 1] {
                let jitter = (Island.noise.unit(Int32(k * 2 + (side > 0 ? 1 : 0)), 411) - 0.5) * 0.5          // a little off the line, as driven by hand
                let at = plan.start + plan.dir * (s0 + Float(k) * pilePitch + jitter) + across * (side * pileOffset)
                out.append((at, top, k, k == 0 && side < 0))
            }
        }
        return out
    }
    static func buildPiles(into scene: Scene, device: MTLDevice) {
        let timber = Surface(color: SIMD3(0.34, 0.27, 0.19), roughness: 0.9, material: .timber)          // sun-bleached, lighter than the dock's dark oak so it reads against water and sand
        let iron = Surface(color: SIMD3(0.05, 0.055, 0.07), roughness: 0.5, material: .iron)
        let glass = Surface(color: SIMD3(1.0, 0.82, 0.5), roughness: 0.3, material: .emissiveGlass)
        var m = MeshBuilder(), lamp = MeshBuilder()
        for p in piles(terrain: scene.terrain) {
            let g = scene.terrain.sampleHeight(x: p.pos.x, z: p.pos.y)
            let (tr, h) = pileTransform(p, ground: g)
            let base = g - 0.5
            m.cylinder(radiusTop: 0.15, radiusBottom: 0.2, height: h, segments: 8, smooth: true, surface: timber, transform: tr)
            if p.pair < 3 { m.cylinder(radiusTop: 0.17, radiusBottom: 0.17, height: 0.06, segments: 8, smooth: true, surface: iron, transform: tr * translation(SIMD3(0, h - 0.35, 0))) }   // an iron band on the three nearest pairs
            scene.colliders.addCylinder(center: p.pos, radius: 0.28, minY: g - 1, maxY: base + h)
            if p.mooring {                                                                    // an arm toward the land side (where a player comes from) and the hanging cage lantern
                let armY = h - 0.25
                m.box(size: SIMD3(0.09, 0.09, 0.8), surface: iron, transform: tr * translation(SIMD3(0, armY, 0.4)))
                let at = tr * translation(SIMD3(0, armY - 0.5, 0.78))
                m.box(size: SIMD3(0.3, 0.035, 0.3), surface: iron, transform: at * translation(SIMD3(0, -0.24, 0)))
                m.box(size: SIMD3(0.3, 0.035, 0.3), surface: iron, transform: at * translation(SIMD3(0, 0.24, 0)))
                m.cone(radius: 0.22, height: 0.14, segments: 6, smooth: false, surface: iron, transform: at * translation(SIMD3(0, 0.255, 0)))
                for sx: Float in [-1, 1] { for sz: Float in [-1, 1] { m.box(size: SIMD3(0.03, 0.48, 0.03), surface: iron, transform: at * translation(SIMD3(sx * 0.135, 0, sz * 0.135))) } }
                lamp.sphere(radius: glassRadius, segments: 16, surface: glass)          // (placed by `showPostLamp`)
            }
        }
        scene.add(pilesName, mesh: m.build(device: device, label: "quay piles"), uniforms: ObjectUniforms(model: matrix_identity_float4x4))
        scene.add(postLampName, mesh: lamp.build(device: device, label: "quay post lamp"), uniforms: ObjectUniforms(model: translation(postLanternPosition(terrain: scene.terrain)), tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(1.0, 0.72, 0.3, postLampGlow)))
    }
    /// The post lantern at rest: once the stones are awake it burns at the ember's mean (Game's lamp pulses around 0.9), a mooring light.
    static let postLampGlow: Float = 1.1
    /// F14.1 (#160, #162): until it is touched it is the brightest lamp on the island, brighter than any path lantern (`LanternChain.baseGlow` 8), and as large to the eye from the hill as from the shore: far off, its light is
    /// drawn `callSpread` of the distance across (a glare, where the true glass would be less than a pixel); from `glassRadius / callSpread` m in, it is the glass in its cage.
    static let callGlow: Float = 18, callSpread: Float = 0.013, glassRadius: Float = 0.11
    static func showPostLamp(_ scene: Scene, terrain: Terrain, eye: SIMD3<Float>, calling: Bool, time: Float) {
        let p = postLanternPosition(terrain: terrain), far = calling ? max(1, simd_length(eye - p) * callSpread / glassRadius) : 1
        scene.update(postLampName) { $0.uniforms.model = translation(p) * scaling(SIMD3(repeating: far)); $0.uniforms.emissive.w = calling ? callGlow * (0.92 + 0.08 * sin(time * 0.9)) : postLampGlow }
    }

    static func build(into scene: Scene, device: MTLDevice) {
        let p = SIMD3(position.x, scene.groundHeight(x: position.x, z: position.z), position.z)
        let (bodyProto, coreProto) = Props.stoneLantern()
        scene.add(bodyName, mesh: bodyProto.build(device: device, label: "quay lamp"), uniforms: ObjectUniforms(model: translation(p)))
        scene.add(lampName, mesh: coreProto.build(device: device, label: "quay lamp core"), uniforms: ObjectUniforms(model: translation(p), tint: SIMD4(1, 1, 1, 1), emissive: SIMD4(1.0, 0.72, 0.3, 0)))
        scene.colliders.addCylinder(center: SIMD2(p.x, p.z), radius: 0.35, minY: p.y - 1, maxY: p.y + 2.2)
        buildPiles(into: scene, device: device)
    }
    static func interactable(scene: Scene) -> Interactable {
        let p = SIMD3(position.x, scene.groundHeight(x: position.x, z: position.z), position.z)
        return Interactable(id: interactableName, min: p + SIMD3(-0.45, 0.1, -0.45), max: p + SIMD3(0.45, 2.0, 0.45), prompt: "The quay is not raised", reach: 3.4)
    }

    /// Where the post lantern hangs (as `buildPiles` places it, its slight lean aside).
    static func postLanternPosition(terrain: Terrain) -> SIMD3<Float> {
        let post = piles(terrain: terrain).first { $0.mooring }!
        let pose = pileTransform(post, ground: terrain.sampleHeight(x: post.pos.x, z: post.pos.y))
        let at = pose.tr * SIMD4(0, pose.height - 0.75, 0.78, 1)
        return SIMD3(at.x, at.y, at.z)
    }
    static func postInteractable(terrain: Terrain) -> Interactable {
        let p = postLanternPosition(terrain: terrain)
        return Interactable(id: postInteractableName, min: p - SIMD3(0.35, 0.35, 0.35), max: p + SIMD3(0.35, 0.4, 0.35), prompt: "A mooring lantern, and no quay", reach: 5.5)
    }
}
