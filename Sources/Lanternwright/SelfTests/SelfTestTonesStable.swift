import Foundation
import Metal
import simd

/// F09.4 (#92: "the tones go out of tune after the initial ring as we approach the lighthouse"): the lit lighthouse's tone and the stone drone are pitch-stable at any play time.
/// The fault was a phase of the form `f * (1 + a sin wt) * t` with t the synth's absolute clock: its instantaneous frequency is off by f * t * a w cos wt, so the swing grew with the play
/// time (the user's note was at 933 s). A render that starts at t = 0 cannot see that, so these start the clock at 1000 s and later, and the mutation check runs the old formula.
extension SelfTestRunner {
    /// Frequency stability of a tone in `x` at nominal `f`: the worst departure in cents between consecutive 0.5 s Hann windows (lock-in), and the weakest window's amplitude over the strongest's.
    static func toneDrift(_ x: [Float], sr: Float, f: Float) -> (maxCents: Float, ampRatio: Float) {
        let n = Int(0.5 * sr)
        var hann = [Double](repeating: 0, count: n); var wsum = 0.0
        for i in 0..<n { hann[i] = 0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(n)); wsum += hann[i] }
        var phases: [Double] = [], amps: [Double] = []
        var k = 0
        while (k + 1) * n <= x.count {
            var re = 0.0, im = 0.0
            for i in 0..<n {
                let abs = k * n + i, a = 2 * Double.pi * Double(f) * Double(abs) / Double(sr)
                re += Double(x[abs]) * hann[i] * cos(a); im -= Double(x[abs]) * hann[i] * sin(a)
            }
            phases.append(atan2(im, re)); amps.append((re * re + im * im).squareRoot() * 2 / wsum)
            k += 1
        }
        var worst: Float = 0
        for j in 1..<phases.count {
            var d = phases[j] - phases[j - 1]
            while d > Double.pi { d -= 2 * Double.pi }; while d < -Double.pi { d += 2 * Double.pi }
            let df = d / (2 * Double.pi * 0.5)
            worst = max(worst, Float(abs(1200 * log2(1 + df / Double(f)))))
        }
        return (worst, Float((amps.min() ?? 0) / max(amps.max() ?? 1, 1e-12)))
    }

    func runTonesStable() {
        guard name == "all" || name == "tones" else { return }
        runConsonance()
        let sr: Float = 44100
        let lhPos = Layout.lighthouse + SIMD3<Float>(0, 26, 0)
        func renderLighthouse(start: Double, distances: [Float], secondsEach: Float) -> [Float] {
            let s = AmbienceSynth(sampleRate: sr)
            s.windGain = 0; s.surfGain = 0; s.padGain = 0; s.master = 1
            s.setClock(seconds: start)
            var out: [Float] = []
            var l = [Float](repeating: 0, count: 1024), r = [Float](repeating: 0, count: 1024)
            for d in distances {
                // The levels the engine computes for a listener d metres from the lighthouse (the listener WALKS: the level, the pan and the phase of the world all move).
                let lv = SonicLandmarks.levels(listener: lhPos + SIMD3(d, -26, 0), yaw: 0, world: .varrow, lighthouseLit: true)
                s.humGain = SIMD4(0, 0, 0, lv.hum.w); s.humPan = SIMD4(0, 0, 0, lv.humPan.w)
                for _ in 0..<Int(secondsEach * sr) / 1024 {
                    l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in s.render(frames: 1024, left: lp.baseAddress!, right: rp.baseAddress!) } }
                    for k in 0..<1024 { out.append(0.5 * (l[k] + r[k])) }
                }
            }
            return out
        }
        let d3 = ToneTable.stoneHz[0] * 0.5, a3 = ToneTable.stoneHz[1] * 0.5
        let dists: [Float] = [300, 150, 60, 25, 8]
        for start in [0.0, 600.0, 1000.0, 5000.0] {
            let x = renderLighthouse(start: start, distances: dists, secondsEach: 3)
            let a = Self.toneDrift(x, sr: sr, f: d3), b = Self.toneDrift(x, sr: sr, f: a3)
            // Level changes between the distances change the amplitude but not the pitch; the window straddling a step is skipped by looking at the pitch only.
            check(a.maxCents < 3 && b.maxCents < 3, "tones: the lit lighthouse's D3 and A3 stay within 3 cents at five distances (300 to 8 m) with the synth clock at \(Int(start)) s (worst \(String(format: "%.2f", a.maxCents)) and \(String(format: "%.2f", b.maxCents)) cents)")
        }
        // Mutation: the formula as it was (vibrato multiplying the absolute clock) must be caught by the same measurement.
        do {
            let t0 = 1000.0
            var x: [Float] = []
            for i in 0..<Int(15 * sr) {
                let td = t0 + Double(i) / Double(sr), t = Float(td)
                let vib = 1 + 0.002 * sin(t * 0.7)
                x.append(Float(sin(2 * Double.pi * Double(d3 * vib) * td) + 0.7 * sin(2 * Double.pi * Double(a3 * vib) * td + 0.5)) * 0.03)
            }
            let a = Self.toneDrift(x, sr: sr, f: d3)
            check(a.maxCents > 3 || a.ampRatio < 0.5, "tones: mutation: the old formula at 1000 s is caught by the measurement (drift \(String(format: "%.0f", a.maxCents)) cents, amplitude ratio \(String(format: "%.2f", a.ampRatio)))")
        }
        // The stone drone's sour slide (a wrong strike): it slides at most 1.8 % (31 cents) flat and then is exactly in tune again; late in the game too.
        for start in [0.0, 1000.0] {
            let s = AmbienceSynth(sampleRate: sr)
            s.windGain = 0; s.surfGain = 0; s.padGain = 0; s.master = 1
            s.setClock(seconds: start)
            s.setDrone(0, on: true)
            var l = [Float](repeating: 0, count: 1024), r = [Float](repeating: 0, count: 1024)
            func block() -> [Float] { l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in s.render(frames: 1024, left: lp.baseAddress!, right: rp.baseAddress!) } }; return (0..<1024).map { 0.5 * (l[$0] + r[$0]) } }
            for _ in 0..<(Int(4 * sr) / 1024) { _ = block() }                                   // let it come up
            s.sourDrone(); s.setDrone(0, on: true)                                              // the wrong strike, with the voice kept sounding to measure it
            var slide: [Float] = [], after: [Float] = []
            for _ in 0..<(Int(2.5 * sr) / 1024) { slide += block() }
            for _ in 0..<(Int(6 * sr) / 1024) { after += block() }
            let during = Self.toneDrift(slide, sr: sr, f: ToneTable.droneHz[0] * 0.982), settled = Self.toneDrift(after, sr: sr, f: ToneTable.droneHz[0])
            check(settled.maxCents < 3, "tones: the drone is back within 3 cents once the sour slide has ended, with the clock at \(Int(start)) s (\(String(format: "%.2f", settled.maxCents)) cents, \(String(format: "%.0f", during.maxCents)) cents of drift while it slid)")
            // A slide of 31 cents keeps the energy in the tone's own neighbourhood (0.96 to 1.01 of the nominal); a chirp of thousands of hertz smears it over the whole spectrum.
            let f0 = ToneTable.droneHz[0]
            var near: Float = 0, rms2: Float = 0
            for v in slide { rms2 += v * v }
            let step = 0.001 * f0
            for k in 0...50 { near += FootstepAnalysis.power(slide, f0 * 0.96 + step * Float(k)) }
            // Parseval: the energy in a band is 2/N of the sum of |X|^2 over the band's bins (the bins here are `step` hertz apart, the transform's own are sr / N apart).
            let share = 2 * near * step * Float(slide.count) / sr / max(rms2, 1e-12)
            if name == "tones" { print("tones: slide energy near the tone: \(String(format: "%.3f", share)) (clock \(Int(start)) s)") }
            check(share > 0.5, "tones: during the slide the drone stays a tone (\(String(format: "%.2f", share)) of its energy within 0.96-1.01 of its pitch, not smeared by a chirp), with the clock at \(Int(start)) s")
        }
    }
}

