import CoreText
import SwiftUI

/// CLA-337 (Jason 17:01 JST 12-15, "Let's build it"; spec design-review/iphone-cx/loading/
/// loading-build-spec.md): on the iPhone (`Features.loadingShapes`), a list and the song panel
/// show grey row shapes with a light sweep while they load, in place of "Loading…" with a
/// spinner. When the load ends, the rows arrive top to bottom: each row's shape fades out and
/// the real row fades in, in 0.2 s, 40 ms later per row, and the sweep fades out in 0.3 s.
/// Only the drawing changes: the same reads, moves and wheel as before.
enum LoadArrival {
    /// One row's fade, and the wait from one row to the next.
    static let rowTime = 0.2, rowStep = 0.04
    /// The sweep's fade out when the load ends, and the covers' fade in (Cover Flow).
    static let sweepFade = 0.3, coverTime = 0.3
    /// One pass of the sweep, left to right.
    static let sweepPass = 1.5

    /// How far row `i` (0 = the top row on screen) has arrived, `t` seconds after the load
    /// ended: 0 = its shape, 1 = the real row. Nil `t`: no arrival runs, so the real row.
    static func row(_ i: Int, since t: Double?) -> Double {
        guard let t else { return 1 }
        return min(1, max(0, (t - rowStep * Double(i)) / rowTime))
    }

    /// The covers' fade in, all together.
    static func covers(since t: Double?) -> Double {
        guard let t else { return 1 }
        return min(1, max(0, t / coverTime))
    }

    /// The sweep's opacity: full while loading, then a 0.3 s fade out.
    static func sweep(loading: Bool, since t: Double?) -> Double {
        if loading { return 1 }
        guard let t else { return 0 }
        return min(1, max(0, 1 - t / sweepFade))
    }

    /// Where the sweep is in its pass at `time` seconds, 0 to 1.
    static func phase(at time: Double) -> Double {
        let p = time.truncatingRemainder(dividingBy: sweepPass) / sweepPass
        return p < 0 ? p + 1 : p
    }

    /// The arrival of `rows` rows has ended `t` seconds after the load ended.
    static func done(since t: Double, rows: Int) -> Bool {
        t >= max(rowStep * Double(max(rows - 1, 0)) + rowTime, sweepFade)
    }
}

/// The shapes' bar widths, per row from the top, from the spec's mock. They repeat when more
/// rows show.
enum ShapeWidths {
    /// Song and album lists: the first line's bar, the second line's bar.
    static let twoLine: [(CGFloat, CGFloat)] = [(92, 74), (118, 96), (84, 140), (104, 70), (98, 66), (60, 88)]
    /// Playlists, Artists and other one-line lists.
    static let oneLine: [CGFloat] = [96, 62, 40, 44, 58, 104, 70]
    /// The song panel's title bars; each row also has a 24 point bar for the length at the right.
    static let panel: [CGFloat] = [70, 84, 62, 78, 48, 66, 72, 128, 116]
    static let panelTime: CGFloat = 24

    static func twoLine(_ i: Int) -> (CGFloat, CGFloat) { twoLine[i % twoLine.count] }
    static func oneLine(_ i: Int) -> CGFloat { oneLine[i % oneLine.count] }
    static func panel(_ i: Int) -> CGFloat { panel[i % panel.count] }
}

/// One row's shape: a 9 point bar (#cfd8e2), and on a two-line row a 7 point bar (#e1e7ee) 7
/// points under it, both with 2 point corners, at the row's text inset. A panel row has its
/// length's bar at the right. The selected row has the built selection bar, with white bars at
/// 80 % and 50 %.
struct ShapeRow: View {
    let first: CGFloat
    /// The second line's bar, under the first. Nil on a one-line row.
    var second: CGFloat? = nil
    /// The length's bar at the right (song panel). Nil in lists.
    var trailing: CGFloat? = nil
    let selected: Bool
    let height: CGFloat
    var leading: CGFloat = 9
    var trailingInset: CGFloat = 10
    /// How far the real row has arrived: the bars fade out by it.
    var arrived: Double = 0
    /// The selection bar stays at full while the bars fade: the real row that arrives over it is
    /// selected too, so the blue never thins in the crossfade. Else it fades with the bars.
    var keepsSelection = false

