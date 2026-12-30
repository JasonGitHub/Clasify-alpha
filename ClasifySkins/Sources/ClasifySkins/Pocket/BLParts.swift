import SwiftUI

/// Card BL's wheel with no labels: the tone, the soft shade at the hole and the rim, and Silver's
/// thin rings. The Mac's classic draws it, and CLA-445 the iPhone's metal bodies.
struct BLRing: View {
    let black: Bool
    let size: CGFloat
    /// CLA-445: the iPhone's own wheel color. On Silver it multiplies the gradient; on Black it is the
    /// flat color. Nil: the Mac's.
    var color: Color?

    var body: some View {
        base
            .overlay { Circle().fill(BL.wheelShade(black: black, radius: size / 2)) }
            .overlay { Circle().strokeBorder(Color.black.opacity(BL.wheelInnerRing(black: black)), lineWidth: 1) }
            .background { Circle().fill(Color.black.opacity(BL.wheelRing(black: black))).padding(-0.5) }
            .frame(width: size, height: size)
    }

    @ViewBuilder private var base: some View {
        if black, let color { Circle().fill(color) } else { Circle().fill(BL.wheel(black: black)).tinted(color) }
    }
}

/// Card BL's flat center button, its thin ring and its top line. `tint` is the nano's.
struct BLCenter: View {
    let black: Bool
    let radius: CGFloat
    let down: Bool
    var tint: Color?

    var body: some View {
        Circle()
            .fill(LinearGradient(stops: BL.center(black: black, down: down), startPoint: .top, endPoint: .bottom))
            .overlay { Circle().fill(BL.centerShade(black: black, radius: radius)) }
            .overlay {
                TopCrescent().fill(Color.black.opacity(BL.centerTopLine(black: black)), style: FillStyle(eoFill: true))
                    .clipShape(Circle())
            }
            .tinted(tint)
            .background { Circle().fill(Color.black.opacity(BL.centerRing(black: black))).padding(-0.5) }
            .frame(width: radius * 2, height: radius * 2)
    }
}
