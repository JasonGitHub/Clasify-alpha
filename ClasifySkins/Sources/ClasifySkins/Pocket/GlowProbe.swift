import SwiftUI

/// PROBE ONLY (branch claude/glow-tail-probe, never for main). Over the iPhone app, on black, so
/// the simulator job's screenshots (3x) show where each glow's tail ends: straight white lines
/// 300 points long, one per row, centers at y = 120, 260, 380, 480 (Canvas `SoftGlow.stroke`,
/// no tail rule) and y = 600, 740 (built way: a `Shape` view with `.blur`).
/// Rows: 0 opening wide glow 26/12/.40, 1 mid 10/3.5/.75, 2 hello glow 13/3.2/.5 at the Pro Max
/// hello scale (2/3 x 1.24 x 1.304 = 1.078), 3 hello color glow 14/1.6/.45 at that scale,
/// 4 built opening glow 12/7/.75 (SwiftUI `.blur`), 5 row 0 values the built way.
public struct GlowProbe: View {
    public init() {}
    static let k: CGFloat = 2.0 / 3.0 * 1.24 * 1.304

    static func line(_ y: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 70, y: y))
            p.addLine(to: CGPoint(x: 370, y: y))
        }
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            Canvas { context, _ in
                let white = GraphicsContext.Shading.color(.white), k = Self.k
                SoftGlow.stroke(&context, Self.line(120), with: white, width: 26, blur: 12, opacity: 0.4, cut: 0, cap: .butt)
                SoftGlow.stroke(&context, Self.line(260), with: white, width: 10, blur: 3.5, opacity: 0.75, cut: 0, cap: .butt)
                SoftGlow.stroke(&context, Self.line(380), with: white, width: 13 * k, blur: 3.2 * k, opacity: 0.5, cut: 0, cap: .butt)
                SoftGlow.stroke(&context, Self.line(480), with: white, width: 14 * k, blur: 1.6 * k, opacity: 0.45, cut: 0, cap: .butt)
            }
            Self.line(600).stroke(Color.white, style: StrokeStyle(lineWidth: 12, lineCap: .butt)).blur(radius: 7).opacity(0.75)
            Self.line(740).stroke(Color.white, style: StrokeStyle(lineWidth: 26, lineCap: .butt)).blur(radius: 12).opacity(0.4)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
