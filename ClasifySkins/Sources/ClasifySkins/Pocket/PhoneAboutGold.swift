import ClasifyCore
import SwiftUI

/// #1312 part 3: the founder's gold line under "myPod", as a row of its own (spec
/// design-review/iphone-cx/about-remake, mock `.fe5`): "FOUNDER’S EDITION", 12 bold, letter
/// spacing 2.3, a gold gradient top to bottom, a short fading gold rule 26 x 1.2 each side, 9 from
/// the words, and one warm glint across the words 0.7 s after About opens, for 1.4 s, no repeat.
/// It shows only when `AppState.founderEdition` is on, which is off for everyone until Jason
/// decides who is a founder.
struct PhoneAboutGold: View {
    @Environment(\.pocketPalette) private var palette
    let openedAt: Double
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    static let words = "FOUNDER’S EDITION"
    /// The mock's gold, top to bottom.
    static let gold = LinearGradient(stops: [
        .init(color: Color(hex: 0xf0d58a), location: 0), .init(color: Color(hex: 0xc9973a), location: 0.38),
        .init(color: Color(hex: 0x7e5313), location: 0.56), .init(color: Color(hex: 0xb08332), location: 0.74),
        .init(color: Color(hex: 0xecd187), location: 1),
    ], startPoint: .top, endPoint: .bottom)

    /// The glint's place, 0 (off the left) to 1 (off the right): CSS ease-in-out over 1.4 s, from
    /// 0.7 s after About opens.
    nonisolated static func glint(at t: Double, openedAt: Double) -> Double {
        PocketAbout.bezier(0.42, 0, 0.58, 1, (t - openedAt - 0.7) / 1.4)
    }

    var body: some View {
        HStack(spacing: 9) {
            rule(left: true)
            text.hidden().overlay {
                TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 60, paused: fixedTime != nil)) { context in
                    let t = fixedTime ?? context.date.timeIntervalSinceReferenceDate
                    ZStack { Self.gold; Self.band(Self.glint(at: t, openedAt: openedAt)) }
                        .mask { text }
                }
            }
            rule(left: false)
        }
        // The mock's engraving: a white line under, a faint dark line over (Dark: only a dark line over).
        .shadow(color: palette.textBelow, radius: 0, y: 1)
        .shadow(color: palette.textAbove, radius: 0, y: -0.5)
        .frame(width: Pocket.screenWidth, height: PhoneAbout.Layout.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Founder’s Edition")
    }

    /// The words, with the letter spacing's trailing space balanced on the left (CSS padding-left).
    private var text: some View {
        Text(Self.words).pocketFont(12, bold: true).tracking(2.3).lineLimit(1).fixedSize()
            .padding(.leading, 2.3)
            .frame(height: 15)
    }

    /// A gold rule that fades out at both ends; the darker gold is toward the words.
    private func rule(left: Bool) -> some View {
        let light = Color(hex: 0xc9973a), dark = Color(hex: 0x8a5d17)
        return LinearGradient(stops: [
            .init(color: light.opacity(0), location: 0), .init(color: left ? light : dark, location: 0.3),
            .init(color: left ? dark : light, location: 0.7), .init(color: light.opacity(0), location: 1),
        ], startPoint: .leading, endPoint: .trailing)
        .frame(width: 26, height: 1.2)
        .clipShape(RoundedRectangle(cornerRadius: 1))
        .offset(y: -0.6)
    }

    /// The mock's glint: a 100° warm band (clear 40%, .9 at 50%, clear 60%) in a layer 3 times as
    /// wide as the words, its CSS place going from 120% to -20%.
    static func band(_ progress: Double) -> some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let angle = 100.0 * .pi / 180, dx = sin(angle), dy = -cos(angle)
            let length = 3 * w * abs(dx) + h * abs(dy)
            let start = UnitPoint(x: 0.5 - dx * length / 2 / (3 * w), y: 0.5 - dy * length / 2 / h)
            let end = UnitPoint(x: 0.5 + dx * length / 2 / (3 * w), y: 0.5 + dy * length / 2 / h)
            LinearGradient(stops: [
                .init(color: Color(red: 1, green: 250 / 255, blue: 230 / 255).opacity(0), location: 0.4),
                .init(color: Color(red: 1, green: 248 / 255, blue: 224 / 255).opacity(0.9), location: 0.5),
                .init(color: Color(red: 1, green: 250 / 255, blue: 230 / 255).opacity(0), location: 0.6),
            ], startPoint: start, endPoint: end)
            .frame(width: 3 * w, height: h)
            .offset(x: -2 * w * (1.2 - 1.4 * progress))
        }
    }
}
