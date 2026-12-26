import ClasifyCore
import SwiftUI

/// CLA-408: the color screen of a custom build. Only the circle until the three bars are drawn.
struct PocketBodyColor: View {
    let color: BodyColor
    let bar: BodyColorBar

    var body: some View {
        BodySwatch(code: color.code, side: 32).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// CLA-408: a color as a circle with a thin line outside it, white on the selected row.
struct BodySwatch: View {
    let code: UInt32
    let side: CGFloat
    var selected = false
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        let width: CGFloat = selected ? 1 : 0.6
        Circle().fill(Color(hex: code))
            .frame(width: side, height: side)
            .overlay {
                Circle().inset(by: -width / 2).stroke(selected ? Color.white : palette.swatchLine, lineWidth: width)
            }
            .accessibilityHidden(true)
    }
}