    @Environment(\.pocketPalette) private var palette

    /// The White values. Cover Flow and About still read them; the rows read the palette.
    static let firstColor = Color(hex: 0xcfd8e2), secondColor = Color(hex: 0xe1e7ee)
    static let firstHeight: CGFloat = 9, secondHeight: CGFloat = 7, gap: CGFloat = 7, radius: CGFloat = 2

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Self.gap) {
                bar(first, Self.firstHeight, selected ? .white.opacity(0.8) : palette.shapeFirst)
                if let second { bar(second, Self.secondHeight, selected ? .white.opacity(0.5) : palette.shapeSecond) }
            }
            Spacer(minLength: 0)
            if let trailing { bar(trailing, Self.secondHeight, selected ? .white.opacity(0.5) : palette.shapeSecond) }
        }
        .padding(.leading, leading)
        .padding(.trailing, trailingInset)
        .frame(height: height)
        .opacity(1 - arrived)
        .background { if selected { Pocket.selection.opacity(keepsSelection ? 1 : 1 - arrived) } }
    }

    private func bar(_ width: CGFloat, _ height: CGFloat, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: Self.radius).fill(color).frame(width: width, height: height)
    }
}

/// The light sweep over the loading area: a band, white 0 % / 65 % / 0 % (Dark: 11 %) at 40 / 50 / 60 % of
/// a gradient at 100° that is 3 times the area's width (the mock's `background-size: 300%`),
/// moved from its right end to its left end in one pass, so the band goes left to right.
struct LoadingSweep: View {
    /// Where the pass is, 0 to 1.
    let phase: Double

    @Environment(\.pocketPalette) private var palette

    private var band: Gradient {
        Gradient(stops: [
            .init(color: .white.opacity(0), location: 0.4), .init(color: palette.sweep, location: 0.5),
            .init(color: .white.opacity(0), location: 0.6),
        ])
    }

