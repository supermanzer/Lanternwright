import Foundation

/// All of Lanternwright's sound is synthesised, with no sample files. This class is plain DSP with no AVFoundation,
/// so it can be rendered offline and tested; `AudioEngine` just feeds it to the speakers.
///
/// - Wind: pink noise (equal energy per octave, like real wind) through a low-pass whose cutoff rides a slow "gust".
/// - Surf: three overlapping swells of low-passed brown noise (a soft wash and a rumble) with only a faint foam fizz
///   as the water drains, since real surf is mostly low-mid energy and white-ish noise sounds like TV static.
///   and draining away.
/// - Footsteps: softly attacked, varied bursts of filtered noise tuned per surface; walking is a heel-then-toe pair,
///   running a single harder impact with a low thump.
///
/// Parameters are plain Floats written from the main thread and read on the audio thread. A torn read of an aligned
/// Float is harmless here (it can only produce a momentarily slightly wrong volume).
/// The sounds the puzzle makes. Pitches are tuned to D: tide D4, wind A4, stone D5 (a rising open fifth/octave).
enum ChimeKind: Int, Equatable {
    case tide, wind, stone, fail, ignite, rumble, lens
    /// The five glass chimes at the Glass Wood's pool: D3, F#3, A3, B3, D4 (`ToneTable.glassRingHz`). Three of them (D, A, D) are the Varrow stones' notes, an octave down.
    case glass0, glass1, glass2, glass3, glass4
    case glassTick       // a small bright click for turning a mirror or changing a pane
    case glassAmbient    // a quiet random shimmer, as if the wind brushed the crystal trees
    case doorLocked      // the lighthouse door: a latch rattles and the weight of the door thumps against its bolt
    case answer          // S03.4: the lamp's answer motif (`ToneTable.answerHz`), when the player returns to Varrow and again near the lighthouse door
    case ringTurn        // F06 A4: the lens ring turns one step in the lens room: a stone-on-brass grind and a detent (`Foley.ringTurn`)
    case buoy            // the bell buoy; loudness and pan come from `buoyGain` / `buoyPan` at the moment it rings
}

final class AmbienceSynth {
    /// F07 A-steps (#75: "the footsteps are too loud relative to the other sounds"): the footsteps' level in the mix, 4 dB lower than before (1.4 x 0.631). The ONE constant: every surface keeps its character and its level
    /// relative to the other surfaces; only the footsteps as a whole sit lower against the wind, the surf, the chimes and the rest. (Reverb send follows it.)
    static let stepMix: Float = 1.4 * 0.631
    var softIsland = false          // F11 A7: the listener is on the Glass Wood, whose every chime takes the soft, low voice (#124)
    var windGain: Float = 0.3
    var surfGain: Float = 0.0
    var master: Float = 0.5

    /// Footstep requests: the main thread bumps `stepCounter` and sets `stepSurface`.
    var stepCounter = 0
    var stepSurface: SurfaceKind = .grass
    /// Weighted surface mix at the foot (when set, it replaces `stepSurface`), the dock plank index and the pebble level underfoot.
    var stepMix: StepMix?
    var stepPlank = 0
    var stepHollow: Float = 1
    // Water contact (F02 A5, see WaterContact): requests from the main thread, and two continuous layers, the wash while wading and the lap while standing.
    /// One-shot buffers (Audio/Foley.swift) playing now, and how hard the last locked-door attempt was (0...1, set by the engine before the chime).
    private struct FoleyVoice { var buf: [Float]; var pos = 0; var gain: Float; var pan: Float }
    private var foleyVoices: [FoleyVoice] = []
    var doorStrength: Float = 0.6
    private lazy var washBubbles = BubbleSynth(sampleRate: sampleRate, seed: 0xFA5E)
    /// How fast the player is slipping on a steep slope (0...1, 0 = standing on firm ground) and how stony it is (0 grass ... 1 gravel); see SlideSynth.
    var slideSpeed: Float = 0, slideGravel: Float = 1
    private lazy var slide = SlideSynth(sampleRate: sampleRate)
    var slideForTest: SlideSynth { slide }
    /// Selftest hooks: the delays (s) of the bell voices waiting or ringing, and how many one-shot buffers play.
    var chimeDelaysForTest: [Float] { chimes.map { $0.delay } }
    /// F12.3: the notes a chime would sound, with their partials' ratios, gains and decays. Selftests only (it clears the voices).
    func voicesForTest(_ kind: ChimeKind) -> [(hz: Float, partials: [(ratio: Float, gain: Float, decay: Float)])] {
        chimes = []
        startChime(kind)
        defer { chimes = [] }
        return chimes.map { ($0.f0, $0.partials.map { ($0.ratio, $0.gain, $0.decay) }) }
    }
    var foleyCountForTest: Int { foleyVoices.count }
    func playFoley(_ buf: [Float], gain: Float = 1, pan: Float = 0) { if foleyVoices.count < 8 { foleyVoices.append(FoleyVoice(buf: buf, gain: gain, pan: pan)) } }
    private let waterLock = NSLock()
    private var pendingWater: [WaterContact.Event] = []
    func waterEvent(_ e: WaterContact.Event) { waterLock.lock(); pendingWater.append(e); waterLock.unlock() }
    var waterDrag: Float = 0, waterLap: Float = 0
    private var dragSm: Float = 0, lapSm: Float = 0
    private var dragLP = [Float](repeating: 0, count: 2), dragLP2 = [Float](repeating: 0, count: 2), lapLP = [Float](repeating: 0, count: 2)
    /// 0...1: how deep the foot is in the water (ankle-deep and wading): adds the splash voice.
    var stepSplash: Float = 0
    var stepPebble: Float = 0
    let feet: Footsteps
    var stepRun = false
    var stepPan: Float = 0
    private var seenSteps = 0

    // Chimes come from the main thread through a small locked queue (try-lock on the audio side, so it never blocks).
    private let chimeLock = NSLock()
    private var pendingChimes: [ChimeKind] = []
    func play(_ kind: ChimeKind) { chimeLock.lock(); pendingChimes.append(kind); chimeLock.unlock() }

