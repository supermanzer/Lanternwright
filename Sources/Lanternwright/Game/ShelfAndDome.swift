import Foundation
import simd

/// F12.11 / F12.12 / F12.2: what follows the drained gallery: the room of shelves opens and the Ledger Lift is solved there; the dome opens and the Chain Lamp is lit there, and that solves the Archive (`route_solved`,
/// which the third gate used to set). Both machines are `SharedWater` (the law) shown by `Vessels` (the shapes); this is the sequence, the latches and the save.
///  - Everything unlocks from flags, so a save that drained the gallery before these puzzles existed (its `route_solved` already set) gets both.
///  - Nothing resets and there is no order or timer; a solved vessel latches and its cocks have nothing left to do, so they are no longer offered.
final class ShelfAndDome: WorldPuzzle {
    static let liftFlag = "ti_lift_done", readFlag = "ti_ledger_read", lampFlag = "ti_lamp_lit"
    /// Set when the closing line has been said: a game saved while the chain was still lighting plays the ending again.
    static let endFlag = "ti_end_said"
    /// F14.6: the line that says where the light went has been read. Saves from when it went to the lighthouse have `endFlag` and not this.
    static let wayFlag = "ti_way_told"
    /// F14.4: the shut doors, which answer a touch until they open.
    static let doorNames = ["ta_try_dome", "ta_try_dome_north", "ta_try_chamber"]
    static let liftTurned: [String] = ["ti_turned_lift_0", "ti_turned_lift_1"]
    static let lampTurned: [String] = ["ti_turned_lamp_0", "ti_turned_lamp_1", "ti_turned_lamp_2"]
    static let settleSeconds: Float = 1.0, doorSeconds: Float = 3, homeSeconds: Float = 2, endingSeconds: Float = 9

    var world: WorldKind { .tideArchive }
    private let state: PuzzleState
    private let emit: (GameEvent) -> Void
    private let scene: () -> Scene?
    private let sea: () -> Float
    var onRead: () -> Void = {}
    var onEnd: () -> Void = {}
    var onTry: () -> Void = {}
    /// The player is there to see it: the ending waits while they are behind the title or in another world.
    var watched: () -> Bool = { true }
    private(set) var lift = SharedWater(sources: Vessels.lift.sources.count)
    private(set) var lamp = SharedWater(sources: Vessels.lamp.sources.count)
    private var last: Float?
    private var onLine: [Float] = [0, 0]
    private var shelfDoor: Float = 0, domeDoor: Float = 0, home: Float = 0, way: Float = 0
    /// How far the ending has run (0...1): the chain lit, the light gone.
    private(set) var ending: Float = 0

    init(state: PuzzleState, emit: @escaping (GameEvent) -> Void, scene: @escaping () -> Scene?, sea: @escaping () -> Float) {
        self.state = state; self.emit = emit; self.scene = scene; self.sea = sea
    }
    var shelvesOpen: Bool { state.has(TideArchivePuzzle.drainedFlag) }
    var liftDone: Bool { state.has(Self.liftFlag) }
    var ledgerRead: Bool { state.has(Self.readFlag) }
    var lampLit: Bool { state.has(Self.lampFlag) }
    /// The light has come to the chamber's lens (or, in a save from the old way, the player has already been through): the doors between the lamp and the lens open and stay open.
    var wayOpen: Bool { (lampLit && state.has(Self.endFlag)) || state.has(TwoLampsPuzzle.arrivedFlag) }

    /// The gates' waters stand at the lines they were answered at.
    static func gateWater(_ i: Int) -> Float { Vessels.lamp.sources[i].notch ?? 0 }

    // MARK: WorldPuzzle
    var persistentFlags: [String] { Self.liftTurned + Self.lampTurned + [Self.liftFlag, Self.readFlag, Self.lampFlag, Self.endFlag, Self.wayFlag] }
    func restore(from flags: Set<String>) {
        for f in persistentFlags { state.set(f, flags.contains(f)) }
        load(nil)
    }
    /// The water of a save (nil: from before these puzzles, or a new game), and every door and light at once where the flags say.
    func load(_ held: [[Float]]?) {
        lift.joined = Self.liftTurned.map { state.has($0) }; lamp.joined = Self.lampTurned.map { state.has($0) }
        // A solved vessel stands at its line whatever the save says (or does not).
        lift.load(liftDone ? [Vessels.lift.target, Vessels.lift.target, Vessels.lift.target] : held?.first ?? [], supply: { _ in self.sea() })
        lamp.load(held.flatMap { $0.count > 1 ? $0[1] : nil } ?? [], supply: Self.gateWater)
        last = nil; onLine = [0, 0]
        shelfDoor = shelvesOpen ? 1 : 0; domeDoor = liftDone ? 1 : 0; home = liftDone ? 1 : 0; ending = lampLit && state.has(Self.endFlag) ? 1 : 0; way = wayOpen ? 1 : 0
        apply()
    }
    var held: [[Float]] { [lift.shown, lamp.shown] }