/// F12.3 (#144-#146: "sometimes they do still shift to dissonance"): what sounds together agrees. The notes are read from the synth's own voices, the pad's score and the tone table, not from a list kept here.
/// `TONES_WAV_DIR=<dir> --selftest tones` also writes one WAV per chime and per island, so a person can compare two builds.
extension SelfTestRunner {
    static var allChimes: [ChimeKind] { (0..<64).compactMap { ChimeKind(rawValue: $0) } }

    /// The chimes each island can play (`AudioEngine`, the puzzles). The Wood has no buoy and no lamp's answer; the pillars and the shimmer are only there.
    static func chimes(on world: WorldKind) -> [ChimeKind] {
        let woodOnly: [ChimeKind] = [.glass0, .glass1, .glass2, .glass3, .glass4, .glassAmbient]
        return world == .glassWood ? allChimes.filter { $0 != .buoy && $0 != .answer } : allChimes.filter { !woodOnly.contains($0) }
    }

    private static func islandSynth(_ world: WorldKind) -> AmbienceSynth {
        let s = AmbienceSynth(sampleRate: 44100)
        s.softIsland = world == .glassWood; s.windGain = 0; s.surfGain = 0; s.master = 1; s.buoyGain = 0.8
        return s
    }

    /// Every note that can sound on an island, with who sounds it.
    static func islandNotes(_ world: WorldKind) -> [(hz: Float, from: String)] {
        let s = islandSynth(world)
        var notes: [(hz: Float, from: String)] = []
        for k in chimes(on: world) {
            for _ in 0..<(k == .glassAmbient ? 64 : 1) { notes += s.voicesForTest(k).map { ($0.hz, "\(k)") } }          // the shimmer picks one of its notes at random
        }
        notes += PadScore.score(for: world).chords.flatMap { $0 }.map { ($0, "pad") }
        notes += ToneTable.droneHz.map { ($0, "drone") } + [(ToneTable.droneThirdHz, "drone bloom")]                      // the stones' hums and the lit lighthouse are the drone's notes
        var seen = Set<String>()
        return notes.filter { seen.insert("\($0.hz) \($0.from)").inserted }.sorted { $0.hz < $1.hz }
    }