    private struct Partial { var ratio: Float; var gain: Float; var decay: Float }
    private struct ChimeVoice {
        var delay: Float          // seconds until it starts (lets a "chord" arpeggiate)
        var age: Float = 0
        var f0: Float
        var gain: Float
        var partials: [Partial]
        var pan: Float            // -1 left ... 1 right
        var attack: Float = 0     // seconds of linear swell from silence (0: struck)
        var positional = false    // F07 A-buoy: a source in the world (the buoy): panned, delayed, shadowed and levelled LIVE from the listener's place and yaw, not at the moment it was struck
    }
    private var chimes: [ChimeVoice] = []
    private var rumbleLeft: Float = 0
    private var rumbleLP: Float = 0
    private var rumbleBrown: Float = 0

    // The soft pad (F02 A4, see PadScore): a few sustained, slowly crossfading sines from the world's own score.
    /// 0...1: how present the pad is here (AudioSpace.padLevel), and which world's score it plays.
    var padGain: Float = 0
    var padScore: PadScore = .varrow
    /// Linear amplitude of the pad at padGain 1 (calibrated by `--selftest pad` so the plateau is AudioSpace.padPlateauDB under the wind lull).
    static let padUnit: Float = 0.00081
    private struct PadVoice { var hz: Float; var level: Float = 0; var target: Float = 1; var p1: Float = 0, p2: Float = 0, p3: Float = 0 }
    private var padVoices: [PadVoice] = []
    private var padChord = -1, padSm: Float = 0
    /// Selftests only: the pad's sounding notes and their levels.
    var padDebug: [(hz: Float, level: Float, target: Float)] { padVoices.map { ($0.hz, $0.level, $0.target) } }

    // Sonic landmarks (see SonicLandmarks): set by the main thread, smoothed here so nothing zippers.
    var humGain = SIMD4<Float>(repeating: 0)        // stones 0-2 and the lit lighthouse
    var humPan = SIMD4<Float>(repeating: 0)
    var buoyGain: Float = 0, buoyPan: Float = 0, buoyFront: Float = 1
    // F07 A-buoy (#70: "the dinging seems to come from everywhere"): the bell used to be panned once, when it was struck, and fed whole into the reverb, so turning your head never moved it and the room smeared it
    // all round. Now the buoy is a positional source, updated every sample from the listener: the equal-power pan with a stronger level difference, an interaural delay of up to 0.63 ms to the far ear, the far ear
    // shadowed by the head (a low-pass that closes from 9 kHz to 1.8 kHz as the bell goes round to the side), a duller sound when it is behind, and only a third of it sent to the reverb.
    private var buoyPanSm: Float = 0, buoyGainSm: Float = 0, buoyFrontSm: Float = 1
    private var itdBuf = [Float](repeating: 0, count: 128), itdIdx = 0
    private var farLP: Float = 0, backLPL: Float = 0, backLPR: Float = 0
    var galleryGain: Float = 0
    private var humSmooth = SIMD4<Float>(repeating: 0)
    private var gallerySmooth: Float = 0
    private var gallerySinePhase: Float = 0
    private var whistleRng: UInt32 = 0x2545F491      // its own noise, so adding the whistle never shifts the wind and surf noise
    private func whistleNoise() -> Float {
        whistleRng ^= whistleRng << 13; whistleRng ^= whistleRng >> 17; whistleRng ^= whistleRng << 5
        return Float(Int32(bitPattern: whistleRng)) / Float(Int32.max)
    }

    // The stone drone: one sustained voice per Varrow stone, tuned an octave below the stone's own tone in just intonation
    // (D3 : A3 : D4 = 1 : 3/2 : 2; the values come from ToneTable), so the puzzle's progress is audible as a chord that builds. A wrong strike detunes the
    // voices and fades them; the solved puzzle blooms a major third on top (F#4 = 5/4 over D3... a D major chord).
    static let droneHz = ToneTable.droneHz
    static let droneThirdHz = ToneTable.droneThirdHz
    private var droneTarget: [Float] = [0, 0, 0]
    private var droneGain: [Float] = [0, 0, 0]
    private var droneSour: Float = 0
    /// F09.4: the integrated detune of each drone voice and of the lighthouse's two tones (radians): the slide and the vibrato accumulate here instead of multiplying the clock.
    private var droneExtra = [Double](repeating: 0, count: 3)
    private var lhExtra: (Double, Double) = (0, 0)
    private var droneBloomLeft: Float = 0
    private var droneThirdGain: Float = 0
    private let droneLock = NSLock()
    func setDrone(_ index: Int, on: Bool) { droneLock.lock(); droneTarget[index] = on ? 1 : 0; droneLock.unlock() }
    func sourDrone() { droneLock.lock(); droneTarget = [0, 0, 0]; droneSour = 1; droneBloomLeft = 0; droneLock.unlock() }
    func bloomDrone() { droneLock.lock(); droneTarget = [1, 1, 1]; droneBloomLeft = 9; droneLock.unlock() }

