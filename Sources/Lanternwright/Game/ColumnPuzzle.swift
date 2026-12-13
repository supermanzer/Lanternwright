import Foundation
import simd

/// F11 B6 (P03 section 3; #129, #130, #131, #132, #141): the Tide Archive's one law, "still water keeps its level; joined water shares it". Builder A made the columns (`World/WaterColumns.swift`); this file is the rules.
///  - A column whose **sea valve** is open (columns 0...2) stands at the tide's level; shut it and the water stays where it was. Column 3 has no sea pipe and starts dry.
///  - **Link valves** join column 1 or 2 to column 3. Joined columns are one water: if any of them is open to the sea they all follow it, otherwise they hold the mean of what they held.
///  - A gate (columns 1...3) unlatches when its column is **still** (not following the sea) with its water within `WaterColumns.tolerance` of the carved line. Gates latch: nothing ever resets and every valve turns both ways.
/// No order, no timer, no tool, no route: both siblings solve it the same way (A's columns carry both readouts, the note and the light). The gates, the drain and the gallery are `TideArchivePuzzle`'s.
final class ColumnPuzzle: WorldPuzzle {
    /// Off for the tests of the retired devices (fork, pipes, orrery, ring): the old Archive is then built and played as before.
    nonisolated(unsafe) static var enabled = true
    // Written out one by one: in a release build, two `.map` closures declared on one `static let` line gave the second constant the first one's strings.
    static let seaNames: [String] = ["ti_valve_sea_0", "ti_valve_sea_1", "ti_valve_sea_2"]
    static let linkNames: [String] = ["ti_valve_link_0", "ti_valve_link_1"]
    static let seaFlags: [String] = ["ti_shut_0", "ti_shut_1", "ti_shut_2"]
    static let linkFlags: [String] = ["ti_link_0", "ti_link_1"]
    /// How fast the water shown moves to the level it should stand at (levels per second): quick enough to answer a valve within a second or two, slow enough to be seen. The tide itself never moves faster than 0.035.
    static let flowRate: Float = 0.35

    var world: WorldKind { .tideArchive }
    private let state: PuzzleState
    private let emit: (GameEvent) -> Void
    private let scene: () -> Scene?
    private let tide: TideArchivePuzzle
    private let sea: () -> Float
    private let clock: () -> Float
    /// The level each column's water is bound for, and the level it stands at now (what is seen, heard and judged).
    private(set) var level: [Float] = [0, 0, 0, 0]
    private(set) var shown: [Float] = [0, 0, 0, 0]
    private var last: Float?
    /// Seconds each column has stood still on its gate's line.
    private var onLine: [Float] = [0, 0, 0, 0]
    /// How long water must stand on a gate's line before the gate answers: long enough that valves turned at random do not open one in passing.
    static let settleSeconds: Float = 1.5

    init(state: PuzzleState, emit: @escaping (GameEvent) -> Void, scene: @escaping () -> Scene?, tide: TideArchivePuzzle, sea: @escaping () -> Float, clock: @escaping () -> Float) {
        self.state = state; self.emit = emit; self.scene = scene; self.tide = tide; self.sea = sea; self.clock = clock
    }

    // MARK: State
    func isShut(_ i: Int) -> Bool { i < 3 && state.has(Self.seaFlags[i]) }
    func isLinked(_ k: Int) -> Bool { state.has(Self.linkFlags[k]) }
    /// The columns that are one water with column i now.
    func joined(with i: Int) -> [Int] {
        var group: Set<Int> = []
        if isLinked(0) && (i == 1 || i == 3) { group.formUnion([1, 3]) }
        if isLinked(1) && (i == 2 || i == 3) { group.formUnion([2, 3]) }
        if !group.isEmpty && group.contains(3) {                      // through column 3 the two links make one water
            if isLinked(0) { group.formUnion([1, 3]) }
            if isLinked(1) { group.formUnion([2, 3]) }
        }
        return group.isEmpty ? [i] : group.sorted()
    }
    func followsSea(_ i: Int) -> Bool { joined(with: i).contains { $0 < 3 && !isShut($0) } }
    var isStill: Bool { zip(level, shown).allSatisfy { abs($0 - $1) < 0.005 } }

