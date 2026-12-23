import Foundation
import simd
import Metal

/// F12.4 (#143): the court's light keeps each stone's colour.
extension SelfTestRunner {
    func runF12() {
        guard name == "all" || name == "f12" else { return }
        f12Colours()
    }

    /// The composite's tonemap (Post.swift): exposure x 0.6, Hill's ACES fit; hue (degrees) and saturation of the displayed colour.
    private func f12OnScreen(_ hdr: SIMD3<Float>) -> (hue: Float, sat: Float) {
        let x = hdr * WorldParams.make(.glassWood, options: LaunchOptions()).exposure * 0.6
        let i = SIMD3(simd_dot(SIMD3(0.59719, 0.35458, 0.04823), x), simd_dot(SIMD3(0.07600, 0.90834, 0.01566), x), simd_dot(SIMD3(0.02840, 0.13383, 0.83777), x))
        let f = (i * (i + 0.0245786) - 0.000090537) / (i * (0.983729 * i + 0.4329510) + 0.238081)
        let o = simd_clamp(SIMD3(simd_dot(SIMD3(1.60475, -0.53108, -0.07367), f), simd_dot(SIMD3(-0.10208, 1.10813, -0.00605), f), simd_dot(SIMD3(-0.00327, -0.07276, 1.07602), f)), .zero, .one)
        func srgb(_ v: Float) -> Float { v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055 }
        return f12HSV(SIMD3(srgb(o.x), srgb(o.y), srgb(o.z)))
    }
    private func f12HSV(_ c: SIMD3<Float>) -> (hue: Float, sat: Float) {
        let hi = c.max(), d = hi - c.min()
        if d <= 0 { return (0, 0) }
        var h = hi == c.x ? (c.y - c.z) / d : (hi == c.y ? 2 + (c.z - c.x) / d : 4 + (c.x - c.y) / d)
        h *= 60
        return (h < 0 ? h + 360 : h, d / hi)
    }

    private func f12Colours() {
        for (k, id) in StoneID.allCases.enumerated() {
            let glyph = f12HSV(id.color)
            let c = f12OnScreen(GlassPuzzleProps.beamColor(k) * GlassPuzzleProps.beamStrength)
            check(abs(c.hue - glyph.hue) < 15 && c.sat > min(0.6 * glyph.sat, 0.4), "f12 colours: the \(id.name) beam keeps the stone's hue on screen (hue \(Int(c.hue)) against \(Int(glyph.hue)), saturation \(String(format: "%.2f", c.sat)))")
        }
        // Near reads dimmer than lit, and brighter than dormant, in every hue (light emitted: luminance of colour x strength). The ring of a near crystal is about as bright as a lit one's by design (Q102).
        func lum(_ e: SIMD4<Float>) -> Float { (0.2126 * e.x + 0.7152 * e.y + 0.0722 * e.z) * e.w }
        for (k, id) in StoneID.allCases.enumerated() {
            let col = GlassPuzzleProps.color(k)
            let dark = ReceiverGlow.emissive(level: 0, color: col, blaze: false), lit = ReceiverGlow.emissive(level: 1, color: col, blaze: false), near = ReceiverGlow.nearEmissive(near: 1, color: col)
            let darkRing = SIMD4(dark.x, dark.y, dark.z, dark.w * 0.45), litRing = SIMD4(lit.x, lit.y, lit.z, lit.w * 0.45)
            check(lum(dark) < lum(near.body) && lum(near.body) < 0.6 * lum(lit) && lum(darkRing) < lum(near.ring) && lum(near.ring) < 1.15 * lum(litRing),
                  "f12 colours: a \(id.name) crystal glows dormant \(String(format: "%.2f", lum(dark))) < near \(String(format: "%.2f", lum(near.body))) < lit \(String(format: "%.2f", lum(lit))), ring near \(String(format: "%.2f", lum(near.ring))) lit \(String(format: "%.2f", lum(litRing)))")
        }
        // The lit crystal as it is DRAWN (glow and moonlit glass together): a frame from 4 m, its centre sampled.
        let renderer = Renderer(device: device, options: LaunchOptions.parse(["lanternwright"]))
        renderer.fixedTime = 12; renderer.autoExposure = false; renderer.taaEnabled = false; renderer.world = .glassWood
        let w = 400, h = 225
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Renderer.outputFormat, width: w, height: h, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]; desc.storageMode = .shared
        guard let tex = device.makeTexture(descriptor: desc) else { check(false, "f12 colours: no render target"); return }
        for (k, id) in StoneID.allCases.enumerated() {
            ReceiverGlow.set(renderer.scene, k, level: 1, color: GlassPuzzleProps.color(k))
            guard let cam = Viewpoints.named("gw-crystal\(k)-near") else { check(false, "f12 colours: no view"); return }
            for _ in 0..<2 { guard let cb = renderer.queue.makeCommandBuffer() else { check(false, "f12 colours: no frame"); return }; renderer.encode(commandBuffer: cb, target: tex, camera: cam); cb.commit(); cb.waitUntilCompleted() }
            var px = [UInt8](repeating: 0, count: w * h * 4)
            tex.getBytes(&px, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            var sum = SIMD3<Float>(repeating: 0)
            for y in (h / 2 - 8)..<(h / 2 + 8) { for x in (w / 2 - 4)..<(w / 2 + 4) { let i = (y * w + x) * 4; sum += SIMD3(Float(px[i + 2]), Float(px[i + 1]), Float(px[i])) } }
            let c = f12HSV(sum / (128 * 255)), glyph = f12HSV(id.color)
            check(abs(c.hue - glyph.hue) < 15 && c.sat > min(0.6 * glyph.sat, 0.4), "f12 colours: the lit \(id.name) crystal is drawn in the stone's hue (hue \(Int(c.hue)) against \(Int(glyph.hue)), saturation \(String(format: "%.2f", c.sat)))")
        }
    }
}
