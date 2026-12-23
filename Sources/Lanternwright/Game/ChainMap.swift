import Foundation

/// S04.8, changed by F12.14 (the user, 2026-12-23): the chain map shows Varrow, the Archive and ONE further stand not yet reached (an empty ring, no name). A loose end of chain runs on past it: nothing here
/// says the further stand is the last. Data only: the overlay draws it as a reading card and `ArchiveStory.addChainMap` as brass on slate, from these normalised points (0...1 across the card, y down).
enum ChainMap {
    static let interactableName = "ti_chain_map"
    /// The stands, in chain order.
    static let pins: [(x: Double, y: Double)] = [(0.14, 0.68), (0.46, 0.38), (0.76, 0.56)]
    /// Their names on the card; the further stand has none.
    static let names: [String?] = ["Varrow", "the Archive", nil]
    /// How many stands, from the start of the chain, have been reached: solid pins joined by a whole line. The rest are empty rings.
    static let reached = 2
    /// Where the loose end past the last ring runs to.
    static let looseEnd: (x: Double, y: Double) = (0.93, 0.40)

    typealias Stroke = (a: (x: Double, y: Double), b: (x: Double, y: Double))
    /// The chain as strokes to draw: a whole line between reached stands, separate links to a stand not reached, and a few short links past the last ring.
    static var strokes: [Stroke] {
        func links(_ a: (x: Double, y: Double), _ b: (x: Double, y: Double), _ spans: [(Double, Double)]) -> [Stroke] {
            func at(_ t: Double) -> (x: Double, y: Double) { (a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t) }
            return spans.map { (at($0.0), at($0.1)) }
        }
        var out: [Stroke] = []
        for k in 1..<pins.count { out += links(pins[k - 1], pins[k], k < reached ? [(0, 1)] : [(0.08, 0.22), (0.31, 0.45), (0.54, 0.68), (0.77, 0.89)]) }
        return out + links(pins[pins.count - 1], looseEnd, [(0.25, 0.48), (0.62, 0.80), (0.92, 1.0)])
    }
}
