import ClasifyCore
import SwiftUI

extension PhoneAbout {
    /// #1312: where each part of the iPhone About sits, in points from the top of the page, and
    /// the page's offset at each wheel stop. The numbers are the mock's (`src/gen5.py`, `single`).
    /// Every iPhone draws the same 300 pt wide screen, scaled (`PocketMeasures.phone`), so there
    /// are two views: the phones' (265.5 pt) and the Duo front screen's (206 pt).
    struct Layout: Equatable {
        static let row: CGFloat = 22.9
        /// Cappy's height at the end, and the end group's height: Cappy, 6, signature 16, 12, legal 42.
        static let cappySize: CGFloat = 64, endGroup: CGFloat = 64 + 6 + 16 + 12 + 42

        let view: CGFloat, founder: Bool
        /// "myPod" (23 pt line), the founder's gold line (0 when none), the first row.
        let name: CGFloat, gold: CGFloat, rows: CGFloat
        let report: CGFloat, cappy: CGFloat, page: CGFloat
        /// The page's offset at stop 1 (Report a Problem whole) and stop 2 (the end).
        let selectStop: CGFloat, endStop: CGFloat

        init(view: CGFloat, founder: Bool) {
            self.view = view
            self.founder = founder
            let big = view > 230  // the phones; the Duo front screen is 206
            (name, gold, rows) = founder ? (big ? (17, 41, 80) : (12, 36, 68.6)) : (big ? (19, 0, 62) : (10, 0, 46))
            let count = founder ? 6 : 7  // founders have no Wheel row
            report = rows + CGFloat(count) * Self.row
            cappy = max(view + 2, report + Self.row + (view - Self.endGroup) / 2)
            // Stop 1: the first of these offsets that shows Report a Problem whole (whole rows, or
            // the gold line or the name at the top).
            // Locals: the closures below may not read `self` before every field is set.
            let reportEnd = report + Self.row, first = rows
            let tops = [0, name - 2, gold, first] + (1...8).map { first + CGFloat($0) * Self.row }
            selectStop = tops.first { reportEnd <= $0 + view + 0.5 } ?? 0
            endStop = max(selectStop, cappy - (view - Self.endGroup) / 2)
            page = endStop + view
        }

        /// The page's offset at wheel step `off`.
        func stop(_ off: Int) -> CGFloat {
            off <= 0 ? 0 : off == AppState.aboutStatusStep ? selectStop : endStop
        }

        /// The rows (and Report a Problem) that show whole at open: none is cut by the bottom edge.
        func wholeAtOpen(rowCount: Int) -> Bool {
            (0...rowCount).allSatisfy { i in
                let top = rows + CGFloat(i) * Self.row
                return top + Self.row <= view + 0.5 || top >= view - 0.5
            }
        }
    }
}

/// The end of the iPhone About: Cappy (the built poses and ground shadow, 64 pt), "Made with ♥
/// by Cappy" in the built steel, and the 3 built legal lines, centered as a group.
struct PhoneAboutEnd: View {
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    @Environment(\.pocketPalette) private var palette
    let state: AppState
    let cappy: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            capybara.frame(width: cappy, height: cappy)
            signature.padding(.top, 6)
            VStack(spacing: 0) {
                ForEach(PocketAbout.legalLines(spotify: false), id: \.self) { line in
                    PocketAbout.engraved(Text(line), PocketType(10), height: 14, palette.aboutLines.fill)
                }
            }
            .shadow(color: palette.textBelow, radius: 0, y: 1)
            .shadow(color: palette.textAbove, radius: 0, y: -0.5)
            .padding(.top, 12)
        }
        .frame(width: Pocket.screenWidth)
        .accessibilityElement(children: .combine)
    }

    /// The built poses, as `PocketAbout` draws them at 88 pt, here at `cappy` (its shadow scales too).
    private var capybara: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 60, paused: fixedTime != nil)) { context in
            let t = fixedTime ?? context.date.timeIntervalSinceReferenceDate
            let now = state.aboutPose(at: t), into = t - now.since, k = cappy / 88
            let poses = palette.darkCappy ? PocketAbout.darkPoses : PocketAbout.poses
            ZStack {
                EllipticalGradient(colors: [palette.cappyShadow, palette.cappyShadow.opacity(0)])
                    .frame(width: 48 * k, height: 7 * k)
                    .offset(y: 43.5 * k)
                ForEach(AboutPose.allCases, id: \.self) { pose in
                    if let image = poses[pose] {
                        let on = pose == now.pose, under = !now.cut && pose == now.from && into < 0.62
                        let scale: CGSize = on && pose == .sleep ? PocketAbout.breath(into) : CGSize(width: 1, height: 1)
                        let angle: Double = on && pose == .wave ? PocketAbout.rock(into) : 0
                        let fadeIn: Double = now.cut ? 1 : PocketAbout.bezier(0.25, 0.1, 0.25, 1, into / 0.3)
                        let fadeOut: Double = 1 - PocketAbout.bezier(0.25, 0.1, 0.25, 1, (into - 0.32) / 0.3)
                        let fade: Double = on ? fadeIn : under ? fadeOut : 0
                        Image(platformImage: image).resizable().interpolation(.high)
                            .scaleEffect(scale, anchor: UnitPoint(x: 0.5, y: 0.85))
                            .rotationEffect(.degrees(angle), anchor: UnitPoint(x: 0.5, y: 0.92))
                            .opacity(fade)
                            .zIndex(on ? 2 : under ? 1 : 0)
                    }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Capybara with headphones")
        }
    }

    /// "Made with ♥ by Cappy": 14, the built line steel, the red heart 12 x 11.
    private var signature: some View {
        HStack(spacing: 4) {
            PocketAbout.engraved(Text("Made with"), PocketType(14), height: 16, palette.aboutLines.fill)
            Heart().fill(Color(hex: 0xe0565b)).frame(width: 12, height: 11)
            PocketAbout.engraved(Text("by Cappy"), PocketType(14), height: 16, palette.aboutLines.fill)
        }
        .frame(height: 16)
        .shadow(color: palette.plateBelow, radius: 0, y: 1)
        .shadow(color: palette.plateAbove, radius: 0, y: -0.5)
    }
}
