#if os(macOS)
import AppKit
#else
import UIKit  // CLA-202
#endif
import ClasifyCore
import SwiftUI

/// Now Playing, laid out like the photo (round 7, card U): the shuffle and repeat icons at the top
/// right, the tilted 127 point cover on the left, the track on its right, and the progress,
/// volume or slider row at the bottom. The points are the mockup's, from the top left of the
/// 300 x 206 area under the title bar.
struct PocketNowPlaying: View {
    let state: AppState
    let input: @MainActor (Action) -> Void
    /// The cover is not drawn while Cover Flow's middle cover still flies to its place (card CI).
    var hidesCover = false
    /// CLA-328: which parts draw. Cover Flow's leap draws the cover and the rest as two layers,
    /// so the rest can fade in while the cover shows at full strength from the landing.
    var part: Part = .all
    enum Part { case all, cover, extras }
    @Environment(\.artwork) private var artwork
    /// Dark Mode: the screen's colors.
    @Environment(\.pocketPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The last cover that showed, by cover ID. It stays while the next track's cover loads,
    /// and while the same cover loads again, so the square does not flash.
    @State private var lastCover: CoverArt.Shown?
    /// #1232 (log only): when this view first showed, for the square line's view age.
    @State private var bornAt: Double?
    @Environment(\.nowCoverSquareLog) private var squareLog
    /// CLA-202: the cover's and the text's places (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m
    /// With `m.pointsPerUnit`, the cover's pixels, so the phone asks for the large cover.
    @Environment(\.displayScale) private var displayScale

    /// The cover's side on the Mac (`PocketMeasures.nowCoverSide`), and the left edge of the
    /// four bars and their width.
    static let coverSide: CGFloat = PocketMeasures().nowCoverSide
    static let barLeft: CGFloat = 54.6, barWidth: CGFloat = 191.4
    /// A cover that loads late fades in over 0.2 s; the audio quality mark does the same (#806).
    static let coverFade = Animation.easeInOut(duration: 0.2)

    /// #806: how the audio quality mark changes. A new mark fades in (`coverFade`); none fades
    /// with Reduce Motion on, as the time bar's tip fade, and a mark that goes away goes at once.
    static func badgeFade(_ badge: AudioBadge?, reduceMotion: Bool) -> Animation? {
        badge == nil || reduceMotion ? nil : coverFade
    }

    var body: some View {
        // CLA-385 (log only): the time of this body, a span in the move lines' slow steps.
        MainWork.shared.measure("body:PocketNowPlaying") { pocketNowPlayingBody }
    }

    @ViewBuilder private var pocketNowPlayingBody: some View {
        let waiting = state.top.screen.nowLoadingList != nil
        if state.features.playOpensNow && part == .all && (waiting || state.current != nil) {
            // CLA-347: the empty form while the song comes, then the song arrives in place.
            // Now Playing with no song draws nothing, as built.
            LoadClock(loading: waiting, length: Self.arrivalLength) { phase, time in
                arriving(waiting ? nil : Labels.now(in: state), phase: phase, time: time)
            }
        } else if let now = Labels.now(in: state) {
            ZStack(alignment: .topLeading) {
                if part != .extras { coverPlace(now) }
                if part != .cover { extras(now) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// CLA-219: the cover always shows (the Album Art setting is gone).
    private func coverPlace(_ now: Labels.NowText) -> some View {
        cover(now).offset(x: m.nowCoverLeft, y: m.nowCoverTop).opacity(hidesCover ? 0 : 1)
            .modifier(CoverTapGesture(on: state.coverTapAlbum != nil) { input(.nowCoverTap) })
    }

    // MARK: CLA-347, the empty Now Playing (spec design-review/iphone-cx/loading/play-loading-build-spec.md)

    /// The arrival's fades: the play mark, the times and the bar.
    static let arrivalFade = Animation.easeInOut(duration: LoadArrival.rowTime)
    /// The four text lines arrive 40 ms apart, 0.2 s each; the empty cover and the sweep go in 0.3 s.
    static let arrivalLength = max(LoadArrival.rowStep * 3 + LoadArrival.rowTime, LoadArrival.coverTime, LoadArrival.sweepFade)
    /// The line shapes' widths (title, artist, album, count) and the times' (elapsed, remaining):
    /// fixed and balanced, never set by a text.
    static let lineShapes: [CGFloat] = [100, 76, 56, 34], timeShapes: (CGFloat, CGFloat) = (22, 27)

    /// Now Playing on the iPhone. While the list reads (`now` nil): the empty cover, the line
    /// shapes, the bottom row's shapes and the sweep, under the built icons. When the song is
    /// there: the real cover lies under the empty one, which fades out (0.3 s); the shapes go at
    /// once and the four lines fade in top to bottom; the times and the bar fade in (0.2 s); the
    /// sweep fades out (0.3 s). Over (or never loading): Now Playing as built.
    private func arriving(_ now: Labels.NowText?, phase: LoadPhase, time: Double) -> some View {
        ZStack(alignment: .topLeading) {
            if let now { coverPlace(now) }
            if phase != .over { emptyForm(phase, time: time) }
            if let now { extras(now, age: phase.age, icons: false) }
            icons
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The empty form's parts, faded by the arrival.
    private func emptyForm(_ phase: LoadPhase, time: Double) -> some View {
        let age = phase.age
        return ZStack(alignment: .topLeading) {
            emptyCover.offset(x: m.nowCoverLeft, y: m.nowCoverTop)
                .opacity(phase.loading ? 1 : 1 - LoadArrival.covers(since: age))
            Group {
                ForEach(0..<4, id: \.self) { i in
                    let size: CGFloat = i == 0 ? 15.1 : 11.7
                    TextLineShape(size: size, bold: true, width: Self.lineShapes[i],
                                  color: i == 0 ? palette.shapeFirst : palette.shapeSecond, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: size)
                        .offset(y: m.nowTextTops[i])
                }
            }
            .frame(width: Pocket.screenWidth - m.nowTextLeft - 8, alignment: .leading)
            .offset(x: m.nowTextLeft + 1)
            .opacity(phase.loading ? 1 : 0)  // the shapes go at once
            barRow {
                TextLineShape(size: 11.7, bold: true, width: Self.timeShapes.0, color: palette.shapeSecond, alignment: .leading)
            } bar: {
                RoundedRectangle(cornerRadius: ShapeRow.radius).fill(palette.shapeSecond).frame(height: Pocket.softBarHeight)
            } trailing: {
                TextLineShape(size: 11.7, bold: true, width: Self.timeShapes.1, color: palette.shapeSecond, alignment: .trailing)
            }
            .opacity(phase.loading ? 1 : 1 - LoadArrival.row(0, since: age))
            if !reduceMotion {
                LoadingSweep(phase: LoadArrival.phase(at: time))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .opacity(LoadArrival.sweep(loading: phase.loading, since: age))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // VoiceOver reads "Loading…" as on a loading list; the parts that fade out say nothing.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading…")
        .accessibilityHidden(!phase.loading)
    }

    /// The built empty cover (no song), with its reflection and tilt.
    private var emptyCover: some View {
        let art = CoverArt(image: nil, notesSize: 80)
        let side = m.nowCoverSide
        return VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped().modifier(CoverEdgeLine())
            art.reflection(side: side, height: m.nowReflection, fade: m.nowReflectionFade)
        }
        .modifier(FlatTilt(perspective: m.nowTilt))
        .accessibilityHidden(true)
    }

    /// Everything but the cover: the track's text, the audio quality mark, the icons and the
    /// bottom row. `age`: the seconds since the song filled the empty Now Playing (CLA-347), so
    /// the lines and the bottom row fade in; nil = all at full. `icons`: false where the caller
    /// draws them (they stay through the arrival).
    @ViewBuilder private func extras(_ now: Labels.NowText, age: Double? = nil, icons withIcons: Bool = true) -> some View {
        let left: CGFloat = m.nowTextLeft
        Group {
            // Keyed by the track, and by its text, which can arrive after the track starts.
            NowLines(now: now, age: age)
                .id([state.current?.playlist, state.current?.track, now.title, now.artist, now.list])
            line(now.count, size: 11.7, color: palette.nowCount, top: m.nowTextTops[3])
                .opacity(LoadArrival.row(3, since: age))
        }
        .frame(width: Pocket.screenWidth - left - 8, alignment: .leading)
        .offset(x: left)
        // CLA-272: the iPhone only. #806: the player reports the quality about 1 s after
        // the song starts, so the mark fades in then, as a late cover does. A mark that is
        // known when the screen opens comes with the screen; one that goes away goes at once.
        ZStack(alignment: .topLeading) {
            if let badge = state.audioBadge {
                badgeLine(badge, count: now.count).id(badge).transition(.opacity)
            }
        }
        .offset(x: left)
        .animation(Self.badgeFade(state.audioBadge, reduceMotion: reduceMotion), value: state.audioBadge)
        if withIcons { icons }
        bottom(now).opacity(LoadArrival.row(0, since: age))
    }

    /// The time bar's times: bold 11.7 with even digits, at final pixels on the phone.
    static func timeText(_ time: String) -> some View {
        SharpText { b in Text(time).font(.helvetica(11.7 * b, bold: true)).monospacedDigit() }
    }

    /// One line of the track's text. The mockup sets each line's box to its font size, at `top`.
    private func line(_ text: String, size: CGFloat, color: Color, top: CGFloat) -> some View {
        FadeLine(Text(text), type: PocketType(size, bold: true)).font(.helvetica(size, bold: true)).foregroundStyle(color)
            .frame(height: size)
            .offset(y: top)
    }

    /// CLA-272: the audio quality mark hangs from the count line's baseline. A hidden copy of
    /// the count, set as `line` sets it, gives that baseline; the count line itself is unchanged.
    /// Set through `pocketFont` as the count line is (`FadeLine`, `SharpText`), so on the phone the
    /// mark hangs from the sharp count's baseline (#1022).
    private func badgeLine(_ badge: AudioBadge, count: String) -> some View {
        Text(count).pocketFont(11.7, bold: true).lineLimit(1).fixedSize()
            .frame(height: 11.7)
            .hidden()
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) { AudioBadgeLine(badge: badge) }
            .offset(y: m.nowTextTops[3])
    }

    /// Shuffle and repeat, dark when on and dimmed when off, 12 points from the right and 7 under
    /// the title bar. A click changes them.
    private var icons: some View {
        HStack(spacing: 10) {
            Button { input(.toggleShuffle) } label: {
                ModeIcon(kind: .shuffle).foregroundStyle(iconColor(state.shuffle))
                    .widerHitArea()
            }
            .accessibilityLabel(state.shuffle ? "Shuffle on" : "Shuffle off")
            Button { input(.cycleRepeat) } label: {
                ModeIcon(kind: state.repeatMode == .one ? .repeatOne : .repeatAll)
                    .foregroundStyle(iconColor(state.repeatMode != .off))
                    .widerHitArea()
            }
            .accessibilityLabel("Repeat \(state.repeatMode.rawValue)")
        }
        .buttonStyle(.plain)
        .frame(height: 14)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 12)
        .offset(y: 7)
    }

    private func iconColor(_ on: Bool) -> Color { on ? palette.modeOn : palette.modeOff }

    /// The 126.6 point cover with its 46 point reflection (CLA-228), tilted as in the photo (on the Mac;
    /// `PocketMeasures` gives each body's).
    private func cover(_ now: Labels.NowText) -> some View {
        // The large cover when it is drawn over 300 pixels (the phone), else the default one.
        // Asking for a cover also starts its load.
        let ids = CoverSize.ids(small: now.coverID, large: now.largeCoverID,
                                pixels: m.coverPixels(m.nowCoverSide, displayScale: displayScale))
        let fresh: CGImage? = ids.reduce(nil) { found, id in found ?? artwork.image(for: id) }
        // #1232: after the flight from Cover Flow or its song panel, the flown album cover stands
        // in while the song's own cover loads (a library song can have its own cover ID), so the
        // square does not show between the two. Only where the square would show: the song's
        // cover and the last cover come first. A song with no cover, or whose cover failed or
        // never loads, keeps the square as before. Looked up only then, so it asks nothing else.
        let shown = CoverArt.shown(
            fresh: fresh, coverID: now.coverID, pending: ids.contains { artwork.isPending($0) }, last: lastCover
        ) {
            guard !ids.allSatisfy({ artwork.hasFailed($0) }), let album = Self.flownAlbum(state) else { return nil }
            return CoverSize.album(album, small: state.albumCovers, large: state.albumLargeCovers,
                                   pixels: m.coverPixels(m.flowPixelSide, displayScale: displayScale), in: artwork)
        }
        let art = CoverArt(image: shown, notesSize: 80)
        let side = m.nowCoverSide
        return VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped().modifier(CoverEdgeLine())
            art.reflection(side: side, height: m.nowReflection, fade: m.nowReflectionFade)
        }
        .animation(Self.coverFade, value: shown.map(ObjectIdentifier.init))
        // #824: flat into one layer first, then tilted once. Tilted on their own, the cover's
        // bottom edge and the reflection's top edge were two anti-aliased edges on one slanted
        // line, and the background showed through at each pixel step (light dashes on the iPhone).
        .modifier(FlatTilt(perspective: m.nowTilt))
        .accessibilityHidden(true)
        .onChange(of: fresh.map(ObjectIdentifier.init), initial: true) {
            if let fresh, let id = now.coverID { lastCover = CoverArt.Shown(coverID: id, image: fresh) }
        }
        // #1232 (log only): the square shows for a song that has a cover.
        .onChange(of: shown == nil && now.coverID != nil, initial: true) { _, square in
            guard square, let squareLog else { return }
            let age = bornAt.map { Date.timeIntervalSinceReferenceDate - $0 } ?? 0
            squareLog(NowCoverSquareAsk(ids: ids, lastSame: lastCover.map { last in ids.contains(last.coverID) || last.coverID == now.coverID },
                                        afterFlight: Self.flownAlbum(state) != nil, age: age))
        }
        .onAppear { if bornAt == nil { bornAt = Date.timeIntervalSinceReferenceDate } }
    }

    /// #1232: the album whose cover flew to Now Playing: over Cover Flow's song panel (card AH)
    /// or over the covers (card CI 397 A). Nil otherwise.
    static func flownAlbum(_ state: AppState) -> String? {
        guard state.stack.count >= 2 else { return nil }
        let under = state.stack[state.stack.count - 2]
        if state.nowOverPanel, case .albumPanel(let album) = under.screen { return album }
        guard state.nowOverCovers else { return nil }
        let albums = state.coverFlowAlbums
        return albums.indices.contains(under.sel) ? albums[under.sel].id : nil
    }

    /// The slider, the volume bar after a volume turn, or the progress bar.
    @ViewBuilder private func bottom(_ now: Labels.NowText) -> some View {
        if let slider = Labels.slider(in: state) {
            SliderView(slider: slider)
        } else if state.nowMode == .volume && state.overlayUntil > 0 {
            // The reducer sets overlayUntil when the wheel changes the volume and clears it on a later tick.
            barRow {
                IconView(.speaker, width: 13, height: 13)
            } bar: {
                SoftBar(fraction: Double(state.volume) / 100)
            } trailing: {
                IconView(.speakerLoud, width: 16, height: 14)
            }
            .foregroundStyle(palette.times)
            .accessibilityElement()
            .accessibilityLabel("Volume \(state.volume) percent")
        } else {
            let fraction = now.duration > 0 ? state.t / now.duration : 0
            barRow {
                Self.timeText(Labels.time(state.t))
            } bar: {
                if state.nowMode == .scrub { ScrubTrack(fraction: fraction) } else { SoftBar(fraction: fraction) }
            } trailing: {
                Self.timeText("-" + Labels.time(now.duration - state.t))
            }
            .font(.helvetica(11.7, bold: true))
            .foregroundStyle(palette.times)
            .monospacedDigit()  // the Mac's; `timeText` has its own
            // Card BA, change 195: a play/pause or next tip takes the time bar's place. The bar
            // fades out over 0.4 s, and comes back after the tip.
            .opacity(tipShows ? 0 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: tipShows)
        }
    }

    private var tipShows: Bool {
        // The tour's steps 2 and 3 too (card BA.1): no bar and no times under the tip.
        // CLA-163, card CE look A: the menu bar hint's device label too.
        state.hintTip && state.toast.isEmpty
            && ([.playPause, .next, .tourNext, .tourMenu, .tourMenuBar].contains(state.hint))
    }

    /// The bottom row: a 33.6 point slot, the 191.4 point bar and a 38.4 point slot, 21 points
    /// from the left, 22 points tall and 13.6 above the bottom (+ `nowRowLift`, CLA-305).
    private func barRow<L: View, B: View, T: View>(
        @ViewBuilder leading: () -> L, @ViewBuilder bar: () -> B, @ViewBuilder trailing: () -> T
    ) -> some View {
        HStack(spacing: 0) {
            leading().frame(width: Self.barLeft - 21, alignment: .leading)
            bar().frame(width: Self.barWidth)
            trailing().frame(width: 38.4, alignment: .trailing)
        }
        .padding(.leading, 21)
        .frame(height: 22)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 13.6 + m.nowRowLift)
    }
}

/// The shuffle or repeat slider, with its bar exactly where the progress bar is (Jason, 22:16 JST): the stops over the bar, each
/// centered on its place and black when chosen, a round knob, and the name under the bar. #820: the knob takes the
/// progress bar's fill, and the track its white reflection.
struct SliderView: View {
    let slider: Labels.Slider
    /// CLA-202: on the iPhone's taller screen, down with the progress bar.
    @Environment(\.pocketMeasures.sliderDrop) private var drop
    /// CLA-305: and up with the bottom row.
    @Environment(\.pocketMeasures.nowRowLift) private var lift
    private var down: CGFloat { drop - lift }
    /// Dark Mode: the screen's colors.
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        let count = slider.stops.count
        let fraction = count > 1 ? Double(slider.index) / Double(count - 1) : 0
        let left = PocketNowPlaying.barLeft, width = PocketNowPlaying.barWidth
        ZStack(alignment: .topLeading) {
            ForEach(Array(slider.stops.enumerated()), id: \.offset) { i, stop in
                let x = left + width * (count > 1 ? CGFloat(i) / CGFloat(count - 1) : 0)
                Text(stop)
                    .pocketFont(11.7, bold: true)
                    .foregroundStyle(i == slider.index ? palette.sliderChosen : palette.sliderOther)
                    .fixedSize()
                    .frame(width: 0, height: 11.7)  // centered on x
                    .offset(x: x, y: 159.3 + down)
            }
            palette.barTrack.fill
                .frame(width: width, height: Pocket.softBarHeight)
                .overlay(alignment: .leading) {
                    Circle().fill(Pocket.progressFill)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                        .frame(width: 16, height: 16)
                        .frame(width: 0)
                        .offset(x: width * fraction)
                }
                .background(alignment: .topLeading) {
                    SoftBar.reflection(fill: 0, palette).offset(y: Pocket.softBarHeight)
                }
                .offset(x: left, y: 174.8 + down)
            Text(slider.name)
                .pocketFont(11.7, bold: true)
                .foregroundStyle(palette.sliderName)
                .frame(width: Pocket.screenWidth, height: 11.7)
                .offset(y: 191.5 + down)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("\(slider.name): \(slider.stops[slider.index])")
    }
}

/// The 13.2 point progress and volume bar: white, with no border. CLA-264: a soft reflection
/// under it, and (CLA-273) its own fill; #820: the volume bar too.
struct SoftBar: View {
    let fraction: Double
    /// Dark Mode: the screen's colors.
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        GeometryReader { geo in
            let fill = geo.size.width * min(max(fraction, 0), 1)
            palette.barTrack.fill
                .overlay(alignment: .leading) {
                    Pocket.progressFill.frame(width: fill)
                }
                .overlay(alignment: .topLeading) {
                    Self.reflection(fill: fill, palette).offset(y: geo.size.height)
                }
        }
        .frame(height: Pocket.softBarHeight)
    }

    /// 9 tall from the bar's bottom edge, same left and width: light blue under the fill, white under the empty
    /// track, then faded out top to bottom. An overlay, so the bar row's layout does not change.
    static func reflection(fill: CGFloat, _ palette: PocketPalette) -> some View {
        HStack(spacing: 0) {
            palette.barReflectionFill.fill.frame(width: fill)  // CLA-273: under the "Blue 1" fill
            palette.barReflectionEmpty.fill
        }
        .frame(height: 9)
        .mask(LinearGradient.vertical(.black, .clear))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The scrub bar: a 14 x 18 diamond on the empty bar. #820: the diamond takes the progress bar's
/// fill, and the track its white reflection.
struct ScrubTrack: View {
    let fraction: Double
    /// Dark Mode: the screen's colors.
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        GeometryReader { geo in
            palette.barTrack.fill
                .background(alignment: .topLeading) {
                    SoftBar.reflection(fill: 0, palette).offset(y: geo.size.height)
                }
                .overlay(alignment: .leading) {
                    Diamond().fill(Pocket.progressFill).frame(width: 14, height: 18)
                        .frame(width: 0)
                        .offset(x: geo.size.width * min(max(fraction, 0), 1))
                }
        }
        .frame(height: Pocket.softBarHeight)
        .accessibilityLabel("Scrubbing")
    }
}

/// Dark Mode: a thin line inside a cover's edge (`PocketPalette.coverEdge`), so a dark cover does
/// not run into the dark screen. White and the Mac have none. The reflection has none.
struct CoverEdgeLine: ViewModifier {
    @Environment(\.pocketPalette) private var palette

    func body(content: Content) -> some View {
        content.overlay {
            if let edge = palette.coverEdge { Rectangle().strokeBorder(edge, lineWidth: PocketPalette.coverEdgeWidth) }
        }
    }
}

struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.addLines([
                CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.midY),
                CGPoint(x: rect.midX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.midY),
            ])
            p.closeSubpath()
        }
    }
}