    // A simple stereo feedback-delay "reverb" for the chime bus: two taps with damped feedback.
    private var reverb: FDNReverb
    /// Set by the engine from the listener's surroundings (see AudioSpace).
    var reverbSeconds: Float = 1.6 { didSet { if abs(reverbSeconds - reverbApplied) > 0.05 { reverbApplied = reverbSeconds; reverb.setDecay(reverbSeconds) } } }
    private var reverbApplied: Float = 1.6
    var surfPan: Float = 0
    var surfOcclusion: Float = 0
    /// Distance shaping of the surf (AudioSpace.SurfField): `surfFar` 0...1 (near the shore ... far inland), `surfAirCutoff` the air-absorption low-pass.
    var surfFar: Float = 0
    var surfAirCutoff: Float = 8000
    /// The wind at the listener's feet, 0...1: `Wind.strength(at: player, time: game.time)`, pushed in every frame by the engine (F02 A3). The wind's level and its
    /// brightness are functions of this and of nothing else; a still wind is quiet and a gust is loud. Offline renders set `windSource` instead (a function of the
    /// synth's own clock), which is evaluated every 64 samples.
    var windStrength: Float = 0
    var windSource: ((Float) -> Float)?
    /// 0...1: how much leaf and grass there is underfoot; the wind rustles only where there is something to rustle.
    var vegetation: Float = 0
    /// Linear amplitude of the wind at `windStrength` 1 and `windGain` 1 relative to the unit the level targets are measured in (calibrated by `--selftest wind`).
    static let windUnit: Float = 0.66
    /// The grass's rustle keeps the absolute level it had under the F03 wind (its unit was 0.5): it is the faint high hiss of leaves, not part of the body.
    static let rustleUnit: Float = 0.5
    /// Level in dB against the surf at the waterline: a lull and a full gust (A3: the lull at most -6 dB, a gust peak at most +2 dB, so at least 12 dB between them).
    static let windLullDB: Float = -25, windGustDB: Float = -8
    /// The wind lull before F03 A1 (-14 dB). The drone's level is defined against THIS: the user asked to keep the drone where it was (-24 dB under that lull, -38 dB against the
    /// waterline surf) when the wind came down, so the pad no longer tracks the wind's new, lower lull.
    static let windLullDBBeforeF03: Float = -14
    private var windSm: Float = 0, windTargetSm: Float = 0
    private var windLP1 = [Float](repeating: 0, count: 2), windLP2 = [Float](repeating: 0, count: 2)
    /// F09.4 (#91): the wind is PINK turbulence (Paul Kellet's three-pole 1/f filter on white noise, a 90 Hz high-pass under it so nothing sits where a laptop's speakers distort),
    /// through a gentle two-pole low-pass whose corner rides the gust (about 280 Hz in a lull to 1 kHz in a gust, no resonance), and its level is multiplied by an irregular
    /// turbulence envelope (one fast, about 1 Hz, and one slow, about 0.12 Hz, both noise) so gusts are not a regular swell.
    private var windPink = [[Float]](repeating: [0, 0, 0], count: 2), windHP = [Float](repeating: 0, count: 2), windHP2 = [Float](repeating: 0, count: 2)
    private var turbRng: UInt32 = 0x1F123BB5
    private var turbFast: Float = 0, turbSlow: Float = 0
    /// 0...1: how deep in the lee of a hill the listener stands (set by the engine from `AudioSpace.windShelter`): the wind is quieter and darker there.
    var windShelter: Float = 0
    private var shelterSm: Float = 0
    private var rustleA = [Float](repeating: 0, count: 2), rustleB = [Float](repeating: 0, count: 2)
    private var windA: Float = 0.1, windAmp: Float = 0
    private var gallLow: Float = 0, gallBand: Float = 0
    private var farSmooth: Float = 0, airSmooth: Float = 8000
    private var waveNow = SurfWaves.State(), waveSm = SurfWaves.State(), swellNow: Float = 0.5
    private var panSmooth: Float = 0, occlusionSmooth: Float = 0
    private var surfMuffle: [Float] = [0, 0]
    /// How far the ambient bed is ducked right now (0 = not at all): a chime rings over the wind and surf.
    private(set) var duckAmount: Float = 0
    private var chimeFollow: Float = 0

    private let sampleRate: Float
    /// Seconds since the synth started. A DOUBLE: a Float clock stepped by 1/44100 s stops advancing at 507 s (its spacing outgrows the step), which froze the
    /// wind's gusts, the surf's waves and every drone and hum phase after about eight and a half minutes of play (F02 A1/A3).
    private var time: Double = 0
    /// Selftests only: jump the clock (so a render can start ten minutes in without rendering ten minutes first).
    func setClock(seconds: Double) { time = seconds }

    // Per-channel noise and filter state (index 0 = left, 1 = right, decorrelated for stereo width).
    private var rng: [UInt32] = [0x1234567, 0x7654321]
    private var pink = [[Float]](repeating: [0, 0, 0], count: 2)
    private var windLP: [Float] = [0, 0]
    /// G10.3.9: the margin cue darkens the ambience bed (a gentle low-pass, 12 kHz open down to 2.5 kHz at full pressure, smoothed over about a second) as the player nears the edge of the walkable region. Silent at 0.
    var marginPressure: Float = 0
    private var marginSm: Float = 0, marginCoef: Float = 1
    private var marginLP: [Float] = [0, 0]
    private var brown: [Float] = [0, 0]
    private var surfLP1: [Float] = [0, 0]
    private var surfLP2: [Float] = [0, 0]
    private var surfRumble: [Float] = [0, 0]
    private var fizzA: [Float] = [0, 0]
    private var fizzB: [Float] = [0, 0]
    private var stepRng: UInt32 = 0x2468ACE


    init(sampleRate: Float = 44100) {
        self.sampleRate = sampleRate
        reverb = FDNReverb(sampleRate: sampleRate)
        feet = Footsteps(sampleRate: sampleRate)
    }

    /// A struck bell: HARMONIC partials (1, 2, 3, 4), the higher ones dying faster, so the tone starts bright and mellows as it rings out. F12.3 (#146: "become dissonant as they fade"): these were the
    /// inharmonic ratios of real metal (2.76, 5.40, 8.93), which sit between the notes; they rang on for seconds against the other tones.
    private func bell(_ f: Float, gain: Float, decayScale: Float = 1, delay: Float = 0, pan: Float = 0) -> ChimeVoice {
        ChimeVoice(delay: delay, f0: f, gain: gain, partials: [
            Partial(ratio: 1.0, gain: 1.0, decay: 3.2 * decayScale), Partial(ratio: 2.0, gain: 0.42, decay: 2.2 * decayScale),
            Partial(ratio: 3.0, gain: 0.18, decay: 1.4 * decayScale), Partial(ratio: 4.0, gain: 0.07, decay: 0.7 * decayScale),
        ], pan: pan)
    }

    /// The Glass Wood's voice: soft and round. F11 A7 (#124): HARMONIC partials (1, 2, 3: nothing beats against anything) and a 30 ms swell instead of a strike (it had inharmonic glass partials 2.32, 4.25, 6.63).
    private func glassVoice(_ f: Float, gain: Float, decayScale: Float = 1, delay: Float = 0, pan: Float = 0) -> ChimeVoice {
        var v = ChimeVoice(delay: delay, f0: f, gain: gain, partials: [
            Partial(ratio: 1.0, gain: 1.0, decay: 2.6 * decayScale), Partial(ratio: 2.0, gain: 0.35, decay: 1.5 * decayScale),
            Partial(ratio: 3.0, gain: 0.08, decay: 0.8 * decayScale),
        ], pan: pan)
        v.attack = min(0.03, 0.25 * decayScale)          // the mirror's tick stays short
        return v
    }

