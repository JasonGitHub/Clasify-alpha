import SwiftUI

/// The title bar's play or pause mark (CLA-258, version 1 "glass window"; brighter in CLA-265): the shape of
/// `Icon.play` or `Icon.pause` in its 8 x 9 box, drawn 10 x 11 points. Back to front: a soft
/// light under the lower edge, the blue fill, an inner light, a glass shine on top and a dark
/// blue rim. The lock screen card has no mark (CLA-263).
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
                stops: [.init(color: .white.opacity(0.3), location: 0), .init(color: .white.opacity(0), location: 0.3)],
                startPoint: Self.at(y: bounds.minY, in: box), endPoint: Self.at(y: bounds.maxY, in: box)))
            // 5. The rim: 0.48 units, 0.6 points as built.
            shape.stroke(Color(hex: 0x0b4f9e), style: StrokeStyle(lineWidth: 0.48, lineJoin: .round))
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
                            stops: [.init(color: Color(hex: 0xb8eeff, opacity: 0.9), location: 0),
                                    .init(color: Color(hex: 0x5fd0ff, opacity: 0.55), location: 0.5),
                                    .init(color: Color(hex: 0x2fbaff, opacity: 0), location: 1)],
                            center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                        .frame(width: 4.4, height: 8.4)
                        .offset(x: x - 2.2, y: 4.7 - 4.2)
                }
            }
            .frame(width: box.width, height: box.height, alignment: .topLeading)
        } else {
            Rectangle().fill(RadialGradient(
                stops: [.init(color: Color(hex: 0xb8eeff, opacity: 0.9), location: 0),
                        .init(color: Color(hex: 0x5fd0ff, opacity: 0.6), location: 0.4),
                        .init(color: Color(hex: 0x2fbaff, opacity: 0.25), location: 0.75),
                        .init(color: Color(hex: 0x2fbaff, opacity: 0), location: 1)],
                center: Self.at(x: 2.9, y: 4.7, in: box), startRadius: 0, endRadius: 4.4))
        }
    }

    /// A point of the box as a unit point of the whole box (the frame of every layer).
    private static func at(x: CGFloat = 0, y: CGFloat, in box: CGSize) -> UnitPoint {
        UnitPoint(x: x / box.width, y: y / box.height)
    }

    /// The fill, top to bottom: (offset, color).
    static let fillStops: [(Double, UInt32)] = [
        (0, 0x0b5cb6), (0.2, 0x0d7ed6), (0.42, 0x12a6f4), (0.58, 0x16aefa), (0.74, 0x0c98e8), (0.9, 0x0974d0), (1, 0x0b5aa8),
    ]
}
