import ClasifyCore
import SwiftUI

/// Skins 4 (#1170, plan section 12, part 8): the inner album screen's bottom bar, as the mock's
/// `#now`: the bar's song (`AppState.innerBar`: the one that plays, the last run's paused, or the
/// middle album's first with nothing played yet) with its cover, then previous, play/pause with
/// the place ring, and next. A tap on the song sends `.barSongTap`. A message (`innerToast`)
/// takes the song's and the artist's place for its time; the cover and the buttons stay. No bar
/// song: no bar. Sizes are `InnerMeasures` design points; the frame scales them.
struct InnerBar: View {
    let state: AppState
    let measures: InnerMeasures
    var input: @MainActor (Action) -> Void = { _ in }
    @Environment(\.artwork) private var artwork
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The mock's `.ic`: 44 x 44 touch areas; the arrows 24, the play and pause marks 19.
    static let button: CGFloat = 44, arrow: CGFloat = 24, mark: CGFloat = 19
    /// The bar with a progress line (on a phone on its side): the play and pause marks 25, no ring.
    static let lineMark: CGFloat = 25

    var body: some View {
        if let ref = state.innerBar {
            let m = measures, toast = state.innerToast
            HStack(spacing: 4) {
                Button { input(.barSongTap) } label: {
                    if m.barHasLine { InnerLineSong(state: state, ref: ref, cover: cover(ref), toast: toast) } else { song(ref, toast: toast) }
                }
                .buttonStyle(InnerPressStyle())
                .accessibilityLabel("Show the playing album")
                key(Self.keys(state)[0], "Previous song") { InnerBarArrow().frame(width: Self.arrow, height: Self.arrow) }
                key(Self.keys(state)[1], state.isPlaying ? "Pause" : "Play") {
                    ZStack {
                        if !m.barHasLine { InnerBarRing(fraction: Self.ring(state, ref)) }
                        InnerBarPlayMark(playing: state.isPlaying)
                            .frame(width: m.barHasLine ? Self.lineMark : Self.mark, height: m.barHasLine ? Self.lineMark : Self.mark)
                    }
                }
                key(Self.keys(state)[2], "Next song") {
                    InnerBarArrow().scaleEffect(x: -1, y: 1).frame(width: Self.arrow, height: Self.arrow)
                }
            }
            .padding(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: m.barHasLine ? 10 : 12))
            .frame(width: CGFloat(m.barWidth), height: CGFloat(m.barHeight))
            .overlay(alignment: .topLeading) {
                if m.barHasLine {
                    InnerProgressRow(state: state, ref: ref)
                        .opacity(toast == nil ? 1 : 0)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: toast)
                        .allowsHitTesting(false)
                }
            }
            .foregroundStyle(Color.white)
            .background {
                let shape = RoundedRectangle(cornerRadius: CGFloat(m.barRadius), style: .circular)
                shape.fill(Color.white.opacity(0.13))
                    .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
            }
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(m.barRadius), style: .circular))
            .offset(x: CGFloat(m.barLeft), y: CGFloat(m.barTop))
        }
    }

    /// The bar's cover, `barCover` square with radius 7, or the empty cover.
    private func cover(_ ref: TrackRef) -> some View {
        let track = state.track(ref), side = CGFloat(measures.barCover)
        let ids = CoverSize.ids(small: track?.coverID, large: track?.largeCoverID, pixels: side * displayScale)
        return Group {
            if let image = CoverSize.image(ids, in: artwork) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill()
            } else {
                InnerEmptyCover(side: side)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .circular))
    }

    /// The cover and the two lines, or the message in their place (Designer 2's answer 4).
    private func song(_ ref: TrackRef, toast: String?) -> some View {
        let track = state.track(ref)
        let words = ref == state.current ? Labels.now(in: state) : nil
        return HStack(spacing: 12) {
            cover(ref)
            ZStack(alignment: .leading) {
                InnerDuoLines(title: words?.title ?? track?.title ?? state.words.service,
                              artist: words?.artist ?? track?.artist ?? "", room: Self.duoRoom(measures))
                    .id(ref.playlist + "\u{1F}" + ref.track)  // a new song starts from the left
                    .opacity(toast == nil ? 1 : 0)
                InnerBarMessage(text: toast ?? "", room: Self.duoRoom(measures))
                    .opacity(toast == nil ? 0 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: toast)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func key<L: View>(_ action: Action, _ name: String, @ViewBuilder label: () -> L) -> some View {
        Button { input(action) } label: { label().frame(width: Self.button, height: Self.button).contentShape(Circle()) }
            .buttonStyle(InnerPressStyle())
            .accessibilityLabel(name)
    }

    /// The three keys' actions: previous, play/pause, next. They are the lock card's keys, which act
    /// on the song that plays whatever screen the outer display keeps under this one (Codex on
    /// #1214: a plain `.prev` moved a Cover Flow kept there). With nothing played yet, Play starts
    /// the bar's song (`.barPlay`).
    static func keys(_ state: AppState) -> [Action] {
        [.transport(.prev), state.current == nil ? .barPlay : .transport(.playPause), .transport(.next)]
    }

    /// The Duo bar's room for the song, the artist and a message (#1252): the bar less its
    /// paddings (10 and 12), the cover and its 12 gap, and the three keys with 4 before each.
    static func duoRoom(_ m: InnerMeasures) -> CGFloat {
        CGFloat(m.barWidth - 10 - m.barCover - 12 - 3 * (4 + Double(button)) - 12)
    }

    /// The ring's share of the bar's song: none with nothing played (spec 7), else its place.
    static func ring(_ state: AppState, _ ref: TrackRef) -> Double {
        guard state.current != nil, let length = state.track(ref)?.duration, length > 0 else { return 0 }
        return min(max(state.t / length, 0), 1)
    }
}

/// The mock's `.ic:active { opacity: .6 }`.
struct InnerPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.6 : 1) }
}