    /// Pillar `i`'s voice (and the matching receiver's): the soft glass voice with a strong second partial. A pillar sounds an octave under its stone, so the stone's own pitch is then plainly in it (F12.3, #144).
    /// All five are struck with the same octave, or the timbre would tell the answer. The third partial is a quarter of the plain voice's to pay for it: the top pillar's softness guard (#124) weighs what lies high.
    private func pillarVoice(_ i: Int, gain: Float, pan: Float = 0) -> ChimeVoice {
        var v = glassVoice(ToneTable.glassRingHz[i], gain: gain, pan: pan)
        let lasting = AmbienceSynth.pillarLastingOctave[i]
        v.partials[1].gain = lasting; v.partials[1].decay = 2.8          // it fades WITH the note (2.6 s), so the stone's pitch is there to the end
        v.partials[2].gain = 0.02
        if lasting < AmbienceSynth.pillarOctave { v.partials.append(Partial(ratio: 2.0, gain: AmbienceSynth.pillarOctave - lasting, decay: 0.02)) }
        return v
    }
    /// The octave's strength against the fundamental as a pillar is struck.
    static let pillarOctave: Float = 0.63
    /// How much of it rings on. The chime reverb answers A4 (440 Hz) more strongly against A3 than it does the D pillars' octaves, and the more the longer it lasts. With 0.33 lasting, the A pillar's octave is heard at
    /// 0.52 to 0.55 of the note at the chime ring (open ground: a 0.7 s reverb) and at 0.62 to 0.80 at the synth's own 1.6 s, where the note must keep twice the octave's power over the first second (`chimegame`).
    /// More would break that check; it is why the A pillar falls just short of the D pillars (0.55 and up at both).
    static let pillarLastingOctave: [Float] = [0.63, 0.63, 0.33, 0.63, 0.63]

    /// The buoy's bell. Harmonic like the others, but with a clear fourth partial (B6, near 2 kHz): being duller behind you than ahead is how the ear tells front from back (#70), and that needs something high to take away.
    /// The middle partials are weaker than `bell`'s to pay for it: the share of its power above 1.5 kHz (2.9 %) is what the old, inharmonic bell had.
    private func buoyBell() -> ChimeVoice {
        var v = bell(ToneTable.buoyBellHz, gain: 0.5, decayScale: 1.6)
        v.partials[1].gain = 0.2; v.partials[2].gain = 0.08
        v.partials[3].gain = 0.2; v.partials[3].decay = 3.5
        v.positional = true
        return v
    }

    /// F11 A7 (#124, "that island's tones"): on the Glass Wood the receivers, the wrong note and the lamp-catching are the island's soft voice too, at the pillars' pitches
    /// (a receiver's tide, wind or stone rings exactly pillar 0, 2 or 4, so the island itself states which pillar is which stone). Varrow's own stones keep their bells.
    private func startIslandChime(_ kind: ChimeKind) -> Bool {
        let ring = ToneTable.glassRingHz
        switch kind {
        case .tide:  chimes.append(pillarVoice(0, gain: 0.20, pan: -0.2))
        case .wind:  chimes.append(pillarVoice(2, gain: 0.185))
        case .stone: chimes.append(pillarVoice(4, gain: 0.17, pan: 0.2))
        case .fail:          // a soft falling third, A3 to F#3
            chimes.append(glassVoice(220.00, gain: 0.12, decayScale: 0.35))
            chimes.append(glassVoice(185.00, gain: 0.12, decayScale: 0.4, delay: 0.22))
        case .ignite:        // the D major of the lens, rolled upward
            for (i, f) in [ring[0], ring[2], ring[4], ring[1] * 2, ring[2] * 2].enumerated() { chimes.append(glassVoice(f, gain: 0.11, decayScale: 1.5, delay: Float(i) * 0.18, pan: Float(i % 3) * 0.4 - 0.4)) }
        default: return false
        }
        return true
    }

    private func startChime(_ kind: ChimeKind) {
        if softIsland && startIslandChime(kind) { if chimes.count > 14 { chimes.removeFirst(chimes.count - 14) }; return }
        switch kind {
        case .glass0, .glass1, .glass2, .glass3, .glass4:
            let i = kind.rawValue - ChimeKind.glass0.rawValue
            chimes.append(pillarVoice(i, gain: 0.23, pan: Float(i) * 0.3 - 0.6))          // F12.3: 0.28 before the stronger octave; the same peak
        case .glassTick: chimes.append(glassVoice(587.33, gain: 0.12, decayScale: 0.03))
        case .glassAmbient:
            let pitches: [Float] = [293.66, 369.99, 440.0, 587.33]
            chimes.append(glassVoice(pitches[Int(stepRandom() * 3.999)], gain: 0.05, decayScale: 2.2, pan: stepRandom() * 2 - 1))
        case .tide:  chimes.append(bell(ToneTable.stoneHz[0], gain: 0.30, pan: -0.2))
        case .wind:  chimes.append(bell(ToneTable.stoneHz[1], gain: 0.28, pan: 0.0))
        case .stone: chimes.append(bell(ToneTable.stoneHz[2], gain: 0.26, pan: 0.2))
        case .fail:  // a soft fall, E4 to B3: neither is a stone's note, and neither is a semitone or a tritone from anything the island sounds (F12.3: it was D#4 to C4)
            chimes.append(bell(329.63, gain: 0.16, decayScale: 0.45))
            chimes.append(bell(246.94, gain: 0.14, decayScale: 0.5, delay: 0.22))
        case .ignite: // the three tones together, then a high shimmer: the lamp catching
            for (i, f) in [Float(293.66), 440.0, 587.33, 739.99, 880.0].enumerated() {
                chimes.append(bell(f, gain: 0.17, decayScale: 1.8, delay: Float(i) * 0.14, pan: Float(i % 3) * 0.4 - 0.4))
            }
        case .lens:
            for (i, f) in ToneTable.lensHz.enumerated() { chimes.append(glassVoice(f, gain: 0.14, decayScale: 1.4, delay: Float(i) * 0.16, pan: Float(i) * 0.3 - 0.45)) }
        case .doorLocked:
            // F03 A2 (#44): the door shifts and hits the stone reveal (a dull thunk and a short transient), the planks and ironwork rattle loose (2-4 quick damped impacts),
            // and THEN the iron pull ring clanks, a moment later (F05 A1: all of it is `Foley.doorLocked`, noise-built and toneless). How hard the attempt was (`doorStrength`) scales all of it.
            playFoley(Foley.doorLocked(strength: doorStrength, sampleRate: sampleRate), gain: 1, pan: 0)
        case .answer:
            for (i, f) in ToneTable.answerHz.enumerated() {
                chimes.append(bell(f, gain: i == ToneTable.answerHz.count - 1 ? 0.24 : 0.2, decayScale: i == ToneTable.answerHz.count - 1 ? 1.3 : 1.2, delay: ToneTable.answerDelays[i], pan: 0.1 * Float(i % 2 == 0 ? 1 : -1)))
            }
        case .ringTurn: playFoley(Foley.ringTurn(sampleRate: sampleRate), gain: 1, pan: 0)
        case .rumble: rumbleLeft = 5.5
        case .buoy: if buoyGain > 0.004 { chimes.append(buoyBell()) }
        }
        if chimes.count > 14 { chimes.removeFirst(chimes.count - 14) }
    }