    // MARK: WorldPuzzle
    var persistentFlags: [String] { Self.seaFlags + Self.linkFlags }
    func restore(from flags: Set<String>) {
        for f in persistentFlags { state.set(f, flags.contains(f)) }
        load([])
    }
    /// The held water from a save (empty: fresh: the open columns at the tide, column 3 dry).
    func load(_ held: [Float]) {
        level = held.count == 4 ? held : [0, 0, 0, 0]
        for i in 0..<3 where followsSea(i) { level[i] = sea() }
        if followsSea(3) { level[3] = sea() }
        shown = level; last = nil; onLine = [0, 0, 0, 0]
        apply()
    }
    /// F11 C7: what turning this valve does now (nil: not a valve). A sea valve is open until it is shut; a link valve joins only while it is open.
    func prompt(_ id: String) -> String? {
        if let i = Self.seaNames.firstIndex(of: id) { return isShut(i) ? "Open the valve" : "Shut the valve" }
        if let k = Self.linkNames.firstIndex(of: id) { return isLinked(k) ? "Shut the valve" : "Open the valve" }
        return nil
    }
    func handles(_ id: String) -> Bool { Self.seaNames.contains(id) || Self.linkNames.contains(id) }
    func activate(_ id: String) {
        level = shown                                                 // a valve holds the water where it is SEEN, even part way to somewhere else
        if let i = Self.seaNames.firstIndex(of: id) { state.set(Self.seaFlags[i], !isShut(i)) }
        else if let k = Self.linkNames.firstIndex(of: id) { state.set(Self.linkFlags[k], !isLinked(k)) }
        else { return }
        emit(.chime(.ringTurn))
        flow(dt: 0)
        apply()
    }

    // MARK: Each tick
    func updateVisuals(time: Float) {
        let dt = max(0, time - (last ?? time)); last = time
        flow(dt: dt)
        unlatch(dt: dt)
        apply()
    }
    private func flow(dt: Float) {
        let tideNow = sea()
        var done = Set<Int>()
        for i in 0..<4 where !done.contains(i) {
            let group = joined(with: i); done.formUnion(group)
            let to = followsSea(i) ? tideNow : group.map { level[$0] }.reduce(0, +) / Float(group.count)
            for j in group { level[j] = to }
        }
        let step = Self.flowRate * dt
        for i in 0..<4 { shown[i] += min(max(level[i] - shown[i], -step), step) }
    }
    /// Column i can open its gate: still, held (not following the sea) and on the line. The latch AND the gate notch's colour go by this one rule (F11 C2).
    func holdsLine(_ i: Int) -> Bool { i > 0 && !followsSea(i) && abs(shown[i] - level[i]) < 0.005 && abs(shown[i] - WaterColumns.targets[i]) <= WaterColumns.tolerance }
    private func unlatch(dt: Float) {
        for i in 1...3 {
            onLine[i] = holdsLine(i) ? onLine[i] + dt : 0
            if onLine[i] >= Self.settleSeconds { tide.unlatch(i - 1) }
        }
    }
    /// How near column i is to its gate's line (0...1; the teaching column has none).
    func agreement(_ i: Int) -> Float { i == 0 ? 0 : max(0, 1 - abs(shown[i] - WaterColumns.targets[i]) / 0.4) }
    private func apply() {
        guard let sc = scene() else { return }
        for i in 0..<4 { WaterColumns.set(sc, i, level: shown[i], shut: isShut(i), agree: agreement(i), holds: holdsLine(i)) }
        for k in 0..<2 { WaterColumns.setLink(sc, k, open: isLinked(k)) }
    }
}
