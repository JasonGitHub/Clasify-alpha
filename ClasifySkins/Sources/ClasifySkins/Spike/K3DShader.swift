#if os(macOS)  // CLA-202: Mac only
import Foundation

/// SPIKE (CLA-101): the K.3D.8 shaders in Metal Shading Language, compiled at run time with
/// `makeLibrary(source:)`. K.3D.8 is K.3D.7 with a new Black (charcoal plate with grain and a
/// light fall, a shaded button, a glossy wheel) and a sheen on the Silver wheel: the
/// `bk2` blocks of the About thread's K.3D.8 export (`about/k3d8/export/k3d_src3.js`, 17:06 JST
/// 11-14). Mesh and textures are the same as K.3D.7. The math is `k3d_src3.js` (`data-edge="parts"`, the
/// physical light, `uPhys` 1) for the assembled device, line by line, with its uniforms fixed
/// at the frozen values (`UC` in the mock). Not ported, as the folder's README says: the old
/// light (`uPhys` 0), the other edge options, and everything only Take apart draws (ported
/// from CLA-105, below). CLA-119 ports the 2D layer (`u2d`, `t2`) of mock K.3D.8. The LCD parallax (`lcdUV`) is
/// part of the frozen look and is ported (the README's correction, 23:20 JST 11-13).
///
/// Changes from the mock:
/// - `ss` replaces `smoothstep`, because the mock calls it with edge0 > edge1, which Metal does
///   not define. `ss` is the GLSL formula.
/// - One front texture with mipmaps. The color is read with the mipmapped linear sampler, like
///   the mock's `tm`. The material id (alpha) is read from level 0 with nearest filtering, like
///   the mock's `tf`.
/// - Back faces are culled as in the mock while the device is closed.
/// - CLA-119, the 2D layer: the mock mixes the 2D picture in before the gap lines and the Silver
///   and Black finish; here it is mixed in after them, and `rest` has them too. So at 0° the
///   front is the 2D device exactly, in both colors (the mock's t2 is a Silver picture only).
///   In the LCD the picture moves by the parallax's change from rest, not by all of it: at rest
///   the mock's parallax moves it up to 0.25 pt off the 2D device's screen.
///   The 2D picture is read with nearest filtering when it is magnified, so at 0° each pixel
///   is the picture's own pixel (`K3DRenderer.flatSampler`).
///
/// CLA-105 (Take apart, change 308), PR B: `ex` (0 closed, 1 apart) moves each part along the
/// device's own z, and the shader draws the parts: their inner faces (materials 11 to 45, the
/// mock's `vm>10.5` block, in `inner`), their back faces, and the window glass in a second,
/// blended pass (`pass` 1). Everything new is behind `ex` > 0, or on geometry that only draws
/// then (materials above 10, part 4, back faces), so the closed device is drawn as before. Not
/// yet ported: the fine detail of the inner materials (the mock's lines from "real materials")
/// and the three printed textures (tl, tp, tq). Those parts show their plain color for now.
enum K3DShader {
    /// How far each part moves out along the device's z at `ex` 1, by part (k3d_src3.js vertex
    /// shader): shell, plate, window, wheel, screen module, button, frame, drive, foam, board.
    /// Then the whole device moves back `apartBack`, so it stays in the middle. K.3D.11 (CLA-129):
    /// the shell sits 40 pt further back, so more of the drive shows, and the foam pad stays on
    /// the drive (62, as the drive).
    static let apart: [Float] = [-40, 240, 285, 277, 196, 313, 130, 62, 62, 140.5]
    static let apartBack: Float = 152
    /// CLA-119: within this many degrees of rest, all of the body that shows is the 2D picture.
    static let restAngle = 2.0
    /// K.3D.11: the vertex shader turns part 7, the drive, 180° about y: x to -x, z to 2 - z.
    static func turnsDrive(_ p: SIMD3<Float>, part: Float) -> SIMD3<Float> {
        part > 6.5 && part < 7.5 ? SIMD3(-p.x, p.y, 2 - p.z) : p
    }
    /// CLA-119: the grain's cell on screen, in the scene's pixels: one screen pixel.
    static let grain = Double(K3DRenderer.supersample)

