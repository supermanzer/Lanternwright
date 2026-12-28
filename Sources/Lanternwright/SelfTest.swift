import Foundation
import Metal
import simd

/// `--selftest [name]`: fast, headless checks that tasks extend with their own cases. The checks live in `SelfTests/`, grouped
/// by area (core, world, audio, game); each block keeps its own `name == ...` guard, so `--selftest <name>` still runs just it.
final class SelfTestRunner {
    let name: String
    let device: MTLDevice
    var ok = true
    init(name: String, device: MTLDevice) { self.name = name; self.device = device }
    func check(_ cond: Bool, _ label: String) {
        print("\(cond ? "PASS" : "FAIL")  \(label)")
        ok = ok && cond
    }
}

enum SelfTest {
    static func run(_ name: String, device: MTLDevice) -> Bool {
        let r = SelfTestRunner(name: name, device: device)
        let parts: [() -> Void] = [
            { r.runCore() }, { r.runWorld() }, { r.runAudio() }, { r.runGame() }, { r.runControls() }, { r.runApproach() },
            { r.runParallax() }, { r.runTAA() }, { r.runCollision() }, { r.runSteps() }, { r.runAmbience() }, { r.runSurf() },
            { r.runWind() }, { r.runPad() }, { r.runWater() }, { r.runHollowness() }, { r.runSplash() }, { r.runBots() },
            { r.runTrees() }, { r.runNeedles() }, { r.runFoley() }, { r.runGrassCoverage() }, { r.runGrassCull() }, { r.runStory() },
            { r.runGate() }, { r.runReturn() }, { r.runInterior() }, { r.runPlates() }, { r.runPortal() }, { r.runFork() },
            { r.runRouteWorld() }, { r.runShelfAndDome() }, { r.runTideArchive() }, { r.runTideWire() }, { r.runForkPrompts() }, { r.runArchiveWorld() },
            { r.runArchiveAudio() }, { r.runContradictions() }, { r.runGrassWalk() }, { r.runPages() }, { r.runShore() }, { r.runLook() },
            { r.runPace() }, { r.runNav() }, { r.runConfine() }, { r.runFraming() }, { r.runNavAudit() }, { r.runGuidance() },
            { r.runPassTimer() }, { r.runLayers() }, { r.runBanding() }, { r.runFrameGraph() }, { r.runShoreWater() }, { r.runLight() },
            { r.runMaterialNames() }, { r.runThinCoverage() }, { r.runVelocity() }, { r.runUpscale() }, { r.runMarginCue() }, { r.runBeamSignal() },
            { r.runDoorLeaf() }, { r.runInteriorLight() }, { r.runInteriorSteps() }, { r.runDoorway() }, { r.runWindowShafts() }, { r.runLanternChain() },
            { r.runAnswerPhrase() }, { r.runSwashCoherence() }, { r.runDryInsideWet() }, { r.runCausewayGrounded() }, { r.runDoorLevel() }, { r.runDoorHeavy() },
            { r.runBuoyPlacement() }, { r.runStepMix() }, { r.runShellClosed() }, { r.runPageFold() }, { r.runPagesSeated() }, { r.runTide() },
            { r.runTideOnScreen() }, { r.runArchiveProps() }, { r.runArchiveStory() }, { r.runArchiveWalk() }, { r.runLighthouseSeal() }, { r.runTonesStable() },
            { r.runShingle() }, { r.runWindVoice() }, { r.runSlide() }, { r.runArchiveSplash() }, { r.runLanternWalls() }, { r.runCorridorLOD() },
            { r.runInteractables() }, { r.runGuideLight() }, { r.runVarrowOpening() }, { r.runDrift() }, { r.runPuzzleGraph() }, { r.runGuideGates() },
            { r.runSluicePit() }, { r.runSeaDepth() }, { r.runLensLook() }, { r.runChargeMeter() }, { r.runReceiverGlow() }, { r.runSignalSight() },
            { r.runPlantedClues() }, { r.runIlseSite() }, { r.runOrenSite() }, { r.runVantage() }, { r.runTideMarks() }, { r.runPageArt() },
            { r.runIlseRoute() }, { r.runOrenRoute() }, { r.runNoKnowledge() }, { r.runPlateGlow() }, { r.runA10() }, { r.runB7() },
            { r.runColumns(device: device) }, { r.runColumnPuzzle() }, { r.runHonest() }, { r.runGrounded(device: device) }, { r.runCoplanar(device: device) }, { r.runBeams(device: device) },
            { r.runF12() }, { r.runTwoLamps() }, { r.runTwoLampsPlay(0) }, { r.runTwoLampsPlay(1) }, { r.runTwoLampsPlay(2) }, { r.runTwoLampsPlay(3) }, { r.runTwoLampsPlay(4) }, { r.runTwoLampsPlay(5) },
            { r.runTwoLampsFeel() }, { r.runDomeWay() }, { r.runForkMark() },
        ]
        // `SELFTEST_SHARD=i/n` runs every n-th part from the i-th (0-based): n processes with i = 0..<n run every check once, side by side (scripts/selftest-shards.sh).
        let shard = (ProcessInfo.processInfo.environment["SELFTEST_SHARD"] ?? "").split(separator: "/").compactMap { Int($0) }
        if shard.count == 2, !(0..<shard[1]).contains(shard[0]) { r.check(false, "SELFTEST_SHARD: \(shard[0]) is not a shard of \(shard[1])") }
        for (k, part) in parts.enumerated() where shard.count != 2 || k % max(shard[1], 1) == shard[0] {
            // Each part starts from the player code's own defaults: a part that ends with the sea high or a pace set would change what the next one walks on, and which part is next depends on the shard.
            Player.sea = 0; Player.galleryWater = nil; Player.paceScale = 1; Player.guidance = .guided
            let t = Date(); part()
            if shard.count == 2 { FileHandle.standardError.write(Data(String(format: "part %d: %.1f s\n", k, Date().timeIntervalSince(t)).utf8)) }
        }
        return r.ok
    }
}