    @inline(__always)
    private func white(_ ch: Int) -> Float {
        // xorshift32 -> -1...1. Cheap and good enough for noise.
        var x = rng[ch]
        x ^= x << 13; x ^= x >> 17; x ^= x << 5
        rng[ch] = x
        return Float(Int32(bitPattern: x)) / Float(Int32.max)
    }

    private func stepRandom() -> Float {      // 0...1
        stepRng ^= stepRng << 13; stepRng ^= stepRng >> 17; stepRng ^= stepRng << 5
        return Float(stepRng >> 8) / Float(1 << 24)
    }

    /// Render `frames` stereo samples (one-pole filters are cheap, so this is far under the audio deadline).
    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        if stepCounter != seenSteps { seenSteps = stepCounter; feet.start(mix: stepMix ?? FootstepRecipe.pure(FootstepRecipe.material(for: stepSurface)), run: stepRun, pan: stepPan, plank: stepPlank, pebble: stepPebble, hollow: stepHollow, splash: stepSplash) }
        if waterLock.try() {
            let queued = pendingWater
            pendingWater.removeAll()
            waterLock.unlock()
            for e in queued { switch e { case .enter(let s): feet.startWaterEntry(strength: s, pan: stepPan); case .leave: feet.startWaterExit(pan: stepPan) } }
        }
        if chimeLock.try() {
            let queued = pendingChimes
            pendingChimes.removeAll()
            chimeLock.unlock()
            for k in queued { startChime(k) }
        }
        let dt = 1 / sampleRate
        let wind = windGain, surf = surfGain, m = master
        let panTarget = surfPan, occTarget = surfOcclusion
        let turbFastA = 1 - exp(-2 * Float.pi * 1.1 / sampleRate), turbSlowA = 1 - exp(-2 * Float.pi * 0.12 / sampleRate)
        let turbFastScale = 1 / (0.577 * (turbFastA / (2 - turbFastA)).squareRoot()), turbSlowScale = 1 / (0.577 * (turbSlowA / (2 - turbSlowA)).squareRoot())
        let hpA = 1 - exp(-2 * Float.pi * 110 / sampleRate)