    /// The CSS gradient line of `angle` degrees through a box `size`: its start and end as
    /// unit points of the box.
    static func points(angle: Double, size: CGSize) -> (start: UnitPoint, end: UnitPoint) {
        let a = angle * .pi / 180
        let dx = sin(a), dy = -cos(a)  // CSS: 0° points up, 90° right; y grows down
        let length = abs(size.width * dx) + abs(size.height * dy)
        let w = max(size.width, 0.001), h = max(size.height, 0.001)
        let hx = dx * length / 2 / w, hy = dy * length / 2 / h
        return (UnitPoint(x: 0.5 - hx, y: 0.5 - hy), UnitPoint(x: 0.5 + hx, y: 0.5 + hy))
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let wide = CGSize(width: 3 * w, height: h)
            let line = Self.points(angle: 100, size: wide)
            LinearGradient(gradient: band, startPoint: line.start, endPoint: line.end)
                .frame(width: wide.width, height: h)
                // background-position 100% -> 0%: the box starts at -2w and ends at 0.
                .offset(x: -2 * w * (1 - phase))
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct LoadEndAgeKey: EnvironmentKey {
    static let defaultValue: Double? = nil
}

extension EnvironmentValues {
    /// Snapshots only: the seconds since the load ended, so a picture shows one known frame of
    /// the rows' arrival (CLA-337). Nil: the view's own clock.
    var loadEndAge: Double? {
        get { self[LoadEndAgeKey.self] }
        set { self[LoadEndAgeKey.self] = newValue }
    }
}

/// Where a load is, for its drawing: loading, the arrival `age` seconds after its end, or over
/// (also: no load was seen, as for a list read before).
enum LoadPhase: Equatable {
    case loading
    case arriving(age: Double)
    case over

    var loading: Bool { self == .loading }
    /// The seconds since the load ended, for `LoadArrival`: nil while loading and when over.
    var age: Double? { if case .arriving(let age) = self { age } else { nil } }
}

/// The clock of a load's look (CLA-337): it runs while the load runs and while its arrival
/// (`length` seconds) plays, and stops then. It holds the loading look on the frame where the
/// load ends, before the end's time is known, so the real content never flashes in at full for
/// one frame. With Reduce Motion the arrival is over at once. `time` is the clock's seconds
/// since the view appeared, for the sweep.
struct LoadClock<Content: View>: View {
    let loading: Bool
    /// How long the arrival plays.
    let length: Double
    @ViewBuilder let content: (_ phase: LoadPhase, _ time: Double) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.loadEndAge) private var fixedAge
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    /// When this view saw the load end (seconds since 2001). Nil: it never saw a load, or the
    /// arrival is over.
    @State private var endedAt: Double?
    /// This view saw the load run.
    @State private var sawLoading = false
    @State private var start = Date.timeIntervalSinceReferenceDate

    var body: some View {
        // One TimelineView in every phase (paused when over), so the content keeps its
        // identity when the arrival ends.
        let over = !loading && !arriving
        let still = over || reduceMotion || fixedTime != nil || (fixedAge != nil && !loading)
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: still)) { context in
            let now = context.date.timeIntervalSinceReferenceDate
            let age = fixedAge ?? endedAt.map { max(0, now - $0) } ?? 0
            let phase: LoadPhase = over ? .over : loading ? .loading : reduceMotion ? .over : .arriving(age: age)
            content(phase, over ? 0 : fixedTime ?? now - start)
        }
        .onAppear { if loading { sawLoading = true } }
        .onChange(of: loading) { was, isLoading in
            if was && !isLoading { endedAt = Date.timeIntervalSinceReferenceDate }
            if isLoading { endedAt = nil }
            sawLoading = isLoading
        }
        .task(id: endedAt) {
            // Ends the clock once the arrival is over.
            guard let ended = endedAt else { return }
            try? await Task.sleep(for: .seconds(length + 0.05))
            if endedAt == ended { endedAt = nil }
        }
    }

    /// The arrival still plays (or a snapshot shows one frame of it).
    private var arriving: Bool {
        if let fixedAge { return fixedAge < length }
        return sawLoading || endedAt != nil
    }
}

/// The rows of a list or the song panel while they load and arrive: the shapes, over them the
/// real rows, and over both the sweep. While loading, `real` gets 0 for every row; when the
/// load ends, each row's arrival (`LoadArrival.row`), and the shapes fade out the other way.
/// When the arrival is over, or when the rows were there at once (a list read before), only
/// the real rows draw, with no clock.
struct LoadingRows<Shapes: View, Real: View>: View {
    let loading: Bool
    /// The rows on screen, for the arrival's length.
    let rows: Int
    /// The shapes, with each row's arrival (0 = the shape shows fully), under the real rows.
    @ViewBuilder let shapes: (_ arrived: @escaping (Int) -> Double) -> Shapes
    /// The real rows, with each row's arrival (1 = the row shows fully).
    @ViewBuilder let real: (_ arrived: @escaping (Int) -> Double) -> Real

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The arrival of `rows` rows, and the sweep's fade.
    static func length(rows: Int) -> Double {
        max(LoadArrival.rowStep * Double(max(rows - 1, 0)) + LoadArrival.rowTime, LoadArrival.sweepFade)
    }

    var body: some View {
        LoadClock(loading: loading, length: Self.length(rows: rows)) { phase, time in
            if phase == .over {
                real { _ in 1 }
            } else {
                let arrived: (Int) -> Double = { i in phase.loading ? 0 : LoadArrival.row(i, since: phase.age) }
                // The shapes under the rows: a kept selection bar lies under the real one.
                ZStack(alignment: .topLeading) {
                    shapes(arrived)
                        // VoiceOver reads "Loading…" as before; the shapes that fade out say nothing.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Loading…")
                        .accessibilityHidden(!phase.loading)
                    real(arrived)
                }
                // Over the rows' room only (an overlay takes the stack's size). Reduce Motion: none.
                .overlay {
                    if !reduceMotion {
                        LoadingSweep(phase: LoadArrival.phase(at: time))
                            .opacity(LoadArrival.sweep(loading: phase.loading, since: phase.age))
                    }
                }
            }
        }
    }
}