    static func noteName(_ hz: Float) -> String {
        let n = Int((12 * log2(hz / 440)).rounded()) + 69
        return ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"][n % 12] + "\(n / 12 - 1)"
    }

    private func runConsonance() {
        // Every partial of every chime that has a pitch is a whole multiple, 1 to 4, of its note.
        for world in [WorldKind.varrow, .glassWood] {
            let s = Self.islandSynth(world)
            for k in Self.chimes(on: world) {
                let ratios = s.voicesForTest(k).flatMap { $0.partials.map { $0.ratio } }
                if ratios.isEmpty { continue }                                       // the door, the lens ring and the rumble are noise
                check(ratios.allSatisfy { [1, 2, 3, 4].contains($0) }, "tones: \(world) \(k)'s partials are whole multiples of its note (\(Set(ratios).sorted()))")
            }
        }
        // No semitone (or major seventh) and no tritone between any two notes of an island, octaves folded.
        for world in [WorldKind.varrow, .glassWood] {
            let notes = Self.islandNotes(world)
            var sour: [String] = []
            for i in notes.indices { for j in notes.indices where j > i {
                let folded = (Int((12 * log2(notes[j].hz / notes[i].hz)).rounded()) % 12 + 12) % 12
                if [1, 6, 11].contains(folded) { sour.append("\(Self.noteName(notes[i].hz)) \(notes[i].from) / \(Self.noteName(notes[j].hz)) \(notes[j].from)") }
            } }
            let by = Dictionary(grouping: notes, by: { Self.noteName($0.hz) }).map { ($0.value[0].hz, "\($0.key) (\($0.value.map { $0.from }.joined(separator: ", ")))") }.sorted { $0.0 < $1.0 }.map { $0.1 }
            print("tones: \(world) can sound \(by.joined(separator: "; "))")
            check(sour.isEmpty, "tones: no semitone and no tritone between any two notes that can sound on \(world) (\(notes.count) notes; \(sour.count) sour pairs\(sour.isEmpty ? "" : ": " + sour.prefix(6).joined(separator: "; ")))")
        }
        // The pillars D, A, D ring an octave under their stones; the stone's own pitch is plainly in each: as struck, as heard over the first second (reverb and all), and still as it fades.
        // At the synth's own reverb, and at the chime ring's (open ground: the shortest there is), where the player stands.
        guard let device = MTLCreateSystemDefaultDevice() else { check(false, "tones: no Metal device"); return }
        let wood = GlassWood.build(device: device)
        let ring = AudioSpace.reverbTime(openness: AudioSpace.openness(at: GlassLayout.chimeRing, ground: { wood.groundHeight(x: $0, z: $1) }))
        for (k, stone) in [(ChimeKind.glass0, 0), (.glass2, 1), (.glass4, 2)] {
            let hz = ToneTable.stoneHz[stone]
            let v = Self.islandSynth(.glassWood).voicesForTest(k)[0]
            let struck = v.partials.filter { abs($0.ratio * v.hz - hz) < 0.1 }.reduce(0) { $0 + $1.gain } / v.partials[0].gain
            for reverb in [1.6, ring] {
                let x = Self.renderIsland([(0, k)], on: .glassWood, seconds: 3, reverb: reverb), mono = zip(x.l, x.r).map { 0.5 * ($0 + $1) }
                func heard(_ a: Float, _ b: Float) -> Float { let w = Array(mono[Int(a * 44100)..<Int(b * 44100)]); return (FootstepAnalysis.power(w, hz) / FootstepAnalysis.power(w, hz / 2)).squareRoot() }
                let all = [struck, heard(0, 1), heard(0, 0.5), heard(0.5, 1), heard(1, 1.5), heard(2, 2.5), heard(2.5, 3)]
                // The user accepted 0.52 for the A pillar at the ring (Q195): `chimegame` holds its note at twice the octave's power at 1.6 s, which leaves no room for 0.55 here.
                let floor: Float = k == .glass2 && reverb == ring ? 0.52 : 0.55
                check(all.allSatisfy { $0 >= floor }, "tones: pillar \(k) sounds its stone's own pitch (\(Self.noteName(hz))) at \(String(format: "%.2f", floor)) or more of its fundamental with a \(String(format: "%.1f", reverb)) s reverb: struck, first second, then half seconds from 0, 0.5, 1, 2, 2.5 s: \(all.map { String(format: "%.3f", $0) }.joined(separator: " "))")
            }
        }
        if let dir = ProcessInfo.processInfo.environment["TONES_WAV_DIR"] { dumpTones(to: dir) }
    }

