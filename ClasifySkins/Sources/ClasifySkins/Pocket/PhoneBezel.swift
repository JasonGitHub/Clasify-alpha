import SwiftUI

/// Idea 2 (Jason 15:36 JST 12-12, Designer 2's values, in phone points): a 2 point #2a2a2a
/// frame around the screen, outside its rect, so the screen keeps its place and size. A 1
/// point #0e0e0e line runs outside the frame, and a 1 point white 7 % line shows under it.
struct PhoneBezel: View {
    let screen: CGRect
    /// CLA-408: the build's border. The metal builds have the black one: 5 points of pure black
    /// outside the screen on every side, with 11 point corners. The screen keeps its place and size.
    var border = BuildParts.Border.built
    static let rimWidth: CGFloat = 2, outerRadius: CGFloat = 8, glassRadius: CGFloat = 6
    static let blackWidth: CGFloat = 5, blackRadius: CGFloat = 11

    var body: some View {
        switch border {
        case .built: built
        case .black: black
        }
    }

    private var black: some View {
        let edge = screen.insetBy(dx: -Self.blackWidth, dy: -Self.blackWidth)
        return RoundedRectangle(cornerRadius: Self.blackRadius).fill(Color.black)
            .frame(width: edge.width, height: edge.height).offset(x: edge.minX, y: edge.minY)
            .allowsHitTesting(false)
    }

    private var built: some View {
        let rim = screen.insetBy(dx: -Self.rimWidth, dy: -Self.rimWidth), line = rim.insetBy(dx: -1, dy: -1)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Self.outerRadius + 1).fill(Color.white.opacity(0.07))
                .frame(width: line.width, height: line.height).offset(x: line.minX, y: line.minY + 1)
            RoundedRectangle(cornerRadius: Self.outerRadius + 1).fill(Color(hex: 0x0e0e0e))
                .frame(width: line.width, height: line.height).offset(x: line.minX, y: line.minY)
            RoundedRectangle(cornerRadius: Self.outerRadius).fill(Color(hex: 0x2a2a2a))
                .frame(width: rim.width, height: rim.height).offset(x: rim.minX, y: rim.minY)
        }
        .allowsHitTesting(false)
    }

    /// The glass's inner shadow at the top: black 35 %, blur 2, 1 point down. It is the
    /// shade of everything outside the glass, moved down and blurred, seen through the glass.
    struct GlassShadow: View {
        var body: some View {
            GeometryReader { geo in
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: geo.size).insetBy(dx: -12, dy: -12))
                    path.addRoundedRect(in: CGRect(origin: .zero, size: geo.size),
                                        cornerSize: CGSize(width: PhoneBezel.glassRadius, height: PhoneBezel.glassRadius))
                }
                .fill(Color.black.opacity(0.35), style: FillStyle(eoFill: true))
                .offset(y: 1)
                .blur(radius: 2)
            }
            .allowsHitTesting(false)
        }
    }
}