        for i in 0..<frames {
            let td = time, t = Float(td)                    // `t` for the slow functions (gusts, waves); `td` for anything that is an audio-rate phase
            panSmooth += (panTarget - panSmooth) * 0.0004
            occlusionSmooth += (occTarget - occlusionSmooth) * 0.0004
            farSmooth += (surfFar - farSmooth) * 0.0003; airSmooth += (surfAirCutoff - airSmooth) * 0.0003
            // Wind (F02 A3): the level and brightness follow the shared wind strength at the listener (smoothed over about 40 ms).
            if let src = windSource { if i & 63 == 0 { windTargetSm = src(t) } } else { windTargetSm = windStrength }
            windSm += (windTargetSm - windSm) * 0.0006
            let ws = min(max(windSm, 0), 1)
            shelterSm += (windShelter - shelterSm) * 0.00005
            if i & 15 == 0 {
                windA = 1 - exp(-2 * .pi * (280 + 700 * ws) * (1 - 0.35 * shelterSm) / sampleRate)     // F09.4: the corner rides the gust (and darkens in a lee); two gentle poles, no resonance
                windAmp = windGain * AmbienceSynth.windUnit * pow(10, (AmbienceSynth.windLullDB + (AmbienceSynth.windGustDB - AmbienceSynth.windLullDB) * pow(ws, 0.9)) / 20) * (1 - 0.45 * shelterSm)
            }
            // The turbulence envelope (shared by both ears): two low-passed noises, normalised to unit deviation, make a mean-square-preserving gamma-like gain that never repeats.
            turbRng ^= turbRng << 13; turbRng ^= turbRng >> 17; turbRng ^= turbRng << 5
            let tw = Float(Int32(bitPattern: turbRng)) / Float(Int32.max)
            turbFast += turbFastA * (tw - turbFast); turbSlow += turbSlowA * (tw - turbSlow)
            let g1 = max(0.3, 1 + 0.15 * turbFast * turbFastScale), g2 = max(0.5, 1 + 0.05 * turbSlow * turbSlowScale)
            let turbulence = g1 * g1 / 1.1 * g2
            // Surf (F02 A1): discrete waves from SurfWaves (a swash, a crest, a drain, a quiet gap), evaluated every 32 samples and smoothed. Far inland the waves
            // give way to a slow smooth swell (lower level and darker, by the level law and the air-absorption cutoff, not by adding sub-bass).
            if i & 31 == 0 { waveNow = SurfWaves.state(time: t); swellNow = SurfWaves.farSwell(time: t) }
            waveSm.body += (waveNow.body - waveSm.body) * 0.02; waveSm.hiss += (waveNow.hiss - waveSm.hiss) * 0.02
            waveSm.cutoff += (waveNow.cutoff - waveSm.cutoff) * 0.02; waveSm.sweep += (waveNow.sweep - waveSm.sweep) * 0.01
            let far = farSmooth
            let env = max(0.04, (1 - far) * min(waveSm.body, 1) + far * (0.12 + 0.88 * swellNow))
            let sweepPan = 0.35 * waveSm.sweep * (1 - far)                  // each wave travels along the shore
            var out = [Float](repeating: 0, count: 2)
            for ch in 0..<2 {
                // --- wind (F09.4): pink turbulence with nothing under 90 Hz, a gentle two-pole low-pass whose corner rides the gust, an irregular turbulence envelope, and a faint high rustle
                // where there is grass or leaf. No resonance anywhere: a narrow band is a boiling kettle, and a low hum is a sine wave on a laptop's speakers.
                let w = white(ch)
                windPink[ch][0] = 0.99765 * windPink[ch][0] + w * 0.0990460; windPink[ch][1] = 0.96300 * windPink[ch][1] + w * 0.2965164; windPink[ch][2] = 0.57000 * windPink[ch][2] + w * 1.0526913
                let pink = (windPink[ch][0] + windPink[ch][1] + windPink[ch][2] + w * 0.1848) * 0.11
                windHP[ch] += hpA * (pink - windHP[ch])
                let hp1 = pink - windHP[ch]
                windHP2[ch] += hpA * (hp1 - windHP2[ch])
                let shaped = hp1 - windHP2[ch]                                                 // two poles: next to nothing under 90 Hz
                windLP1[ch] += windA * (shaped - windLP1[ch]); windLP2[ch] += windA * (windLP1[ch] - windLP2[ch])
                let wr = white(ch)                                                            // its own noise: independent of the body
                rustleA[ch] += 0.35 * (wr - rustleA[ch]); rustleB[ch] += 0.15 * (wr - rustleB[ch])
                let rustle = (rustleA[ch] - rustleB[ch]) * ws * vegetation * 0.8
                let windOut = windLP2[ch] * turbulence * windAmp + rustle * windAmp * (AmbienceSynth.rustleUnit / AmbienceSynth.windUnit)

                // --- surf. The two channels have independent noise, so the wash has width.
                brown[ch] = 0.997 * brown[ch] + 0.03 * white(ch)
                // Body: two cascaded one-pole low-passes (12 dB/oct). The cutoff stays under 1 kHz: real surf is a low-mid wash, and the bright hiss of a high
                // cutoff is exactly what sounds like static. As a wave drains back its low-pass falls (waveSm.cutoff).
                let sc = (260 + 700 * env) * (0.4 + 0.6 * waveSm.cutoff)
                let sa = 1 - exp(-2 * .pi * sc / sampleRate)
                surfLP1[ch] += sa * (brown[ch] * 2.2 - surfLP1[ch])
                surfLP2[ch] += sa * (surfLP1[ch] - surfLP2[ch])
                // Rumble: the sub-bass of mass moving (not raised with distance: far away the sea is quieter, never boomier).
                surfRumble[ch] += 0.012 * (brown[ch] * 3.0 - surfRumble[ch])
                // Foam fizz: a narrow, quiet band (about 1.2-3 kHz), only at the crest of each wave.
                let fw = white(ch)
                fizzA[ch] += 0.35 * (fw - fizzA[ch]); fizzB[ch] += 0.15 * (fw - fizzB[ch])
                let fizz = (fizzA[ch] - fizzB[ch]) * waveSm.hiss * 0.14 * (1 - far)
                let body = surfLP2[ch] * (0.15 + 0.85 * env) * 2.6
                let rumble = surfRumble[ch] * env * env * 1.1
                var surfOut = (body + rumble + fizz) * surf * 0.42
                // A hill between you and the sea muffles the surf (one-pole low-pass, 8 kHz open down to ~400 Hz behind a ridge) and
                // thins it; the surf is placed left or right toward the nearest shore.
                let muffleCut = min(8000 - 7750 * occlusionSmooth, airSmooth)           // a hill and the distance (air absorption) both darken the surf
                surfMuffle[ch] += (1 - exp(-2 * .pi * muffleCut / sampleRate)) * (surfOut - surfMuffle[ch])
                surfOut = surfMuffle[ch] * (1 - 0.4 * occlusionSmooth) * (1 + (ch == 0 ? -0.55 : 0.55) * max(-1, min(1, panSmooth + sweepPan)))
                out[ch] = windOut + surfOut
            }

            // --- the pad: sustained notes from this world's score, each crossfading in and out over several seconds (a note that stays in the next chord just stays)
            if i & 2047 == 0 {
                let c = padScore.chord(at: td)
                if c.number != padChord {
                    padChord = c.number
                    for k in 0..<padVoices.count { padVoices[k].target = c.notes.contains { abs($0 - padVoices[k].hz) < 0.01 } ? 1 : 0 }
                    for n in c.notes where !padVoices.contains(where: { abs($0.hz - n) < 0.01 && $0.target > 0 }) { padVoices.append(PadVoice(hz: n, level: 0, target: 1)) }
                }
            }
            padSm += (padGain - padSm) * 0.00005
            var pad: Float = 0
            if padSm > 1e-5 || !padVoices.isEmpty {
                let tau = 1 / (4.0 * sampleRate)                                                  // about a 4 s time constant: long attacks and releases
                for k in 0..<padVoices.count {
                    padVoices[k].level += (padVoices[k].target - padVoices[k].level) * tau
                    let v = padVoices[k]
                    if v.level < 1e-4 { continue }
                    let w = 2 * Float.pi * v.hz / sampleRate
                    padVoices[k].p1 += w; padVoices[k].p2 += w * 1.0017; padVoices[k].p3 += w * 0.9980        // a slow chorus: +3 and -3 cents
                    if padVoices[k].p1 > 2 * .pi { padVoices[k].p1 -= 2 * .pi }
                    if padVoices[k].p2 > 2 * .pi { padVoices[k].p2 -= 2 * .pi }
                    if padVoices[k].p3 > 2 * .pi { padVoices[k].p3 -= 2 * .pi }
                    let breathe = 0.85 + 0.15 * sin(t * (0.09 + 0.013 * Float(k)) + Float(k))
                    pad += (sin(padVoices[k].p1) + 0.8 * sin(padVoices[k].p2) + 0.8 * sin(padVoices[k].p3) + 0.12 * sin(2 * padVoices[k].p1)) * v.level * breathe
                }
                padVoices.removeAll { $0.target == 0 && $0.level < 1e-4 }
                pad *= padSm * AmbienceSynth.padUnit
            }
            out[0] += pad; out[1] += pad

            // --- water against the legs: a low wash while wading (louder with depth and speed), a quiet lap while standing; both exactly silent out of the water
            dragSm += (waterDrag - dragSm) * 0.0008; lapSm += (waterLap - lapSm) * 0.0004
            var waterL: Float = 0, waterR: Float = 0
            if dragSm > 1e-4 || lapSm > 1e-4 || washBubbles.isActive {
                // F03 A4 (#49: "like shag carpet"): the wash is a sparse stream of bubbles (3.26 / r Hz, 5-30 ms, rising a little), a few to a few tens a second with depth and speed;
                // standing in the water, a slow trickle of the same. No filtered noise.
                let rate = (dragSm > 1e-4 ? 4 + 40 * dragSm : 0) + (lapSm > 1e-4 ? 1.2 * lapSm : 0)
                let wb = washBubbles.next(washRate: rate, washLevel: 0.35 + 0.45 * min(1, dragSm))
                waterL = wb.0; waterR = wb.1
            }
            out[0] += waterL; out[1] += waterR

            // --- footsteps: impact + body + grains per surface (see Footsteps.swift)
            let (stepL, stepR) = feet.render(dt: dt)
            // --- stone drone (mono, centred, quiet): two slightly detuned sines + a soft octave per voice
            var drone: Float = 0
            if droneGain[0] > 1e-4 || droneGain[1] > 1e-4 || droneGain[2] > 1e-4 || droneThirdGain > 1e-4 || droneTarget[0] + droneTarget[1] + droneTarget[2] > 0 {
                let bloomOn: Float = droneBloomLeft > 0 ? 1 : 0
                for v in 0..<3 {
                    let rate: Float = droneTarget[v] > droneGain[v] ? 0.00006 : 0.00012           // slow in (~0.4 s), slower out
                    droneGain[v] += (droneTarget[v] * (droneBloomLeft > 0 ? 1.5 : 1) - droneGain[v]) * (droneSour > 0 ? 0.0004 : rate)
                    if droneGain[v] > 1e-5 {
                        // F09.4 (#92): sour = sliding flat. The phase is the steady one (f0 * time) PLUS the integral of the slide (f - f0), never (f0 * (1 - slide)) * time: that product's
                        // instantaneous frequency is off by f0 * time * dSlide/dt, which grows with the play time (at ten minutes a 1.6 s slide of 1.8 % swept thousands of hertz).
                        let f0 = Double(AmbienceSynth.droneHz[v])
                        droneExtra[v] += 2 * Double.pi * f0 * Double(-0.018 * droneSour) * Double(dt)
                        let ph = 2 * Double.pi * f0 * td + droneExtra[v]
                        let s1 = Float(sin(ph) + sin(ph * 1.0007 + 0.4) + 0.25 * sin(2 * ph))
                        drone += s1 * 0.5 * droneGain[v] * 0.12
                    }
                }
                droneThirdGain += (bloomOn - droneThirdGain) * 0.00005
                if droneThirdGain > 1e-5 { drone += Float(sin(2 * Double.pi * Double(AmbienceSynth.droneThirdHz) * td)) * droneThirdGain * 0.08 }
                if droneSour > 0 { droneSour = max(0, droneSour - dt / 1.6) }
                if droneBloomLeft > 0 {
                    droneBloomLeft -= dt
                    if droneBloomLeft <= 0 { droneLock.lock(); droneTarget = [0, 0, 0]; droneLock.unlock() }   // release after the bloom
                }
            }
            out[0] += drone; out[1] += drone

            // --- sonic landmarks: stone hums, the lit lighthouse's tone, wind singing round the gallery (all quiet, all located)
            humSmooth += (humGain - humSmooth) * 0.0006
            gallerySmooth += (galleryGain - gallerySmooth) * 0.0006
            var lmL: Float = 0, lmR: Float = 0
            if humSmooth.max() > 1e-4 || gallerySmooth > 1e-4 {
                for v in 0..<3 where humSmooth[v] > 1e-4 {
                    let f = ToneTable.stoneHz[v] * 0.5
                    let trem = 0.75 + 0.25 * sin(t * (0.21 + 0.05 * Float(v)) + Float(v))
                    let s = Float(sin(2 * Double.pi * Double(f) * td) + 0.35 * sin(2 * Double.pi * Double(f) * 2.003 * td + 1)) * humSmooth[v] * trem * 0.022
                    let pn = humPan[v]; lmL += s * (1 - pn) * 0.5 * 1.4; lmR += s * (1 + pn) * 0.5 * 1.4
                }
                if humSmooth.w > 1e-4 {         // the lit lighthouse: a slow open fifth, D3 + A3, with a gentle vibrato
                    // F09.4 (#92: "the tones go out of tune ... as we approach the lighthouse"): the vibrato multiplied the ABSOLUTE time (f * (1 + 0.002 sin 0.7t) * t), so its instantaneous frequency
                    // was off by f * t * 0.0014 cos 0.7t: the longer the game had run, the wider the swing (about a fifth after ten minutes). Now the vibrato is integrated into a bounded phase offset
                    // and cut to 0.04 % (under 1 cent peak), so the lit lighthouse's D3 + A3 stay within 3 cents of the stones' tones at any play time.
                    let vibRate = Double(0.0004 * sin(t * 0.7))
                    let f1 = Double(ToneTable.stoneHz[0] * 0.5), f2 = Double(ToneTable.stoneHz[1] * 0.5)
                    lhExtra.0 += 2 * Double.pi * f1 * vibRate * Double(dt); lhExtra.1 += 2 * Double.pi * f2 * vibRate * Double(dt)
                    let s = Float(sin(2 * Double.pi * f1 * td + lhExtra.0) + 0.7 * sin(2 * Double.pi * f2 * td + lhExtra.1 + 0.5)) * humSmooth.w * 0.028
                    let pn = humPan.w; lmL += s * (1 - pn) * 0.5 * 1.4; lmR += s * (1 + pn) * 0.5 * 1.4
                }
                if gallerySmooth > 1e-4 {       // wind round the gallery: a soft, broad band of noise (Q 1.5) whose centre rides the gust, never a pure tone
                    let f = 2 * sin(.pi * (520 + 260 * ws) / sampleRate)
                    gallLow += f * gallBand; let hi = whistleNoise() * 0.5 - gallLow - gallBand / 1.5; gallBand += f * hi
                    let s = gallBand * gallerySmooth * ws * ws * windGain * 0.12
                    lmL += s * 0.7; lmR += s * 0.7
                }
            }
            out[0] += lmL; out[1] += lmR

            // --- chimes (through the reverb) and the causeway rumble
            var bellL: Float = 0, bellR: Float = 0, buoySum: Float = 0
            for k in 0..<chimes.count {
                var v = chimes[k]
                if v.delay > 0 { v.delay -= dt; chimes[k] = v; continue }
                var sum: Float = 0
                for p in v.partials {
                    let e = exp(-v.age / p.decay)
                    if e > 0.001 { sum += sin(2 * .pi * v.f0 * p.ratio * v.age) * p.gain * e }
                }
                sum *= v.gain
                if v.attack > 0 { sum *= min(1, v.age / v.attack) }
                if v.positional { buoySum += sum } else { bellL += sum * (0.5 - 0.5 * v.pan); bellR += sum * (0.5 + 0.5 * v.pan) }
                v.age += dt
                chimes[k] = v
            }
            chimes.removeAll { $0.delay <= 0 && $0.age > $0.partials[0].decay * 3 }
            // The buoy, placed (see `buoyPanSm`): its own smoothing (about 30 ms) so a turn of the head sweeps it round without a zipper.
            let sm: Float = 1 - exp(-1 / (0.03 * sampleRate))
            buoyPanSm += (buoyPan - buoyPanSm) * sm; buoyGainSm += (buoyGain - buoyGainSm) * sm; buoyFrontSm += (buoyFront - buoyFrontSm) * sm
            itdBuf[itdIdx] = buoySum * buoyGainSm
            var buoyL: Float = 0, buoyR: Float = 0
            do {
                let mono = itdBuf[itdIdx], side = abs(buoyPanSm)
                let theta = (buoyPanSm * 0.5 + 0.5) * Float.pi / 2
                var gl = cos(theta) * 1.4142 * 0.5, gr = sin(theta) * 1.4142 * 0.5
                let delaySamples = 0.00063 * sampleRate * side
                let di = Int(delaySamples), df = delaySamples - Float(di)
                let d0 = itdBuf[(itdIdx - di + 128 * 2) % 128], d1 = itdBuf[(itdIdx - di - 1 + 128 * 2) % 128]
                let delayed = d0 * (1 - df) + d1 * df
                let farCut = 9000 - 7200 * side
                farLP += (1 - exp(-2 * .pi * farCut / sampleRate)) * (delayed - farLP)
                if buoyPanSm > 0 { gl *= (1 - 0.35 * side); buoyL = farLP * gl; buoyR = mono * gr }        // the bell is on the right: the left ear is the far one
                else { gr *= (1 - 0.35 * side); buoyR = farLP * gr; buoyL = mono * gl }
                let behind = max(0, -buoyFrontSm)                                                        // dull when it is behind (the ear's folds shade it)
                if behind > 0.001 {
                    let c = 1 - exp(-2 * .pi * (9000 - 8300 * behind) / sampleRate)          // F12.3: down to 700 Hz (was 2.2 kHz): the harmonic bell ends at 2 kHz, the old one went on to 3.5
                    backLPL += c * (buoyL - backLPL); backLPR += c * (buoyR - backLPR)
                    buoyL = buoyL * (1 - behind) + backLPL * behind; buoyR = buoyR * (1 - behind) + backLPR * behind
                } else { backLPL = buoyL; backLPR = buoyR }
                itdIdx = (itdIdx + 1) % 128
            }
            let (rl, rr) = reverb.process(left: bellL + buoyL * 0.33 + feet.sendL * AmbienceSynth.stepMix, right: bellR + buoyR * 0.33 + feet.sendR * AmbienceSynth.stepMix)
            // Ducking: while a chime rings, the wind and surf (and the drone, hums) make way for it by up to 35 %.
            let level = max(abs(bellL) + abs(buoyL), abs(bellR) + abs(buoyR))
            chimeFollow += (level > chimeFollow ? 0.01 : 0.00006) * (level - chimeFollow)       // fast attack, ~0.4 s release
            duckAmount = 0.35 * min(chimeFollow * 14, 1)
            var rumble: Float = 0
            if rumbleLeft > 0 {
                rumbleBrown = 0.998 * rumbleBrown + 0.04 * white(0)
                rumbleLP += 0.012 * (rumbleBrown * 6 - rumbleLP)
                let e = min(1, (5.5 - rumbleLeft) / 0.6) * min(1, rumbleLeft / 1.2)
                rumble = rumbleLP * e * 1.6
                rumbleLeft -= dt
            }
            marginSm += (marginPressure - marginSm) * (1 / sampleRate)
            if marginSm > 0.001 {
                if i & 63 == 0 { marginCoef = 1 - exp(-2 * .pi * (12000 - 9500 * marginSm) / sampleRate) }
                marginLP[0] += marginCoef * (out[0] - marginLP[0]); marginLP[1] += marginCoef * (out[1] - marginLP[1])
                out[0] = marginLP[0]; out[1] = marginLP[1]
            } else { marginLP[0] = out[0]; marginLP[1] = out[1] }
            out[0] = out[0] * (1 - duckAmount) + bellL + buoyL + rl * 0.4 + rumble
            out[1] = out[1] * (1 - duckAmount) + bellR + buoyR + rr * 0.4 + rumble
            let slideOut = slide.next(speed: slideSpeed, gravel: slideGravel)                 // the gravel slide (F03 A3): silent unless slipping
            out[0] += slideOut; out[1] += slideOut
            if !foleyVoices.isEmpty {                                                       // one-shot buffers (F03): the door, ...
                for k in foleyVoices.indices {
                    var v = foleyVoices[k]
                    if v.pos < v.buf.count { let x = v.buf[v.pos] * v.gain; out[0] += x * (0.5 - 0.5 * v.pan); out[1] += x * (0.5 + 0.5 * v.pan); v.pos += 1 }
                    foleyVoices[k] = v
                }
                foleyVoices.removeAll { $0.pos >= $0.buf.count }
            }

            // Soft clip: tanh keeps any pile-up of sounds from ever hard-clipping the speakers.
            left[i] = tanh((out[0] + stepL * AmbienceSynth.stepMix) * m)
            right[i] = tanh((out[1] + stepR * AmbienceSynth.stepMix) * m)
            time += 1.0 / Double(sampleRate)
        }
    }
}
