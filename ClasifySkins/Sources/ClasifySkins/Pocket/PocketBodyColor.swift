import ClasifyCore
import SwiftUI

/// CLA-408 (Jason "i like it send it to build" 23:39 JST 12-26, body-build-spec.md "Color screen"):
/// the color of a custom build's wheel or text, as a circle over three bars. The wheel moves the
/// active bar's diamond, which jumps; the other two show a thin white mark. CLA-448: the wheel's
/// screen has the row of ready colors in place of the circle.
struct PocketBodyColor: View {
    let color: BodyColor
    /// Nil while the row is active.
    let bar: BodyColorBar?
    var row: ReadyRow?
    /// The seconds in which the tenth color grows in; a test makes them longer.
    var growTime = 0.26
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight

    /// The tops of the circle, the row and the bars under the title bar. A 225 unit screen (the Duo's front) is closer.
    static func tops(screenHeight: CGFloat) -> (circle: CGFloat, row: CGFloat, bars: [CGFloat]) {
        screenHeight < 240 ? (12, 9, [56, 103, 150]) : (22, 33, [88, 143, 198])
    }

    var body: some View {
        let tops = Self.tops(screenHeight: screenHeight)
        ZStack(alignment: .topLeading) {
            if let row {
                let ten = row.codes.count > CustomLook.readyWheels.count
                ReadyColors(row: row, grown: ten ? 1 : 0).animation(.easeOut(duration: growTime), value: ten)
                    .offset(x: 30, y: tops.row)
            } else {
                BodySwatch(code: color.code, side: 32).offset(x: (Pocket.screenWidth - 32) / 2, y: tops.circle)
            }
            ForEach(BodyColorBar.allCases, id: \.self) { each in
                BodyColorTrack(color: color, bar: each, active: each == bar).offset(x: 30, y: tops.bars[each.rawValue])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(bar?.spoken(color) ?? row?.name ?? "")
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
struct BodyColorTrack: View {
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

/// CLA-448 (Jason "build" 21:00 JST 12-30, ready-colors/spec.md "Look"): the ready colors as a
/// fourth bar: the chosen color's name over nine circles, 240 wide. When the person's own color
/// comes (`grown` 0 to 1), the nine move together and it grows in at the end; nothing else moves.
struct ReadyColors: View, Animatable {
    let row: ReadyRow
    var grown: Double
    @Environment(\.pocketPalette) private var palette

    // `Animatable` is nonisolated while `View` is on the main actor. `grown` is a plain Double
    // in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { grown }
        set { grown = newValue }
    }

    /// The middle of a circle, from the row's left: the first at 9, the last at 231. The tenth stands still.
    static func middle(_ place: Int, grown: Double) -> CGFloat {
        let at = Double(place)
        return place > 8 ? 231 : 9 + 222 * (at / 8 + (at / 9 - at / 8) * grown)
    }

    var body: some View {
        let ink = row.active ? palette.ink : palette.detail, width: CGFloat = row.active ? 2 : 1.4
        ZStack(alignment: .topLeading) {
            Text(row.name).pocketFont(12, bold: true).foregroundStyle(ink).fixedSize().frame(height: 14).offset(y: -2)
            ForEach(row.codes.indices, id: \.self) { place in
                let own = place > 8
                BodySwatch(code: row.codes[place], side: 16)
                    .overlay {
                        if place == row.chosen { Circle().inset(by: -2 - width / 2).stroke(ink, lineWidth: width) }
                    }
                    .scaleEffect(own ? grown : 1).opacity(own ? grown : 1)
                    .offset(x: Self.middle(place, grown: grown) - 8, y: 19)
            }
        }
        .transaction { $0.animation = nil }  // `grown` alone moves: the ring and the colors jump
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
