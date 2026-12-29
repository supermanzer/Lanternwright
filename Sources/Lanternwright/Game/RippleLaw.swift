import Foundation
import simd

/// F13.1: the one law of the Two Lamps world (docs/plans/F13-finale-world.md section 2), with no world in it: where two sets of rings meet, they add. Lamps on one shaft dip together, so what the water does at a point depends
/// only on how much farther it is from one lamp than from the other. Everything that asks about the water (the gate, the salt, the bell, the endings, the drawing) asks here.
enum RippleLaw {
    /// Metres between crests and seconds between dips in the pans; the teaching basin is the same thing at 1 m and 1.5 s (F14.8: at 1 s its float twitched).
    static let ring: Float = 8, beat: Float = 3
    static let basinRing: Float = 1, basinBeat: Float = 1.5

    static func difference(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { simd_length(p - a) - simd_length(p - b) }
    /// 1 = a full leap, 0 = still.
    static func strength(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, ring: Float = RippleLaw.ring) -> Float { abs(cos(.pi * difference(p, a, b) / ring)) }
    /// One lamp alone: the same everywhere, so it never makes a still line.
    static let alone: Float = 0.5

    /// F14.9 (#172): how high the first pan's water stands over its rest, by the same law: it heaves up and falls back once a beat, as the square of how hard it moves, so that a full leap (1) towers over one lamp's rings (a quarter of it)
    /// and still water is flat. `onA`, `onB`: how much of each lamp's rings has come (0...1); `phase`: time in beats. `pan_heave` in Pan.swift is the same thing.
    static func heave(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, onA: Float, onB: Float, phase: Float) -> Float {
        let ta = 2 * Float.pi * (simd_length(p - a) / ring - phase), tb = 2 * Float.pi * (simd_length(p - b) / ring - phase)
        let s = 0.5 * SIMD2(onA * cos(ta) + onB * cos(tb), onA * sin(ta) + onB * sin(tb)), force = simd_length(s)
        return 0.5 * force * (force + s.x)
    }

    /// Metres from `p` to the nearest still line (where the distances differ by half a ring, or one and a half, ...): the difference's shortfall over its slope. `Render/Shaders/Pan.swift` draws by the same rule.
    static func stillDistance(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, ring: Float = RippleLaw.ring) -> Float {
        let f = difference(p, a, b), line = ((f / ring).rounded(.down) + 0.5) * ring
        guard abs(line) < simd_length(a - b) else { return .infinity }          // the difference is never more than the lamps are apart: there is no such line
        let slope = simd_length(simd_normalize(p - a) - simd_normalize(p - b))
        return abs(f - line) / max(slope, 1e-4)
    }
}

/// F14.8 (#171): how a thing is moved from one place to another without a jerk: it leaves with the speed and the push it already has and arrives with none, so a change of mind half way is as smooth as a start.
struct Glide: Equatable {
    private(set) var x: Float, v: Float = 0, a: Float = 0, to: Float
    private var c: [Float] = [], t: Float = 0, T: Float = 1
    init(_ at: Float) { x = at; to = at }
    mutating func go(to end: Float, seconds: Float) {
        guard end != to else { return }
        let d = end - x, c1 = v * seconds, c2 = a * seconds * seconds / 2
        c = [x, c1, c2, 10 * d - 6 * c1 - 3 * c2, -15 * d + 8 * c1 + 3 * c2, 6 * d - 3 * c1 - c2]; to = end; t = 0; T = seconds
    }
    mutating func step(_ dt: Float) {
        guard !c.isEmpty else { return }
        t += dt; let u = t / T
        guard u < 1 else { x = to; v = 0; a = 0; c = []; return }
        x = c[0] + u * (c[1] + u * (c[2] + u * (c[3] + u * (c[4] + u * c[5]))))
        v = (c[1] + u * (2 * c[2] + u * (3 * c[3] + u * (4 * c[4] + u * 5 * c[5])))) / T
        a = (2 * c[2] + u * (6 * c[3] + u * (12 * c[4] + u * 20 * c[5]))) / (T * T)
    }
}

/// Two lamps on their rails at the south shore of a pan: which notch each stands in, whether it is in the water, and how far the salt has knit. The pans differ only in their numbers.
struct LampPan: Equatable {
    struct Shape: Equatable {
        /// The lamps stand at x = -lampX and +lampX; notch 0 is at z = front and each notch is `notch` m farther back (south, +z).
        var lampX: Float, front: Float
        /// The pan's water, north of the lamps: |x| <= halfWidth, north <= z <= front.
        var north: Float, halfWidth: Float
    }
    static let notches = 5, notchStep: Float = 2
    /// Salt gathers and knits in about this long once the water is steady (the one thing here that is faster than nature: Q180), and a lamp slides one notch in this long.
    static let knitSeconds: Float = 8, slideSeconds: Float = 1.2
    /// A knitted road is walkable this far to either side of its still line.
    static let roadHalf: Float = 0.5