    static func renderIsland(_ kind: ChimeKind, on world: WorldKind, seconds: Float) -> (l: [Float], r: [Float]) { renderIsland([(0, kind)], on: world, seconds: seconds) }
    static func renderIsland(_ strikes: [(at: Float, kind: ChimeKind)], on world: WorldKind, seconds: Float, pad: Float = 0, reverb: Float = 1.6) -> (l: [Float], r: [Float]) {
        let s = islandSynth(world), n = Int(seconds * 44100)
        s.padScore = PadScore.score(for: world); s.padGain = pad; s.reverbSeconds = reverb
        var l = [Float](repeating: 0, count: n), r = l, due = strikes[...]
        l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in
            var d = 0
            while d < n {
                while let next = due.first, next.at * 44100 <= Float(d) { s.play(next.kind); due.removeFirst() }
                let c = min(512, n - d); s.render(frames: c, left: lp.baseAddress! + d, right: rp.baseAddress! + d); d += c
            }
        } }
        return (l, r)
    }

    private func dumpTones(to dir: String) {
        func write(_ x: (l: [Float], r: [Float]), _ file: String) { do { try AudioDump.writeWAV(left: x.l, right: x.r, sampleRate: 44100, to: "\(dir)/\(file).wav") } catch { check(false, "tones: cannot write \(file).wav: \(error)") } }
        for world in [WorldKind.varrow, .glassWood] {
            let kinds = Self.chimes(on: world).filter { !Self.islandSynth(world).voicesForTest($0).isEmpty }
            for k in kinds { write(Self.renderIsland(k, on: world, seconds: 7), "\(world)-\(k)") }
            // All of them ringing into each other over the pad: where a sour pair is heard.
            write(Self.renderIsland(kinds.enumerated().map { (Float($0.offset) * 1.2, $0.element) }, on: world, seconds: Float(kinds.count) * 1.2 + 6, pad: 1), "\(world)-all-together")
        }
    }
}
