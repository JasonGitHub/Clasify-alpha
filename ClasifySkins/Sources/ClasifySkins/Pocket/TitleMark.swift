import SwiftUI

/// The title bar's play or pause mark (CLA-273, "tube bulging out of a hole"): a rounded play or
/// pause shape in the 8 x 9 box of `Icon.play` / `Icon.pause`, drawn 10 x 11 points. The shared
/// icons keep their sharp shapes; the rounded ones live here. Back to front: the hole ring under
/// the mark, the blue fill, the tube light across it, a soft edge shade inside and a thin rim.
/// The lock screen card has no mark (CLA-263).
struct TitleMark: View {
    let icon: Icon
    let label: String
    @Environment(\.pocketPalette) private var palette

    static let size = CGSize(width: 10, height: 11)

    var body: some View {
        let box = icon.viewBox
        let shape = Self.shape(icon)
        let pause = icon == .pause
        ZStack(alignment: .topLeading) {
            // 1. The hole ring under the mark: dark at the top, light at the bottom.
            shape.stroke(LinearGradient(
                stops: [.init(color: Color(hex: 0x3a4a66, opacity: 0.34), location: 0),
                        .init(color: Color(hex: 0x3a4a66, opacity: 0.14), location: 0.5),
                        .init(color: palette.markLightMiddle, location: 0.78), .init(color: palette.markLightEnd, location: 1)],
                startPoint: Self.at(y: 0, in: box), endPoint: Self.at(y: 9, in: box)), lineWidth: 0.8)
                .blur(radius: 0.1)
            // 2. The fill.
            shape.fill(Self.vertical(Self.fillStops.map { .init(color: Color(hex: $0.1), location: $0.0) }, in: box))
            // 3. The tube light across the fill.
            shape.fill(Self.vertical(pause ? Self.pauseTube : Self.playTube, in: box))
            // 4. The edge shade, inside the shape.
            shape.stroke(Color(hex: 0x1a70c4, opacity: pause ? 0.08 : 0.36), lineWidth: pause ? 0.6 : 0.95)
                .blur(radius: 0.3)
                .clipShape(shape)
            // 5. The rim.
            shape.stroke(Color(hex: 0x0c468c, opacity: 0.75), style: StrokeStyle(lineWidth: 0.26, lineJoin: .round))
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .scaleEffect(x: Self.size.width / box.width, y: Self.size.height / box.height, anchor: .topLeading)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    /// The rounded play triangle, or the two pause bars with corners of 0.5.
    static func shape(_ icon: Icon) -> Path {
        var p = Path()
        if icon == .pause {
            for x in [0.75, 4.75] {
                p.addRoundedRect(in: CGRect(x: x, y: 0.5, width: 2.5, height: 8), cornerSize: CGSize(width: 0.5, height: 0.5))
            }
        } else {
            p.move(to: CGPoint(x: 0.5, y: 1.25))
            p.addQuadCurve(to: CGPoint(x: 1.151, y: 0.872), control: CGPoint(x: 0.5, y: 0.5))
            p.addLine(to: CGPoint(x: 6.849, y: 4.128))
            p.addQuadCurve(to: CGPoint(x: 6.849, y: 4.872), control: CGPoint(x: 7.5, y: 4.5))
            p.addLine(to: CGPoint(x: 1.151, y: 8.128))
            p.addQuadCurve(to: CGPoint(x: 0.5, y: 7.75), control: CGPoint(x: 0.5, y: 8.5))
            p.closeSubpath()
        }
        return p
    }

    /// A vertical gradient over y 0.5 to 8.5 of the box, the mark's height.
    static func vertical(_ stops: [Gradient.Stop], in box: CGSize) -> LinearGradient {
        LinearGradient(stops: stops, startPoint: at(y: 0.5, in: box), endPoint: at(y: 8.5, in: box))
    }

    /// A point of the box as a unit point of the whole box (the frame of every layer).
    static func at(y: CGFloat, in box: CGSize) -> UnitPoint {
        UnitPoint(x: 0, y: y / box.height)
    }

    /// The fill, top to bottom: (offset, color).
    static let fillStops: [(Double, UInt32)] = [
        (0, 0x1879cf), (0.2, 0x1b8ee0), (0.42, 0x21a4ef), (0.58, 0x27aaf1), (0.74, 0x1c9ce9), (0.9, 0x1688dd), (1, 0x1777c7),
    ]

    static let playTube: [Gradient.Stop] = [
        .init(color: Color(hex: 0x1464b8, opacity: 0.15), location: 0), .init(color: Color(hex: 0x1464b8, opacity: 0.06), location: 0.18),
        .init(color: Color(hex: 0x7fd4ff, opacity: 0.2), location: 0.34), .init(color: Color(hex: 0x8fdcff, opacity: 0.6), location: 0.5),
        .init(color: Color(hex: 0x7fd4ff, opacity: 0.2), location: 0.64), .init(color: Color(hex: 0x1464b8, opacity: 0.06), location: 0.8),
        .init(color: Color(hex: 0x1464b8, opacity: 0.15), location: 1),
    ]

    private static let pauseTube: [Gradient.Stop] = [
        .init(color: Color(hex: 0x4aa8ee, opacity: 0.12), location: 0), .init(color: Color(hex: 0x4aa8ee, opacity: 0.1), location: 0.18),
        .init(color: Color(hex: 0x8fdcff, opacity: 0.36), location: 0.34), .init(color: Color(hex: 0x9fe2ff, opacity: 0.72), location: 0.5),
        .init(color: Color(hex: 0x8fdcff, opacity: 0.36), location: 0.64), .init(color: Color(hex: 0x4aa8ee, opacity: 0.1), location: 0.8),
        .init(color: Color(hex: 0x4aa8ee, opacity: 0.12), location: 1),
    ]
}

/// CLA-365 (spec offline-mode-build-spec.md s.3, Jason OK 01:57 JST 12-18): the title bar's
/// airplane mark while the iPhone is offline. Apple's Airplane Mode glyph, traced, in a 12 x 9
/// unit box, with the play mark's gloss layers and gradients (`TitleMark`, play variant) at the
/// play mark's height (9 units = 11 pt). The view is the glyph's tight box plus 0.5 unit on each
/// side, as the mock fits it (x -0.5 to 9.38).
struct OfflineMark: View {
    /// The mock's extra space after the mark, so the seen gap to the play mark equals the play
    /// mark's gap to the battery (spec s.3).
    static let gapFix: CGFloat = 0.27
    /// The box the mock draws: x -0.5 to 9.38, y 0 to 9 (units).
    static let box = CGRect(x: -0.5, y: 0, width: 9.88, height: 9)
    /// 9 units -> 11 pt, both ways (the mock's SVG scales evenly).
    static let scale: CGFloat = 11 / 9
    static let size = CGSize(width: (box.width * 1.25 * 100).rounded() / 100, height: 11)
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        let shape = Self.shape
        let box = CGSize(width: 12, height: 9)
        ZStack(alignment: .topLeading) {
            shape.stroke(LinearGradient(
                stops: [.init(color: Color(hex: 0x3a4a66, opacity: 0.34), location: 0),
                        .init(color: Color(hex: 0x3a4a66, opacity: 0.14), location: 0.5),
                        .init(color: palette.markLightMiddle, location: 0.78), .init(color: palette.markLightEnd, location: 1)],
                startPoint: TitleMark.at(y: 0, in: box), endPoint: TitleMark.at(y: 9, in: box)), lineWidth: 0.8)
                .blur(radius: 0.1)
            shape.fill(TitleMark.vertical(TitleMark.fillStops.map { .init(color: Color(hex: $0.1), location: $0.0) }, in: box))
            shape.fill(TitleMark.vertical(TitleMark.playTube, in: box))
            shape.stroke(Color(hex: 0x1a70c4, opacity: 0.36), lineWidth: 0.95)
                .blur(radius: 0.3)
                .clipShape(shape)
            shape.stroke(Color(hex: 0x0c468c, opacity: 0.75), style: StrokeStyle(lineWidth: 0.26, lineJoin: .round))
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        // The box's x -0.5 to the left edge, then 9 units to 11 pt, centred in the view's width.
        .offset(x: -Self.box.minX)
        .scaleEffect(Self.scale, anchor: .topLeading)
        .offset(x: (Self.size.width - Self.box.width * Self.scale) / 2)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("Offline")
    }

    /// The glyph, from the spec's path.
    static let shape: Path = {
        var p = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        p.move(to: pt(8.88, 4.50))
        p.addQuadCurve(to: pt(7.93, 3.74), control: pt(8.88, 3.74))
        p.addLine(to: pt(5.82, 3.74))
        p.addLine(to: pt(2.65, 0.54))
        p.addQuadCurve(to: pt(2.00, 0.56), control: pt(2.32, 0.44))
        p.addLine(to: pt(3.33, 3.64))
        p.addQuadCurve(to: pt(1.82, 3.95), control: pt(3.09, 3.85))
        p.addLine(to: pt(1.31, 3.95))
        p.addLine(to: pt(0.55, 2.59))
        p.addQuadCurve(to: pt(0.00, 2.64), control: pt(0.28, 2.47))
        p.addLine(to: pt(0.00, 4.50))
        p.addLine(to: pt(0.00, 6.36))
        p.addQuadCurve(to: pt(0.55, 6.41), control: pt(0.28, 6.53))
        p.addLine(to: pt(1.31, 5.05))
        p.addLine(to: pt(1.82, 5.05))
        p.addQuadCurve(to: pt(3.33, 5.36), control: pt(3.09, 5.15))
        p.addLine(to: pt(2.00, 8.44))
        p.addQuadCurve(to: pt(2.65, 8.46), control: pt(2.32, 8.56))
        p.addLine(to: pt(5.82, 5.26))
        p.addLine(to: pt(7.93, 5.26))
        p.addQuadCurve(to: pt(8.88, 4.50), control: pt(8.88, 5.26))
        p.closeSubpath()
        return p
    }()
}
