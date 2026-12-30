import SwiftUI

extension Color {
    /// A color from a CSS hex value, such as `0x1b1f24`.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
            blue: Double(hex & 0xff) / 255, opacity: opacity)
    }
}

extension Font {
    /// The mockup's font, Helvetica Neue. `fixedSize`: the device's text keeps its size with any
    /// text size setting of the iPhone (#1423, Jason 03:47 JST 12-27). Whole points, because
    /// `custom(_:size:)`, used before, drew every size at the nearest whole point.
    static func helvetica(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom("Helvetica Neue", fixedSize: size.rounded()).weight(bold ? .bold : .regular)
    }

    static func helvetica(_ size: CGFloat, weight: Font.Weight) -> Font {
        .custom("Helvetica Neue", fixedSize: size.rounded()).weight(weight)
    }
}

extension LinearGradient {
    /// A top-to-bottom gradient.
    static func vertical(_ colors: Color...) -> LinearGradient {
        LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}
