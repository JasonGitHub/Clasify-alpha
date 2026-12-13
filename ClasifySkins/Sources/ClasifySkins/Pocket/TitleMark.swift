import SwiftUI

/// The title bar's play or pause mark (CLA-258, version 1 "glass window"): the shape of
/// `Icon.play` or `Icon.pause` in its 8 x 9 box, drawn 10 x 11 points. Back to front: a soft
/// light under the lower edge, the blue fill, an inner light, a glass shine on top and a dark
/// blue rim. The lock screen card keeps its own mark (`Pocket.markGloss`, `Pocket.markEdge`).
struct TitleMark: View {
    let icon: Icon
    let label: String

    static let size = CGSize(width: 10, height: 11)

    var body: some View {
        let box = icon.viewBox
        let shape = icon.fill
        let bounds = shape.boundingRect
        ZStack(alignment: .topLeading) {
            // 1. The edge light: the shape's outline, moved down, white from 45 % of y 0 to 9.6.
            shape.stroke(LinearGradient(
                stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0), location: 0.45),
                        .init(color: .white.opacity(0.85), location: 1)],
                startPoint: Self.at(y: 0, in: box), endPoint: Self.at(y: 9.6, in: box)), lineWidth: 0.42)
                .offset(x: 0.06, y: 0.3)
                .blur(radius: 0.1)
            // 2. The fill, over the shape's height.
            shape.fill(LinearGradient(
                stops: Self.fillStops.map { .init(color: Color(hex: $0.1), location: $0.0) },
                startPoint: Self.at(y: bounds.minY, in: box), endPoint: Self.at(y: bounds.maxY, in: box)))
            // 3. The inner light, inside the shape.
            innerLight(in: box).clipShape(shape)
            // 4. The glass shine over the top third.
            shape.fill(LinearGradient(
                stops: [.init(color: .white.opacity(0.38), location: 0), .init(color: .white.opacity(0), location: 0.32)],
                startPoint: Self.at(y: bounds.minY, in: box), endPoint: Self.at(y: bounds.maxY, in: box)))
            // 5. The rim: 0.48 units, 0.6 points as built.
            shape.stroke(Color(hex: 0x1f4688), style: StrokeStyle(lineWidth: 0.48, lineJoin: .round))
        }
        .frame(width: box.width, height: box.height, alignment: .topLeading)
        .scaleEffect(x: Self.size.width / box.width, y: Self.size.height / box.height, anchor: .topLeading)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    /// Play: one round light left of the middle. Pause: one tall oval light in each bar.
    @ViewBuilder private func innerLight(in box: CGSize) -> some View {
        if icon == .pause {
            ZStack(alignment: .topLeading) {
                ForEach([2.0, 6.0], id: \.self) { x in
                    Rectangle()
                        .fill(EllipticalGradient(
                            stops: [.init(color: Color(hex: 0xc2f1ff, opacity: 0.9), location: 0),
                                    .init(color: Color(hex: 0x7fd6ff, opacity: 0), location: 1)],
                            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                        .frame(width: 3.2, height: 5.2)
                        .offset(x: x - 1.6, y: 5.4 - 2.6)
                }
            }
            .frame(width: box.width, height: box.height, alignment: .topLeading)
        } else {
            Rectangle().fill(RadialGradient(
                stops: [.init(color: Color(hex: 0xc2f1ff, opacity: 0.95), location: 0),
                        .init(color: Color(hex: 0x7fd6ff, opacity: 0.55), location: 0.45),
                        .init(color: Color(hex: 0x7fd6ff, opacity: 0), location: 1)],
                center: Self.at(x: 2.8, y: 5.2, in: box), startRadius: 0, endRadius: 3))
        }
    }

    /// A point of the box as a unit point of the whole box (the frame of every layer).
    private static func at(x: CGFloat = 0, y: CGFloat, in box: CGSize) -> UnitPoint {
        UnitPoint(x: x / box.width, y: y / box.height)
    }

    /// The fill, top to bottom: (offset, color).
    static let fillStops: [(Double, UInt32)] = [
        (0, 0x234f94), (0.3, 0x2b68b8), (0.55, 0x3a92d8), (0.7, 0x48a8e0), (0.88, 0x3074c2), (1, 0x2f5596),
    ]
}