/// CLA-257: a tap (iPhone) or a click (Mac) on Now Playing's cover opens its album in Cover
/// Flow. Only where the state says the cover takes it (`coverTapAlbum`), so a cover that opens
/// nothing does not click. The picture does not change.
private struct CoverTapGesture: ViewModifier {
    let on: Bool
    let tap: () -> Void

    func body(content: Content) -> some View {
        if on {
            content.contentShape(Rectangle()).onTapGesture(perform: tap)
                // The cover itself is hidden from VoiceOver; the tap is a button there (Codex on #767).
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Album cover")
                .accessibilityHint("Opens the album in Cover Flow")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { tap() }
        } else {
            content
        }
    }
}

extension View {
    /// A plain button takes a click only on the drawn pixels of its label. This makes the whole
    /// box around the label, plus `inset` points on each side, take the click, with no change
    /// to the layout. The shuffle and repeat icons are 10 points apart, so 5 points on each side
    /// keep their targets apart: each is 24 x 22 points.
    func widerHitArea(_ inset: CGFloat = 5) -> some View {
        padding(inset).contentShape(Rectangle()).padding(-inset)
    }
}

/// The title, artist and playlist lines (round 8, card AA). A line wider than its room has no
/// "…": it is cut, and its last 22 points fade out. A line that fits has no fade. The long
/// lines scroll once each, in turn, with a rest between, as `Labels.nowScroll` says; the fade
/// stays at the right edge while the text moves. A new track makes a new view, so the turns
/// start again.
/// One measured width per line decides both the fade and the turns, so they always agree.
struct NowLines: View {
    let now: Labels.NowText
    /// CLA-347: the seconds since the song filled the empty Now Playing: the lines fade in top to
    /// bottom (`LoadArrival.row`). Nil: at full.
    var age: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    /// Dark Mode: the screen's colors.
    @Environment(\.pocketPalette) private var palette
    /// CLA-202: the lines' tops and room (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m
    @State private var start = Date.timeIntervalSinceReferenceDate

