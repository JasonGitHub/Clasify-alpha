#if os(macOS)  // CLA-202: Mac only (the 3D device)
import ClasifyCore
import SwiftUI

extension K3DTry {
    /// The body's window (the plate's hole with the glass and its dark bezel) in points from the
    /// device's top left, and its corner radius.
    static func window(_ b: K3DBody) -> (box: CGRect, radius: CGFloat) {
        let w = b.window
        return (CGRect(x: b.width / 2 + w.x - w.hx, y: b.height / 2 - w.y - w.hy, width: 2 * w.hx, height: 2 * w.hy), w.r)
    }

    /// The nano's tint on the 2D body: none for Silver and Black, which draw card BL's own colors.
    static func tint(_ color: K3DBody.NanoColor) -> Color? {
        switch color {
        case .silver, .black: nil
        default: Color(.sRGB, red: color.tint.x, green: color.tint.y, blue: color.tint.z)
        }
    }
}

extension K3DBody.NanoColor {
    /// CLA-196: the nano's color for the Color setting.
    init(_ color: DeviceColor) { self = Self(rawValue: color.rawValue.lowercased()) ?? .silver }
}

private struct NanoTryKey: EnvironmentKey {
    static var defaultValue: K3DBody.NanoColor? { K3DTry.nano }
}

extension EnvironmentValues {
    /// CLA-196: the nano's color for the 2D device, or nil for the classic. The test switch
    /// (`K3DTry.nano`) by default; tests set it to draw the nano.
    var nanoTry: K3DBody.NanoColor? {
        get { self[NanoTryKey.self] }
        set { self[NanoTryKey.self] = newValue }
    }
}

/// CLA-196: the 2D nano's body, drawn as the classic's (card BL: tone, side shade, top line,
/// 1 pt edge, grain) at the nano's size and corner, with card BL's bezel on the nano's window.
/// Its colors tint the plate as the 3D nano's tint does. The 3D nano's front shows this picture
/// as its 2D layer, as the classic's does, so the two match at rest and in a turn. The drop
/// shadow is the classic's (`PocketSkin`'s `Bodies`) round the nano's corner.
struct NanoBody: View {
    let color: K3DBody.NanoColor
    /// The drop shadow shows: not while the 3D flip draws it.
    let shadow: Bool

    var body: some View {
        let b = K3DBody.nano(color), size = CGSize(width: b.width, height: b.height)
        let black = color == .black, window = K3DTry.window(b)
        ZStack(alignment: .topLeading) {
            if shadow {
                RoundedRectangle(cornerRadius: b.radius).fill(Color.black).padding(.top, PocketSkin.shadowDrop)
                    .shadow(color: PocketSkin.shadowColor(black ? 1 : 0), radius: 20, y: 20)
            }
            PocketSkin.device(black ? .black : .silver, size: size, radius: b.radius).tinted(K3DTry.tint(color))
            RoundedRectangle(cornerRadius: window.radius)
                .fill(Color(hex: BL.bezel))
                .shadow(color: .white.opacity(black ? 0.18 : 0.7), radius: 0, y: 1)
                .frame(width: window.box.width, height: window.box.height)
                .offset(x: window.box.minX, y: window.box.minY)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}
#endif