/// The mock's `#ring`: 20 from the center of the 44 point key, 2.5 wide; the track white 20 %, the
/// place white with round ends from the top, clockwise. Under 0.2 % the place does not show.
struct InnerBarRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.2), lineWidth: 2.5)
            if fraction >= 0.002 {
                Circle().trim(from: 0, to: fraction)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: 40, height: 40)
    }
}

/// The mock's previous mark (24 point box): two rounded triangles pointing left. Next is its mirror.
struct InnerBarArrow: View {
    var body: some View {
        SwiftUI.Canvas { c, size in
            let k = size.width / 24
            var p = Path()
            for dx in [0.0, 9.5] {
                func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: (x + dx) * k, y: y * k) }
                p.move(to: pt(12, 6.6)); p.addLine(to: pt(12, 17.4))
                p.addCurve(to: pt(10.8, 18), control1: pt(12, 18), control2: pt(11.3, 18.4))
                p.addLine(to: pt(3, 12.6))
                p.addQuadCurve(to: pt(3, 11.4), control: pt(2.458, 12))  // the mock's `a.8.8` tip
                p.addLine(to: pt(10.8, 6))
                p.addCurve(to: pt(12, 6.6), control1: pt(11.3, 5.6), control2: pt(12, 6))
                p.closeSubpath()
            }
            c.fill(p, with: .foreground)
        }
    }
}

/// The mock's play mark and pause mark (24 point box, drawn at 19).
struct InnerBarPlayMark: View {
    let playing: Bool

    var body: some View {
        SwiftUI.Canvas { c, size in
            let k = size.width / 24
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * k, y: y * k) }
            var p = Path()
            if playing {
                for x in [5.5, 13.7] {
                    p.addRoundedRect(in: CGRect(x: x * k, y: 4.5 * k, width: 4.8 * k, height: 15 * k),
                                     cornerSize: CGSize(width: 1.4 * k, height: 1.4 * k), style: .circular)
                }
            } else {
                p.move(to: pt(7, 5)); p.addLine(to: pt(7, 19))
                p.addCurve(to: pt(8.5, 19.8), control1: pt(7, 19.8), control2: pt(7.8, 20.2))
                p.addLine(to: pt(19.5, 12.8))
                p.addCurve(to: pt(19.5, 11.2), control1: pt(20.1, 12.4), control2: pt(20.1, 11.6))
                p.addLine(to: pt(8.5, 4.2))
                p.addCurve(to: pt(7, 5), control1: pt(7.8, 3.8), control2: pt(7, 4.2))
                p.closeSubpath()
            }
            c.fill(p, with: .foreground)
        }
    }
}

/// Shuffle and Repeat, top right of the song page (spec 8): the same settings as on the front
/// screen. Off is white 48 %, on is white. The mock's `#mix` and `#rep`: 44 point keys, the
/// marks 23 x 20.125 (their 16 x 14 drawing at 1.4375), Repeat 1 point over Shuffle and 10 past
/// the header's right padding (`margin: 0 -11px 0 -10px`).
struct InnerMixButtons: View {
    let state: AppState
    /// Between the two keys (they overlap): 1 on the Duo, 2 on a phone on its side (mock `#mix`, `#rep`).
    var gap: CGFloat = -1
    var input: @MainActor (Action) -> Void = { _ in }

    var body: some View {
        HStack(spacing: gap) {
            Button { input(.toggleShuffle) } label: { mark(InnerShuffleMark(), on: state.shuffle) }
                .buttonStyle(InnerPressStyle())
                .accessibilityLabel("Shuffle")
                .accessibilityAddTraits(state.shuffle ? AccessibilityTraits.isSelected : AccessibilityTraits())
            Button { input(.cycleRepeat) } label: {
                mark(InnerRepeatMark(one: state.repeatMode == .one), on: state.repeatMode != .off)
            }
            .buttonStyle(InnerPressStyle())
            .accessibilityLabel("Repeat \(state.repeatMode.rawValue.lowercased())")
        }
        .padding(.trailing, -10)
    }