/// CLA-349 (Jason 22:40-22:48 JST 12-15: each shape sits exactly on the real line it stands
/// for): a line shape on a text line, placed by the font, with no measured numbers. It lays
/// out a hidden "H" in the line's own font, so it takes the line's height and baseline in any
/// frame the real line uses; the shape's bottom sits on that baseline and its height is the
/// font's cap height, so it covers the capital letters' box. `alignment` places it as the
/// text: `.center` for a centered line, `.leading` for a line that starts at the left.
/// Fonts: `Font.helvetica` (Helvetica Neue, regular or bold).
struct TextLineShape: View {
    let size: CGFloat
    var bold = false
    let width: CGFloat
    let color: Color
    var alignment = HorizontalAlignment.center

    /// The cap height of `Font.helvetica(size, bold:)`, from the font itself.
    static func capHeight(_ size: CGFloat, bold: Bool) -> CGFloat {
        CTFontGetCapHeight(CTFontCreateWithName((bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString, size, nil))
    }

    var body: some View {
        // A shape's `.firstTextBaseline` is its bottom, so it stands on the hidden line's baseline.
        SharpText { b in
            ZStack(alignment: Alignment(horizontal: alignment, vertical: .firstTextBaseline)) {
                Text("H").font(.helvetica(size * b, bold: bold)).hidden()
                if b == 1 {
                    // The Mac and anything outside the phone screen: as built.
                    RoundedRectangle(cornerRadius: 2).fill(color)
                        .frame(width: width, height: Self.capHeight(size, bold: bold))
                } else {
                    sharpBar(b)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The phone (#1022, Jason picked "A: Sharp text"): the real line's glyphs are made at the
    /// final pixels, where their top and baseline snap to pixels, so a plain rectangle stood up
    /// to 1 pt off them. Here the shape's top and bottom come from text too: a run of capital
    /// "I"s in the line's font and size, drawn as plain text (no transform, so they snap as the
    /// line does) with their stems overlapping into one bar. That bar is the mask of the shape's
    /// color; a rounded rectangle 1 unit taller than the cap height cuts it to the shape's width
    /// and rounds its ends, as before.
    private func sharpBar(_ b: CGFloat) -> some View {
        let font = CTFontCreateWithName((bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString, size * b, nil)
        let stem = Self.stem(font)
        let step = stem.ink * 0.75  // each "I" moves on by 3/4 of its stem: the stems overlap
        // Two advances spare on each side: the glyphs' side bearings must not bring a stem's
        // square end inside the cut (Cover Flow's album shape showed one).
        let count = Int(((width * b + 4 * stem.advance) / step).rounded(.up)) + 2
        let cap = CTFontGetCapHeight(font)
        let run = Text(String(repeating: "I", count: count)).font(.helvetica(size * b, bold: bold))
            .tracking(step - stem.advance)
        // The hidden run gives the frame its height and the text's baseline (for the ZStack).
        return run.fixedSize().hidden()
            .frame(width: width * b)
            .overlay {
                Rectangle().fill(color).mask { run.fixedSize() }
            }
            .mask {
                ZStack(alignment: Alignment(horizontal: .center, vertical: .firstTextBaseline)) {
                    Text("I").font(.helvetica(size * b, bold: bold)).fixedSize().hidden()
                    RoundedRectangle(cornerRadius: 2 * b)
                        .frame(width: width * b, height: cap + b)
                        .alignmentGuide(.firstTextBaseline) { d in d.height - b / 2 }
                }
                .frame(width: width * b)
            }
    }

    /// A capital "I"'s advance and its ink width, from the font.
    static func stem(_ font: CTFont) -> (advance: CGFloat, ink: CGFloat) {
        var chars: [UniChar] = Array("I".utf16), glyphs = [CGGlyph](repeating: 0, count: 1)
        CTFontGetGlyphsForCharacters(font, &chars, &glyphs, 1)
        var advance = CGSize.zero
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advance, 1)
        let ink = CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, nil, 1).width
        return (advance.width, max(ink, 0.1))
    }
}
