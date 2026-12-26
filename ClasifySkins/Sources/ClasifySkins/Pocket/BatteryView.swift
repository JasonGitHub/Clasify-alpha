import SwiftUI

/// The title bar battery (round 7, card Y; redrawn for CLA-256). It is drawn in a 111 x 53 view
/// box and scaled to 11 points tall, 23.04 wide. Back to front: the edge light, the tip, the frame,
/// the empty inside, the fill, the shading of the empty part, and the bolt or plug. The frame is
/// grey in every state. What shows in which state is `Labels.battery`.
struct BatteryView: View {
    let battery: Labels.BatteryText
    @Environment(\.pocketPalette) private var palette

    static let viewBox = CGSize(width: 111, height: 53)
    static let height: CGFloat = 11
    static var width: CGFloat { (height * viewBox.width / viewBox.height * 100).rounded() / 100 }

    /// The inside of the frame, where the level shows.
    static let insideRect = CGRect(x: 1.6, y: 1.6, width: 97.8, height: 45.8)
    static var inside: Path { Path(roundedRect: insideRect, cornerRadius: 3.6) }

    var body: some View {
        let scale = Self.height / Self.viewBox.height
        let level = min(max(battery.level, 0), 1)
        let fillEnd = Self.insideRect.minX + Self.insideRect.width * level
        ZStack(alignment: .topLeading) {
            // CLA-258: a soft light under the frame's lower edge, in place of the grey shadow: the
            // frame's outline moved down, white from 45 % of y 0 to 51.
            Path(roundedRect: CGRect(x: 0, y: 0, width: 101, height: 49), cornerRadius: 5).stroke(LinearGradient(
                stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0), location: 0.45),
                        .init(color: palette.batteryLight, location: 1)],
                startPoint: Self.at(y: 0), endPoint: Self.at(y: 51)), lineWidth: 2.45)
                .offset(x: 0.35, y: 1.75)
                .blur(radius: 0.6)
            Self.tip.fill(Self.vertical([(0, 0x8f9390), (0.35, 0xe4e6e3), (1, 0x7f837f)], from: 19, to: 32))
            Self.tip.stroke(Color(hex: 0x6d726d), lineWidth: 0.8)
            Path(roundedRect: CGRect(x: 0, y: 0, width: 101, height: 49), cornerRadius: 5)
                .fill(Self.vertical([(0, 0x8b8c8c), (0.5, 0x636364), (1, 0x474848)], from: 0, to: 49))
            if level < 1 {
                Self.inside.fill(Self.vertical(Self.emptyAll, from: 2, to: 47))
            }
            if level > 0 {
                Self.inside.fill(Self.vertical(battery.red ? Self.redAll : Self.fillAll, from: 2, to: 47))
                    .clipShape(Path(CGRect(x: 0, y: 0, width: fillEnd, height: Self.viewBox.height)))
            }
            if level < 1 { shading(fillEnd: fillEnd, onFill: level > 0) }
            switch battery.mark {
            case .bolt:
                Self.bolt.fill(Self.vertical([(0, 0x2c3a1c), (0.5, 0x161d0d), (1, 0x0e1408)], from: 4.9, to: 44.8))
                Self.bolt.stroke(Color(hex: 0x1a240f), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
            case .plug: Self.plug.fill(Color(hex: 0x1a2212))
            case nil: EmptyView()
            }
        }
        .frame(width: Self.viewBox.width, height: Self.viewBox.height, alignment: .topLeading)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: Self.width, height: Self.height, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel(battery.label)
    }

    /// The extra shading when the battery is not full, inside the frame: a shadow along the top,
    /// one from the fill's end, a darker right wall (all in the empty part only), and the fill's
    /// rounded end, darker over its last 3.5 units.
    private func shading(fillEnd x: CGFloat, onFill: Bool) -> some View {
        let right = Self.insideRect.maxX
        return ZStack(alignment: .topLeading) {
            Path(CGRect(x: x, y: 1.6, width: right - x, height: 5.4)).fill(LinearGradient(
                colors: [.black.opacity(0.12), .black.opacity(0)], startPoint: Self.at(y: 1.6), endPoint: Self.at(y: 7)))
            Path(CGRect(x: x, y: 0, width: 6, height: Self.viewBox.height)).fill(LinearGradient(
                colors: [.black.opacity(0.32), .black.opacity(0)], startPoint: Self.at(x: x), endPoint: Self.at(x: x + 6)))
            Path(CGRect(x: max(x, 94), y: 0, width: right - max(x, 94), height: Self.viewBox.height)).fill(LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.28)], startPoint: Self.at(x: 94), endPoint: Self.at(x: right)))
            if onFill {
                Path(CGRect(x: x - 3.5, y: 0, width: 3.5, height: Self.viewBox.height)).fill(LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(0.3)], startPoint: Self.at(x: x - 3.5), endPoint: Self.at(x: x)))
            }
        }
        .clipShape(Self.inside)
    }

    /// A point of the view box, as a unit point of the whole box (the frame of every layer).
    private static func at(x: CGFloat = 0, y: CGFloat = 0) -> UnitPoint {
        UnitPoint(x: x / viewBox.width, y: y / viewBox.height)
    }

    /// A vertical gradient from y `top` to y `bottom` of the view box, with its stops
    /// (offset, color).
    private static func vertical(_ stops: [(Double, UInt32)], from top: CGFloat, to bottom: CGFloat) -> LinearGradient {
        LinearGradient(
            stops: stops.map { .init(color: Color(hex: $0.1), location: $0.0) },
            startPoint: at(y: top), endPoint: at(y: bottom))
    }

    /// "M100 19 h5.5 a2 2 0 0 1 2 2 v9 a2 2 0 0 1 -2 2 H100 z"
    static var tip: Path {
        var p = Path()
        p.move(to: CGPoint(x: 100, y: 19))
        p.addLine(to: CGPoint(x: 105.5, y: 19))
        p.addRelativeArc(center: CGPoint(x: 105.5, y: 21), radius: 2, startAngle: .degrees(-90), delta: .degrees(90))
        p.addLine(to: CGPoint(x: 107.5, y: 30))
        p.addRelativeArc(center: CGPoint(x: 105.5, y: 30), radius: 2, startAngle: .degrees(0), delta: .degrees(90))
        p.addLine(to: CGPoint(x: 100, y: 32))
        p.closeSubpath()
        return p
    }

    /// "M43.2 4.9 L59.1 4.9 L53.8 17.1 L69.1 17.1 L43.2 44.8 L48.2 28.3 L35.9 28.3 Z"
    static var bolt: Path {
        var p = Path()
        p.addLines([
            CGPoint(x: 43.2, y: 4.9), CGPoint(x: 59.1, y: 4.9), CGPoint(x: 53.8, y: 17.1), CGPoint(x: 69.1, y: 17.1),
            CGPoint(x: 43.2, y: 44.8), CGPoint(x: 48.2, y: 28.3), CGPoint(x: 35.9, y: 28.3),
        ])
        p.closeSubpath()
        return p
    }

    /// The plug (#834, Designer 2's shape): the round body, scaled 0.76 about (50, 24.8), and a
    /// cord and two prongs at full size that run into it. It is ONE solid shape: the parts are
    /// joined with `union`. Before, they were subpaths of one path, the body wound against the
    /// rounded rects, and the non-zero fill left holes where they overlapped (the cord cut off,
    /// the prongs' inner ends missing).
    static var plug: Path {
        var body = Path()
        body.move(to: CGPoint(x: 62.9, y: 8.7))
        body.addLine(to: CGPoint(x: 55, y: 8.7))
        body.addQuadCurve(to: CGPoint(x: 36.3, y: 24.8), control: CGPoint(x: 36.3, y: 10))
        body.addQuadCurve(to: CGPoint(x: 55, y: 40.9), control: CGPoint(x: 36.3, y: 39.6))
        body.addLine(to: CGPoint(x: 62.9, y: 40.9))
        body.closeSubpath()
        let about = CGAffineTransform(translationX: 50, y: 24.8).scaledBy(x: 0.76, y: 0.76).translatedBy(x: -50, y: -24.8)
        var parts = Path(roundedRect: CGRect(x: 29.02, y: 21.76, width: 17, height: 6.08), cornerRadius: 1)
        // The prongs' centers and height are picked so both prongs cover the same pixel rows (to
        // 0.08 pixel) in the real title bars: the Mac's at 2x (battery top on a whole pixel) and
        // the iPhone Pro Max's at 3x (1.304 points per unit, battery top 0.65 pixel into a row).
        for y in [18.92, 31.15] {
            parts.addRoundedRect(in: CGRect(x: 57, y: y - 2.41, width: 15.5, height: 4.82), cornerSize: CGSize(width: 1.4, height: 1.4))
        }
        return body.applying(about).union(parts)
    }

    // The gradients, top to bottom over y 2 to 47 of the view box: (offset, color).
    /// The green, softer in contrast (CLA-260).
    static let fillAll: [(Double, UInt32)] = [
        (0, 0xa7d25b), (0.06, 0xcaed7e), (0.12, 0xd7ed8a), (0.2, 0xd4ed81), (0.27, 0xc9ec6f), (0.33, 0xb9e85b),
        (0.4, 0xa1de45), (0.47, 0x91d73b), (0.53, 0x84d038), (0.6, 0x7dcd3a), (0.66, 0x6ebf2a), (0.72, 0x64b92e),
        (0.78, 0x56a62a), (0.84, 0x539b23), (0.88, 0x539f1f), (0.93, 0x68c03b), (0.97, 0x63ad3c), (1, 0x5d9436),
    ]
    static let redAll: [(Double, UInt32)] = [
        (0, 0xd38a70), (0.06, 0xf5b79f), (0.12, 0xf9c4ad), (0.2, 0xf5b9a0), (0.27, 0xf0a488), (0.33, 0xea8f70),
        (0.4, 0xe07656), (0.47, 0xd86644), (0.53, 0xd05a3a), (0.6, 0xcc5638), (0.66, 0xb84426), (0.72, 0xaf3e24),
        (0.78, 0x94301c), (0.84, 0x842a16), (0.88, 0x8a2c14), (0.93, 0xb9503a), (0.97, 0x9e4a38), (1, 0x7a3c30),
    ]
    /// The empty part: a hollow, blue-grey tube.
    static let emptyAll: [(Double, UInt32)] = [
        (0, 0x555c6d), (0.07, 0x434c60), (0.29, 0x4c577b), (0.43, 0x5c698d), (0.5, 0x67729a), (0.57, 0x7d87ae),
        (0.86, 0x8e97bc), (0.93, 0x9099bc), (1, 0x6b7397),
    ]
}
