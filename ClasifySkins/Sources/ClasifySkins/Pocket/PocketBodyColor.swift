import ClasifyCore
import SwiftUI

/// CLA-408 (Jason "i like it send it to build" 23:39 JST 12-26, body-build-spec.md "Color screen"):
/// the color of a custom build's wheel or text, as a circle over three bars. The wheel moves the
/// active bar's diamond, which jumps; the other two show a thin white mark.
struct PocketBodyColor: View {
    let color: BodyColor
    let bar: BodyColorBar
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight

    /// The tops of the circle and the bars under the title bar. A 225 unit screen (the Duo's front) is closer.
    static func tops(screenHeight: CGFloat) -> (circle: CGFloat, bars: [CGFloat]) {
        screenHeight < 240 ? (12, [56, 103, 150]) : (22, [88, 143, 198])
    }

    var body: some View {
        let tops = Self.tops(screenHeight: screenHeight)
        ZStack(alignment: .topLeading) {
            BodySwatch(code: color.code, side: 32).offset(x: (Pocket.screenWidth - 32) / 2, y: tops.circle)
            ForEach(BodyColorBar.allCases, id: \.self) { each in
                BodyColorTrack(color: color, bar: each, active: each == bar).offset(x: 30, y: tops.bars[each.rawValue])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bar.spoken(color))
    }
}

extension BodyColorBar {
    var label: String {
        switch self {
        case .color: "Color"
        case .strength: "Strength"
        case .brightness: "Brightness"
        }
    }

    /// Where `color` stands on the bar, 0 to 1.
    func place(of color: BodyColor) -> Double {
        switch self {
        case .color: color.hue / 360
        case .strength: color.strength / 100
        case .brightness: color.brightness / 100
        }
    }

    func spoken(_ color: BodyColor) -> String {
        let value = switch self {
        case .color: color.hue
        case .strength: color.strength
        case .brightness: color.brightness
        }
        return "\(label) \(Int(value.rounded())) \(self == .color ? "degrees" : "percent")"
    }

    /// The bar's colors, left to right: what a turn gives. The hues and the strengths never get so
    /// pale or dark that the bar shows nothing.
    func track(for color: BodyColor) -> [BodyColor] {
        switch self {
        case .color:
            (0...6).map { BodyColor(hue: Double($0 % 6) * 60, strength: max(color.strength, 45), brightness: max(color.brightness, 60)) }
        case .strength:
            [0, 100].map { BodyColor(hue: color.hue, strength: $0, brightness: max(color.brightness, 35)) }
        case .brightness:
            [0, 100].map { BodyColor(hue: color.hue, strength: color.strength, brightness: $0) }
        }
    }
}

/// One bar: its name, 14 high, and 18 under its top the 240 x 13.2 track in the built bars' size,
/// with a gloss but no fill and no reflection.
private struct BodyColorTrack: View {
    let color: BodyColor
    let bar: BodyColorBar
    let active: Bool
    @Environment(\.pocketPalette) private var palette

    static let width: CGFloat = 240
    static let gloss = LinearGradient(
        stops: [.init(color: .white.opacity(0.22), location: 0), .init(color: .white.opacity(0.04), location: 0.5),
                .init(color: .black.opacity(0.05), location: 0.54), .init(color: .white.opacity(0.04), location: 1)],
        startPoint: .top, endPoint: .bottom)

    var body: some View {
        let colors = LinearGradient(colors: bar.track(for: color).map { Color(hex: $0.code) }, startPoint: .leading, endPoint: .trailing)
        ZStack(alignment: .topLeading) {
            Text(bar.label).pocketFont(12, bold: true)
                .foregroundStyle(active ? palette.ink : palette.detail)
                .fixedSize()
                .frame(height: 14)
            Rectangle().fill(colors.shadow(.inner(color: .black.opacity(0.45), radius: 0.5)))
                .overlay { Self.gloss }
                .frame(width: Self.width, height: Pocket.softBarHeight)
                .overlay(alignment: .leading) {
                    Group { if active { knob } else { mark } }
                        .frame(width: 0)
                        .offset(x: Self.width * min(max(bar.place(of: color), 0), 1))
                }
                .offset(y: 18)
        }
    }

    /// The song scrub's diamond, 14 x 18 with its white line.
    private var knob: some View {
        Diamond().fill(Pocket.progressFill)
            .overlay { Diamond().stroke(.white, lineWidth: 1.2) }
            .frame(width: 12.4, height: 16)
    }

    private var mark: some View {
        RoundedRectangle(cornerRadius: 1.2).fill(.white)
            .frame(width: 2.4, height: 16.2)
            .overlay { RoundedRectangle(cornerRadius: 1.2).inset(by: -0.3).stroke(.black.opacity(0.45), lineWidth: 0.6) }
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