    func handles(_ id: String) -> Bool { Vessels.liftCocks.contains(id) || Vessels.lampCocks.contains(id) || id == Vessels.ledgerName || Self.doorNames.contains(id) }
    /// A cock is offered while its vessel still wants water and the last pour has settled; the ledger once it has come home.
    func offers(_ id: String) -> Bool {
        if Vessels.liftCocks.contains(id) { return shelvesOpen && !liftDone && lift.canTurn }
        if Vessels.lampCocks.contains(id) { return liftDone && !lampLit && lamp.canTurn }
        if let k = Self.doorNames.firstIndex(of: id) { return (k == 0 ? domeDoor : way) <= 0 }
        return id != Vessels.ledgerName || (liftDone && home >= 1)
    }
    func activate(_ id: String) {
        guard offers(id) else { return }
        if let i = Vessels.liftCocks.firstIndex(of: id) {
            lift.turn(i, supply: { _ in self.sea() }); state.set(Self.liftTurned[i], lift.joined[i]); emit(.chime(.ringTurn))
        } else if let i = Vessels.lampCocks.firstIndex(of: id) {
            lamp.turn(i, supply: Self.gateWater); state.set(Self.lampTurned[i], lamp.joined[i]); emit(.chime(.ringTurn))
        } else if id == Vessels.ledgerName {
            state.set(Self.readFlag); onRead()
        } else if Self.doorNames.contains(id) { onTry() }
        apply()
    }

    // MARK: Each tick
    static func onTheLine(_ w: SharedWater, _ s: Vessels.Site) -> Bool { w.isStill && abs(w.vessel - s.target) <= s.tolerance }
    func updateVisuals(time: Float) {
        let dt = min(max(0, time - (last ?? time)), 0.25); last = time
        // Solved or not, the water keeps its law: the cocks are locked then, so a vessel and what is joined to it stand still, and a column left open to the sea goes on with the tide.
        lift.step(dt: dt, supply: { _ in self.sea() })
        lamp.step(dt: dt, supply: Self.gateWater)
        onLine[0] = shelvesOpen && Self.onTheLine(lift, Vessels.lift) ? onLine[0] + dt : 0
        onLine[1] = liftDone && Self.onTheLine(lamp, Vessels.lamp) ? onLine[1] + dt : 0
        if !liftDone && onLine[0] >= Self.settleSeconds { state.set(Self.liftFlag); emit(.chime(.ignite)) }
        if !lampLit && onLine[1] >= Self.settleSeconds { state.set(Self.lampFlag); state.set(Game.routeSolvedFlag); emit(.chime(.ignite)); emit(.droneBloom) }
        func ease(_ v: inout Float, _ on: Bool, _ seconds: Float, _ start: ChimeKind?) {
            guard on, v < 1 else { return }
            if v == 0, let start { emit(.chime(start)) }
            v = min(1, v + dt / seconds)
        }
        ease(&shelfDoor, shelvesOpen, Self.doorSeconds, .rumble)
        ease(&home, liftDone, Self.homeSeconds, nil)
        ease(&domeDoor, liftDone, Self.doorSeconds, .rumble)
        let before = ending
        ease(&ending, lampLit && watched(), Self.endingSeconds, .lens)
        ease(&way, wayOpen, Self.doorSeconds, .rumble)
        let pins = Float(Vessels.darkLinks.count + 1)
        if ending > before {
            if Int(before * 1.5 * pins) < Int(ending * 1.5 * pins), before * 1.5 < 1 { emit(.chime(.glassTick)) }
            if ending >= 1 { state.set(Self.endFlag); emit(.chime(.lens)); onEnd() }
        }
        apply()
    }
    private func apply() {
        guard let sc = scene() else { return }
        LedgerRoom.setDoor(sc, open: shelfDoor)
        DomeHall.setDoor(sc, open: max(domeDoor, way), north: way)
        ChamberHall.setDoor(sc, open: way)
        Vessels.set(sc, Vessels.lift, water: lift, matched: liftDone || Self.onTheLine(lift, Vessels.lift))
        Vessels.setLedger(sc, level: liftDone ? lift.vessel + (Vessels.lift.target - lift.vessel) * home : lift.vessel, home: home)
        Vessels.set(sc, Vessels.lamp, water: lamp, matched: lampLit || Self.onTheLine(lamp, Vessels.lamp))
        Vessels.setLamp(sc, level: lamp.vessel, lit: ending, done: lampLit)
        ChamberHall.setLens(sc, lit: wayOpen ? 1 : min(max((ending - 0.96) / 0.04, 0), 1), time: last ?? 0)
    }
}