    let shape: Shape
    private(set) var notch: [Int]
    private(set) var down: [Bool]
    /// Where each lamp is on its rail (m back from the front): `notch` once it has arrived.
    private(set) var back: [Float]
    private var rail: [Glide]
    /// 0...1: how far the salt has gathered along the still lines.
    private(set) var knit: Float = 0

    init(shape: Shape, notch: [Int], down: [Bool] = [false, false]) {
        self.shape = shape; self.notch = notch; self.down = down
        back = notch.map { Float($0) * LampPan.notchStep }; rail = back.map { Glide($0) }
    }

    func lamp(_ i: Int) -> SIMD2<Float> { SIMD2(i == 0 ? -shape.lampX : shape.lampX, shape.front + back[i]) }
    var bothDown: Bool { down[0] && down[1] }
    var isSliding: Bool { (0..<2).contains { abs(back[$0] - Float(notch[$0]) * LampPan.notchStep) > 1e-3 } }
    var hasRoads: Bool { bothDown && !isSliding && knit >= 1 }

    /// How hard the water moves at `p`: 0 with both lamps lifted.
    func strength(_ p: SIMD2<Float>) -> Float {
        if bothDown { return RippleLaw.strength(p, lamp(0), lamp(1)) }
        return down[0] || down[1] ? RippleLaw.alone : 0
    }
    func inWater(_ p: SIMD2<Float>) -> Bool { abs(p.x) <= shape.halfWidth && p.y <= shape.front && p.y >= shape.north }
    /// Can a player stand on salt here?
    func onRoad(_ p: SIMD2<Float>) -> Bool { hasRoads && inWater(p) && RippleLaw.stillDistance(p, lamp(0), lamp(1)) <= LampPan.roadHalf }

    /// Where the still lines cross the pan at `z`, west to east (what a player sees as "where the road ends").
    func crossings(z: Float, within: Float? = nil) -> [Float] {
        let half = within ?? shape.halfWidth, n = 2000
        var out: [Float] = [], last: Float?
        for i in 0...n {
            let x = half * (2 * Float(i) / Float(n) - 1), band = (RippleLaw.difference(SIMD2(x, z), lamp(0), lamp(1)) / RippleLaw.ring - 0.5).rounded(.down)
            if let l = last, l != band { out.append(x) }
            last = band
        }
        return out
    }

    // MARK: The two things a player can do

    mutating func setDown(_ i: Int, _ on: Bool) { guard down[i] != on else { return }; down[i] = on; knit = 0 }
    /// `by` is notches back (south) if positive. False when the rail ends there.
    func canSlide(_ i: Int, by: Int) -> Bool { !isSliding && (0..<LampPan.notches).contains(notch[i] + by) }
    @discardableResult mutating func slide(_ i: Int, by: Int) -> Bool {
        guard canSlide(i, by: by) else { return false }
        notch[i] += by; knit = 0
        return true
    }
    mutating func step(_ dt: Float) {
        for i in 0..<2 { rail[i].go(to: Float(notch[i]) * LampPan.notchStep, seconds: LampPan.slideSeconds); rail[i].step(dt); back[i] = rail[i].x }
        knit = bothDown && !isSliding ? min(1, knit + dt / LampPan.knitSeconds) : 0
    }
    /// A loaded game finds the salt as it was: gathered.
    mutating func settle() { back = notch.map { Float($0) * LampPan.notchStep }; rail = back.map { Glide($0) }; knit = bothDown ? 1 : 0 }
}

/// Which way the story closes (plan section 7).
enum LampEnding: String, CaseIterable { case ilse, oren, both }

/// What the water has to do for each thing that waits on it.
enum LampRules {
    /// The gate's float lifts at a full leap: 2 m either side of one gives about 0.7, so there is no near miss.
    static let gateLift: Float = 0.95
    /// The bell's two marks, and how near the swing has to stand to one.
    static let lowMark: Float = 0.5, highMark: Float = 1, markTolerance: Float = 0.05
    static func mark(_ swing: Float) -> Float? { [lowMark, highMark].first { abs(swing - $0) <= markTolerance } }

    /// The ending the water stands at with the lantern in `route`'s cradle: that lamp must be in the water, and the bell on a mark. The other lamp alone is nobody's ending here.
    static func ending(route: PageAuthor, pan: LampPan, bell: SIMD2<Float>) -> LampEnding? {
        let own = route == .oren ? 1 : 0
        guard pan.down[own], !pan.isSliding, let m = mark(pan.strength(bell)) else { return nil }
        if pan.bothDown { return m == highMark ? .both : nil }
        return m == lowMark ? (route == .oren ? .oren : .ilse) : nil
    }
}