    private func mark<M: View>(_ mark: M, on: Bool) -> some View {
        mark.frame(width: 23, height: 20.125)
            .opacity(on ? 1 : 0.48)
            .frame(width: InnerBar.button, height: InnerBar.button)
            .contentShape(Circle())
    }
}

/// The mock's Shuffle mark (16 x 14): two crossing lines, each with its arrow head; the line
/// under is cut where the other crosses it (the mock's mask `k1`, 3.29 wide).
struct InnerShuffleMark: View {
    var body: some View {
        SwiftUI.Canvas { c, size in
            let k = size.width / 16
            func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * k, y: y * k) }
            func line(from a: Double, to b: Double) -> Path {
                var p = Path()
                p.move(to: pt(1.5, a)); p.addLine(to: pt(3.2, a))
                p.addCurve(to: pt(11, b), control1: pt(6.6, a), control2: pt(7.6, b))
                p.addLine(to: pt(12.4, b))
                return p
            }
            let down = line(from: 3.7, to: 10.3), up = line(from: 10.3, to: 3.7)
            c.drawLayer { l in
                l.stroke(down, with: .color(.white), style: StrokeStyle(lineWidth: 1.85 * k, lineCap: .round))
                l.blendMode = .destinationOut
                l.stroke(up, with: .color(.black), lineWidth: 3.29 * k)
            }
            c.stroke(up, with: .color(.white), style: StrokeStyle(lineWidth: 1.85 * k, lineCap: .round))
            for y in [10.3, 3.7] { InnerMixHead.draw(in: &c, k: k, y: y, width: 1.05) }
        }
    }
}

/// The mock's Repeat mark (16 x 14): a rounded loop with an arrow head at the top right; the
/// loop is cut around the head (mask `k2`). Repeat One adds a filled circle at the bottom left
/// with a cut "1" in it, and cuts the loop around the circle (masks `k3`, `k4`).
struct InnerRepeatMark: View {
    let one: Bool

    var body: some View {
        SwiftUI.Canvas { c, size in
            let k = size.width / 16
            let dot = CGPoint(x: 3.73 * k, y: 11 * k)
            func circle(_ r: Double) -> Path { Path(ellipseIn: CGRect(x: dot.x - r * k, y: dot.y - r * k, width: 2 * r * k, height: 2 * r * k)) }
            c.drawLayer { l3 in
                l3.drawLayer { l2 in
                    let loop = Path(roundedRect: CGRect(x: 1.33 * k, y: 3.7 * k, width: 13.34 * k, height: 7.8 * k),
                                    cornerRadius: 3.9 * k, style: .circular)
                    l2.stroke(loop, with: .color(.white), lineWidth: 1.85 * k)
                    l2.blendMode = .destinationOut
                    InnerMixHead.draw(in: &l2, k: k, y: 3.7, width: 2.49)
                }
                var bar = Path()
                bar.move(to: CGPoint(x: 8 * k, y: 3.7 * k)); bar.addLine(to: CGPoint(x: 12.2 * k, y: 3.7 * k))
                l3.stroke(bar, with: .color(.white), lineWidth: 1.85 * k)
                InnerMixHead.draw(in: &l3, k: k, y: 3.7, width: 1.05)
                if one {
                    l3.blendMode = .destinationOut
                    l3.fill(circle(4.35), with: .color(.black))
                }
            }
            if one {
                c.drawLayer { l4 in
                    l4.fill(circle(3.7), with: .color(.white))
                    l4.blendMode = .destinationOut
                    var digit = Path()
                    digit.move(to: CGPoint(x: 2.85 * k, y: 10.05 * k))
                    digit.addLine(to: CGPoint(x: 4.1 * k, y: 9.1 * k)); digit.addLine(to: CGPoint(x: 4.1 * k, y: 13 * k))
                    l4.stroke(digit, with: .color(.black),
                              style: StrokeStyle(lineWidth: 1.05 * k, lineCap: .round, lineJoin: .round))
                }
            }
        }
        // #1230: the disc ends at 14.7, below the 14 high drawing, as in the mock. The canvas
        // reaches below the mark's frame so the disc is not cut; the frame and `k` stay.
        .padding(.bottom, -Self.below)
    }

    /// How far the canvas reaches under the mark's frame, in points (the disc needs 1 at 23 wide).
    static let below: CGFloat = 3
}

/// The arrow head of both marks: the triangle (12.37, y - 1.89), (14.74, y), (12.37, y + 1.89),
/// filled and stroked `width` wide with round corners.
enum InnerMixHead {
    static func draw(in c: inout GraphicsContext, k: CGFloat, y: Double, width: Double) {
        var p = Path()
        p.move(to: CGPoint(x: 12.37 * k, y: (y - 1.89) * k))
        p.addLine(to: CGPoint(x: 14.74 * k, y: y * k))
        p.addLine(to: CGPoint(x: 12.37 * k, y: (y + 1.89) * k))
        p.closeSubpath()
        c.fill(p, with: .color(.white))
        c.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: width * k, lineJoin: .round))
    }
}
