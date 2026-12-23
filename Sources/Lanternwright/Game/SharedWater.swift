import Foundation

/// F12.11/F12.12: the Archive's law as a value: "still water keeps its level; joined water shares it". A VESSEL (no pipe to the sea) stands beside a few SOURCE columns, all of one width. Each source has one two-way
/// cock: it joins its column either to the column's own supply (the sea, or a gate's held water) or to the vessel, never to both, so the vessel only ever meets water that was shut in a column first.
/// No scene, no clock and no flags in here: the Ledger Lift, the Chain Lamp and the tests that count their solutions all run this one model.
struct SharedWater: Equatable {
    /// How fast water runs (levels per second): the longest pour is over in a second and a half.
    static let flowRate: Float = 0.6
    static let stillWithin: Float = 0.005
    let sources: Int
    /// The level each body is bound for, and where it stands now; the vessel is the last.
    private(set) var level: [Float]
    private(set) var shown: [Float]
    /// Source i is joined to the vessel (false: to its supply).
    var joined: [Bool]

    init(sources: Int) {
        self.sources = sources
        level = [Float](repeating: 0, count: sources + 1); shown = level; joined = [Bool](repeating: false, count: sources)
    }
    var vessel: Float { shown[sources] }
    /// The vessel and everything joined to it have stopped moving.
    var isStill: Bool { group.allSatisfy { abs(level[$0] - shown[$0]) < Self.stillWithin } }
    /// Every column has stopped (one that follows a supply counts as stopped once it is with it). A cock turns only then: water cut off half way would make the answer a matter of timing, not of levels.
    var canTurn: Bool { zip(level, shown).allSatisfy { abs($0 - $1) < Self.stillWithin } }
    private var group: [Int] { (0..<sources).filter { joined[$0] } + [sources] }

    /// The water of a save, or a fresh start: sources at their supplies, the vessel dry.
    mutating func load(_ held: [Float], supply: (Int) -> Float) {
        level = held.count == sources + 1 ? held.map { min(max($0, 0), 1) } : [Float](repeating: 0, count: sources + 1)
        for i in 0..<sources where !joined[i] { level[i] = supply(i) }
        shareOut(); shown = level
    }
    /// Turn source i's cock to its other side.
    mutating func turn(_ i: Int, supply: (Int) -> Float) {
        // The last few millimetres of a pour are run out first: kept as a shortfall, they would add up over quick turns, and timing would count.
        for k in level.indices { if abs(level[k] - shown[k]) < Self.stillWithin { shown[k] = level[k] } else { level[k] = shown[k] } }
        joined[i].toggle()
        step(dt: 0, supply: supply)
    }
    mutating func step(dt: Float, supply: (Int) -> Float) {
        for i in 0..<sources where !joined[i] { level[i] = supply(i); shown[i] += min(max(level[i] - shown[i], -Self.flowRate * dt), Self.flowRate * dt) }
        shareOut()
        // The joined bodies all arrive together, so what one loses the others gain at every moment (equal widths: the sum of the levels is the water).
        let g = group, far = g.map { abs(level[$0] - shown[$0]) }.max() ?? 0
        guard far > 0 else { return }
        let f = min(1, Self.flowRate * dt / far)
        for i in g { shown[i] += (level[i] - shown[i]) * f }
    }
    private mutating func shareOut() {
        let g = group
        let mean = g.reduce(Float(0)) { $0 + level[$1] } / Float(g.count)
        for i in g { level[i] = mean }
    }
}