    private var lines: [(text: String, size: Double, color: Color, top: CGFloat)] {
        let top = m.nowTextTops
        return [(now.title, 15.1, palette.nowTitle, top[0]), (now.artist, 11.7, palette.nowLine, top[1]), (now.list, 11.7, palette.nowLine, top[2])]
    }

    /// A line's width in bold Helvetica Neue, the font `Font.helvetica` draws it in.
    static func width(_ text: String, size: Double) -> Double {
        let font = PlatformFont(name: "HelveticaNeue-Bold", size: size) ?? .boldSystemFont(ofSize: size)
        return Double(ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width))
    }

    var body: some View {
        let room = m.nowRoom()
        let widths = lines.map { Self.width($0.text, size: $0.size) }
        let still = Labels.nowScroll(widths: widths, room: room, at: 0) == nil
        TimelineView(.animation(minimumInterval: m.scrollInterval, paused: still || reduceMotion || fixedTime != nil)) { context in
            let t = reduceMotion ? 0 : fixedTime ?? context.date.timeIntervalSinceReferenceDate - start
            let scroll = reduceMotion ? nil : Labels.nowScroll(widths: widths, room: room, at: t)
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { i in
                    let l = lines[i]
                    let shift = scroll.map { $0.line == i ? $0.shift : 0 } ?? 0
                    line(l.text, size: l.size, color: l.color, top: l.top, long: widths[i] > room, shift: shift)
                        .opacity(LoadArrival.row(i, since: age))
                }
            }
        }
    }

    @ViewBuilder
    private func line(_ text: String, size: Double, color: Color, top: CGFloat, long: Bool, shift: Double) -> some View {
        let label = Text(text).foregroundStyle(color)
        let type = PocketType(size, bold: true)
        Group {
            if long {
                // Cut, not truncated, and it starts at the left.
                Marquee.copies(label, shift: shift, type: type)
                    .clipped()
                    .mask { FadeMask() }
            } else {
                label.pocketFont(type).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: size)
        .offset(y: top)
    }
}