    /// CLA-196: the shader for a body: the classic's source with the body's numbers in place of
    /// the classic's, as the mock's nano was made from a copy of the classic engine (`mknano.py`).
    /// The classic's own numbers give the classic's source, byte for byte.
    /// CLA-196 (CTO 12-03): the tint is a uniform (`K3DUniforms.tint`), so one nano renderer
    /// draws all 6 colors. `literalTint` puts the tint in the source as a constant, as before,
    /// for the test that the uniform draws the same picture.
    static func shader(for b: K3DBody, literalTint: SIMD3<Double>? = nil) -> String {
        let text = numbers(.classic).indices.reduce(source) { text, i in
            text.replacingOccurrences(of: numbers(.classic)[i], with: numbers(b)[i])
        }
        guard let t = literalTint else { return text }
        return text.replacingOccurrences(of: tintLine, with: "float3 uTint = float3(\(t.x), \(t.y), \(t.z));")
    }

    /// Where the fragment shader reads the tint.
    static let tintLine = "float3 uTint = u.tint.xyz;"

    /// The pieces of the source that hold a body's numbers, in the same order for every body.
    static func numbers(_ b: K3DBody) -> [String] {
        func f(_ x: Double) -> String { "\(x)" }
        let w = f(b.width), h = f(b.height), tw = f(Double(b.textureSize.x)), th = f(Double(b.textureSize.y))
        let c = b.wheelCenter, l = b.lcd, d = f(b.depth / 2)
        return [
            "float2(0.0, \(f(b.window.y)))", "float2(\(f(b.windowCut.x)), \(f(b.windowCut.y)))",
            "float2(\(f(c.x)), \(f(c.y)))", "< \(f(b.wheelHole)))", "< \(f(b.buttonHole)))",
            "ss(\(f(b.wheelLine.x)), \(f(b.wheelLine.y)), rw)", "ss(\(f(b.buttonLine.x)), \(f(b.buttonLine.y)), rw)",
            "ss(\(f(b.wheelShade.x)), \(f(b.wheelShade.y)), rw)", "ss(\(f(b.wheelBlack.x)), \(f(b.wheelBlack.y)), rw)",
            "ss(\(f(b.buttonShade.x)), \(f(b.buttonShade.y)), rw)", "d.y / \(f(b.dish)))", "/ \(f(b.dish * b.dish)))",
            "ss(\(f(b.textureButton.x)), \(f(b.textureButton.y)), rw)", "ss(\(f(b.textureWheel.x)), \(f(b.textureWheel.y)), rw)",
            "\(f(Double(b.textureSize.x) / 2)) / \(tw), \(f(Double(b.textureSize.y) / 2 - 2 * c.y)) / \(th)",
            "float2(\(tw), \(th))", "float2(\(w), -\(h)) / \(f(b.dish))", "float2(\(w), \(h))",
            "off.x / \(w), off.y / \(h)", "rp.x / \(w) + 0.5, 0.5 - rp.y / \(h)",
            "step(\(f(l.x)), px.x) * step(px.x, \(f(l.y))) * step(\(f(l.z)), px.y) * step(px.y, \(f(l.w)))",
            "min(min(px.x - \(f(l.x)), \(f(l.y)) - px.x), min(px.y - \(f(l.z)), \(f(l.w)) - px.y))",
            "(pin.x < \(f(l.x)) || pin.x > \(f(l.y)) || pin.y < \(f(l.z)) || pin.y > \(f(l.w)))",
            "step(\(f(b.topPart)), uv.y)", "step(\(f(b.topPart)), in.vuv.y)",
            "float3(-350.0, 800.0, \(d) + 1000.0 - 2600.0)", "(2600.0 - \(d))", "in.vo.z < \(f(b.depth / 2 - 2.2)))",
            // CLA-196: the 2D layer's round corner, in px (2 per pt): the classic's 34 pt corner.
            "float2(\(f(Double(b.textureSize.x) / 2 - 2 * b.radius)), \(f(Double(b.textureSize.y) / 2 - 2 * b.radius)))",
            "ss(\(f(2 * b.radius + 0.5)), \(f(2 * b.radius - 1)), length(max(cq, 0.0)))",
        ]
    }
}
#endif
