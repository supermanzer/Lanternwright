import AVFoundation

/// Connects `AmbienceSynth` to the speakers and drives its parameters from the game state.
final class AudioEngine {
    let synth: AmbienceSynth
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private var lastUpdate = 0.0
    private var treeCover: Float = 0                // F09.4: trunks close by (leaves hiss in the wind), refreshed with the slow tick
    /// S04.4: the Tide Archive's layers, mixed in after the main synth (Audio/ArchiveAudio.swift).
    let archive: ArchiveAudio
    private var water = WaterContact()
    private var lastFootfalls = 0
    private var buoyStrikes = 0
    private var buoyNext: Double = 0

    init() {
        // Match the synth to the hardware rate so no resampling is needed (44100 if there is no device).
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        synth = AmbienceSynth(sampleRate: rate > 0 ? Float(rate) : 44100)
        archive = ArchiveAudio(sampleRate: rate > 0 ? Float(rate) : 44100)
    }

    /// Returns false (and stays silent) if there is no usable audio device. The game must not depend on sound.
    @discardableResult
    func start() -> Bool {
        let sr = Double(engine.outputNode.outputFormat(forBus: 0).sampleRate)
        guard sr > 0, let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { return false }
        let synth = self.synth, archive = self.archive
        let node = AVAudioSourceNode(format: format) { _, _, frames, abl in
            let buffers = UnsafeMutableAudioBufferListPointer(abl)
            guard buffers.count >= 2,
                  let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            synth.render(frames: Int(frames), left: l, right: r)
            archive.render(frames: Int(frames), left: l, right: r, master: synth.master)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        source = node
        do { try engine.start(); return true } catch {
            FileHandle.standardError.write(Data("audio disabled: \(error)\n".utf8))
            return false
        }
    }

    /// React to a game event (a chime, the causeway rumble).
    func handle(_ event: GameEvent) {
        switch event {
        case .doorTry(let s): synth.doorStrength = s
        case .chime(let kind): synth.play(kind)
        case .answerPhrase: synth.play(.answer)
        case .drone(let i, let on): synth.setDrone(i, on: on)
        case .droneSour: synth.sourDrone()
        case .droneBloom: synth.bloomDrone()
        case .sluice(let k, let opening): archive.handle(.sluice(k, opening: opening))
        case .forkTone(let k, let on): archive.handle(.fork(k, on: on))
        case .bell(let k, let sour): archive.handle(.bell(k, sour: sour))
        case .orreryTick(let k, let gain): archive.handle(.tick(k, gain: gain))
        case .dormant: archive.handle(.dormant)                                  // B7 (Q103), A10's voice
        case .collar(let armHere): archive.handle(.collar(armHere: armHere))      // B7 (Q104), A10's voice
        default: break
        }
    }

    /// The wind the listener is standing in, 0...1: the shared field at the feet and the GAME's clock (the same inputs the grass and trees get, so a gust you see
    /// is the gust you hear). Static so the selftests can drive exactly what the engine drives.
    static func windInput(game: Game) -> Float { Wind.strength(at: game.player.position, time: game.time) }
    /// How much grass is underfoot (the wind only rustles where there is something to rustle).
    static func vegetationInput(game: Game, treeCover: Float = 0) -> Float { max(game.surfaceMix.mix[StepMaterial.grass.rawValue], 0.8 * treeCover) }

    /// The slide (F03 A3): how fast the ground is giving way under the player, and how stony it is (anything that is not grass). Static so the selftests drive what the engine drives.
    static func feedSlide(into synth: AmbienceSynth, game: Game) {
        synth.slideSpeed = game.player.slipAmount
        let grass = game.surfaceMix.mix[StepMaterial.grass.rawValue]
        synth.slideGravel = 1 - 0.85 * grass
    }

    /// F09.4 (#108): how much splash a footfall carries. In the Archive it is decided by the DEPTH of water at the foot first, whatever the floor is (ankle = a splash joining the stone's step, shin = a full wade):
    /// 0 dry, about half at 4 cm, all of it from 8 cm. Elsewhere it is the scene's own ground against the waterline, as before.
    static func stepSplash(game: Game) -> Float {
        game.archiveActive ? stepSplash(depth: game.archiveWaterDepth) : smoothstep(0.08, -0.25, game.waterGroundHeight)
    }
    static func stepSplash(depth: Float) -> Float { smoothstep(0.005, 0.08, depth) }

    /// Water contact every frame (F02 A5): events once per entry and exit, and the wash and lap levels. Static so the selftests drive what the engine drives.
    static func feedWater(_ water: inout WaterContact, into synth: AmbienceSynth, game: Game) {
        let p = game.player.position
        let speed = game.player.speed
        if let e = water.update(groundY: game.waterGroundHeight, speed: speed) { synth.waterEvent(e) }
        synth.waterDrag = water.drag(speed: speed); synth.waterLap = water.lap(speed: speed)
    }

    /// Called every frame; does real work about 8 times a second (the wind is fed every frame).
    func update(now: Double, game: Game) {
        archive.setInputs(ArchiveAudio.inputs(game: game))
        synth.windStrength = AudioEngine.windInput(game: game)
        synth.marginPressure = game.player.marginPressure
        AudioEngine.feedWater(&water, into: synth, game: game)
        synth.vegetation = AudioEngine.vegetationInput(game: game, treeCover: treeCover)
        AudioEngine.feedSlide(into: synth, game: game)
        if game.footfalls != lastFootfalls {
            lastFootfalls = game.footfalls
            synth.stepSurface = game.currentSurface
            let under = game.surfaceMix
            synth.stepMix = under.mix; synth.stepPebble = under.pebble; synth.stepPlank = game.currentPlank; synth.stepHollow = game.currentHollowness
            synth.stepSplash = AudioEngine.stepSplash(game: game)
            if game.archiveActive && game.archiveFloor == .grating { archive.handle(.grate(run: game.lastFootWasRun)) }          // S04.4b: the brass grating rings under the boot
            synth.stepRun = game.lastFootWasRun
            synth.stepPan = game.footfalls % 2 == 0 ? -0.3 : 0.3      // alternate feet
            synth.stepCounter += 1
        }
        guard now - lastUpdate > 0.125 else { return }
        lastUpdate = now
        // In the Glass Wood the breeze sets the crystal trees shimmering now and then (about once every 8 s).
        if game.world == .glassWood && Float.random(in: 0..<1) < 0.125 / 8 { synth.play(.glassAmbient) }
        let p = game.player.position
        let sc = game.scene
        let amb = AudioSpace.ambient(at: p, ground: { sc.groundHeight(x: $0, z: $1) })
        synth.windGain = amb.windGain
        synth.windShelter = AudioSpace.windShelter(at: p, ground: { sc.groundHeight(x: $0, z: $1) })
        treeCover = AudioSpace.treeCover(at: p, colliders: sc.colliders.cylinders)
        let space = AudioSpace.read(listener: p, yaw: game.player.yaw, ground: { sc.groundHeight(x: $0, z: $1) })
        synth.reverbSeconds = AudioSpace.reverbTime(openness: space.openness)
        synth.surfPan = space.surfPan; synth.surfOcclusion = space.surfOcclusion
        // Surf as a line source: every shoreline direction in view contributes with an inverse-square-ish law, the air darkens it with distance, and far
        // inland it is a slow low swell (AudioSpace.surfField).
        synth.surfGain = amb.surfGain * (game.world == .twoLamps ? 0.12 : 1)          // F13: water on every side, and no surf
        synth.padScore = PadScore.score(for: game.world)
        synth.softIsland = game.world == .glassWood
        synth.padGain = AudioSpace.padLevel(shoreDistance: amb.shoreDistance)
        synth.surfFar = amb.surfFar; synth.surfAirCutoff = amb.surfAirCutoff
        // Sonic landmarks: where each source is relative to the listener.
        let lv = SonicLandmarks.levels(listener: p, yaw: game.player.yaw, world: game.world, lighthouseLit: game.state.has("lighthouseLit"))
        synth.humGain = lv.hum; synth.humPan = lv.humPan
        synth.buoyGain = lv.buoy; synth.buoyPan = lv.buoyPan; synth.buoyFront = lv.buoyFront
        synth.galleryGain = lv.gallery
        if game.world == .twoLamps {          // F13: the far bell is this world's one placed sound, as loud as it swings (the puzzle strikes it)
            let b = SIMD3(LampsLayout.bell.x, LampsLayout.bellPivot, LampsLayout.bell.y), near = 1 / (1 + simd_length(p - b) / 40)
            synth.buoyGain = 1.3 * (game.lamps?.swing ?? 0) * near
            synth.buoyPan = SonicLandmarks.pan(listener: p, yaw: game.player.yaw, source: b); synth.buoyFront = SonicLandmarks.front(listener: p, yaw: game.player.yaw, source: b)
        }
        if game.world == .varrow && now >= buoyNext {
            if buoyNext > 0 { synth.play(.buoy) }
            buoyNext = now + Double(SonicLandmarks.buoyInterval(strike: buoyStrikes)); buoyStrikes += 1
        }
    }
}