/// Now Playing's cover and its reflection as one flat layer, tilted once (`Tilt`, #824). The
/// built cover (`PocketNowPlaying.cover`) and the empty one (`emptyCover`) both go through this,
/// so they stay the same at the arrival (CLA-347).
///
/// CLA-361 (Jason's screenshot, build 116: hard pixel steps along the cover's slanted top edge):
/// Core Animation draws the tilted layer's inside smoothly, from its texture, but not the layer's
/// own outline. With the art opaque to the layer's edge, each pixel on the outline was all cover
/// or all background. The layer now has 1 clear point above and below the art, so the art's
/// slanted edges lie inside the layer and are drawn as smoothly as the rest. The negative padding
/// gives the layout back its size, so the tilt's origin (the art's top left) and every inner
/// pixel are as before. Not at the sides: the tilt keeps them upright, so they had no steps, and
/// with a clear point there the texture's filter bled a faint extra column beside each one.
struct FlatTilt: ViewModifier {
    var perspective: CGFloat
    /// The clear border above and below the art, in points.
    static let border: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .modifier(FlatLayer(border: Self.border))
            .modifier(Tilt(perspective: perspective))
    }
}

/// One flat layer (`drawingGroup`, #824) with `border` clear points above and below its content,
/// for a layer that a 3D effect turns or tilts afterwards (CLA-361 `FlatTilt`, CLA-363 Cover
/// Flow). Core Animation draws a turned layer's inside smoothly, from its texture, but not the
/// layer's own outline; with the clear points the content's top and bottom edges lie inside the
/// layer. The negative padding gives the layout back its size, so the effect's origin and every
/// inner pixel stay as before. Still one layer, so no extra offscreen pass; its texture is
/// `2 x border` points taller. Only above and below: the turns keep the sides upright, and a
/// clear column there would let the texture's filter bleed a faint extra column beside them.
struct FlatLayer: ViewModifier {
    /// The clear border above and below, in points. 0 = the plain `drawingGroup` (tests).
    var border: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(.vertical, border)
            .drawingGroup()
            .padding(.vertical, -border)
    }
}

/// #1232 (log only): what Now Playing asked when it showed the square for a song with a cover.
/// The app turns the IDs into kinds and yes/no answers; the play log gets no IDs or names.
public struct NowCoverSquareAsk: Sendable {
    /// The cover IDs asked, best first.
    public let ids: [String]
    /// The last cover shown has one of the asked IDs (or the song's); nil: no cover showed yet.
    public let lastSame: Bool?
    /// Now Playing came by a cover's flight (over Cover Flow or its song panel).
    public let afterFlight: Bool
    /// Seconds since this Now Playing view first showed.
    public let age: Double
}

extension EnvironmentValues {
    /// #1232 (log only): called when Now Playing shows the square for a song that has a cover.
    @Entry public var nowCoverSquareLog: (@MainActor @Sendable (NowCoverSquareAsk) -> Void)? = nil
}
