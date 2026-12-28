/// The one place the game's pitches live. Varrow's three stones, the Glass Wood's five pillars and the stone drone all
/// read from here, so "the chimes at the pool are the stones' tones" is a fact of the code, not a coincidence (and a
/// selftest fails if it ever stops being true).
enum ToneTable {
    /// Tide, wind, stone: D4, A4, D5, indexed by `StoneID.rawValue`.
    static let stoneHz: [Float] = [293.66, 440.00, 587.33]
    /// The five Glass Wood pillars, low to high: D4, F#4, A4, B4, D5. Pillars 0, 2, 4 are the stones' tones. F12.3: the fourth was C5, a tritone against the F# beside it; B leaves no tritone and no semitone
    /// between any two of the five (open and unresolved, never sour).
    static let glassHz: [Float] = [293.66, 369.99, 440.00, 493.88, 587.33]
    /// F11 A7 (#124, "the tones are very unpleasant ... take all these tones for this island down in frequency and softer"): what the pillars actually sound, an OCTAVE below `glassHz`: the same
    /// note names in the same order (so they still are the stones' notes and still rank low to high), nothing piercing.
    static let glassRingHz: [Float] = glassHz.map { $0 / 2 }
    /// The altar's two lenses (and the lamp's answer to the lens): a soft rising D major, A3 D4 F#4 A4. It was A5 E6 A6 C#7 as struck bells.
    static let lensHz: [Float] = [220.00, 293.66, 369.99, 440.00]
    /// G4, the fourth above the stones' D. The Tide Archive's low layers are built on it (`ArchiveAudio`).
    static let buoyHz: Float = 392.00
    /// The bell buoy on Varrow: B4, a sixth over the stones' D, so it sounds like a different, further thing. F12.3: it was `buoyHz` (G4), a semitone from the F# the island's pad holds.
    static let buoyBellHz: Float = 493.88
    /// F11 B4 (#126): the lamp's phrase IS the door's answer: the plates (0 tide, 1 wind, 2 stone) in the order they are struck. The notes, the beam's flashes (`BeamSignal`) and the plate puzzle all read this.
    static let answerPlates: [Int] = [1, 2, 1, 0]
    /// S03.4: the lamp's answer, four notes made only of the stones' tones (so it is the island's own voice): A4, D5, A4, then home to D4, struck at `answerDelays` seconds.
    static let answerHz: [Float] = answerPlates.map { stoneHz[$0] }
    static let answerDelays: [Float] = [0, 0.55, 1.1, 1.9]
    /// The stone drone sits an octave below the stones' own tones.
    static let droneHz: [Float] = stoneHz.map { $0 / 2 }
    /// F#4 (5/4 over D4... in just intonation over D4 = 367.08) is the third that blooms on the solved chord.
    static let droneThirdHz: Float = 367.08
}
