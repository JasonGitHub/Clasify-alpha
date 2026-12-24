import ClasifyCore
import QuartzCore
import SwiftUI

/// Skins 2 (#1170, plan section 12, part 7): the open album, as the mock's `#card`. One fold
/// `p` (`AppState.innerFold`: 0 the cover in the middle, 1 open) moves and grows the cover from
/// the middle to the left page, and turns the song page from behind it (180 degrees) onto the
/// right page (0) on the spine. Sizes are `InnerMeasures` design points; the frame scales them.
struct InnerSleeve: View {
    let state: AppState
    let album: Album
    let fold: Double
    let measures: InnerMeasures
    let cover: CGImage?
    /// The album's own dark color (`InnerBackdrop.tint`), for the song page; nil: the neutral dark.
    let tint: InnerBackdrop.RGB?
    /// False in tests: `ImageRenderer` draws no scroll view, so the rows are drawn where it opens.
    var scrolls = true
    var input: @MainActor (Action) -> Void = { _ in }

    /// The mock's `#card { perspective: 1900px }`, its origin on the spine at the page's middle.
    static let perspective: CGFloat = 1900

    var body: some View {
        let m = measures, p = CGFloat(min(max(fold, 0), 1))
        let w = CGFloat(m.pageSide), s = CGFloat(m.side), page = CGFloat(m.songPage)
        // The mock's `#turn`: translate and scale from the middle cover to the left page.
        let k = Self.mix(s / w, 1, p)
        let x = Self.mix(CGFloat(m.center) - s / 2, CGFloat(m.pagesLeft), p)
        let y = Self.mix(CGFloat(m.top), CGFloat(m.pagesTop), p)
        let a = 180 * (1 - p)
        let outer = Self.mix(12 * w / s, 14, p), inner = Self.mix(12 * w / s, 3, min(1, p * 1.6))
        ZStack(alignment: .topLeading) {
            // The song page's shadow lies behind both pages (the mock's `#leaf` box-shadow is
            // under `#face`): drawn first, so only the spine shade darkens the cover.
            if a < 90 {
                let pad = InnerCoverShadow.pad
                if let shadow = InnerCoverShadow.image(width: page, height: w) {
                    Image(decorative: shadow, scale: 1).resizable()
                        .frame(width: (page + 2 * pad) * k, height: (w + 2 * pad) * k)
                        .projectionEffect(ProjectionTransform(Self.turn(a, at: CGPoint(x: pad * k, y: (pad + w / 2) * k))))
                        .offset(x: x + (w - pad) * k, y: y - pad * k)
                }
            }
            InnerSleeveFace(cover: cover, outer: outer, inner: inner, open: p)
                .frame(width: w, height: w)
                .scaleEffect(k, anchor: .topLeading)
                .frame(width: w * k, height: w * k, alignment: .topLeading)
                .offset(x: x, y: y)
            if a < 90 {  // the page's back is not drawn (`backface-visibility: hidden`)
                InnerSongPage(state: state, album: album, measures: m, tint: tint, turn: a, scrolls: scrolls, input: input)
                    .frame(width: page, height: w)
                    .scaleEffect(k, anchor: .topLeading)
                    .frame(width: page * k, height: w * k, alignment: .topLeading)
                    .projectionEffect(ProjectionTransform(Self.turn(a, at: CGPoint(x: 0, y: w * k / 2))))
                    .offset(x: x + w * k, y: y)
            }
        }
        .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
    }

    static func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

    /// The page's `rotateY(a)` about its left edge at `anchor`, seen from 1900 in front of it.
    static func turn(_ degrees: CGFloat, at anchor: CGPoint) -> CATransform3D {
        var eye = CATransform3DIdentity
        eye.m34 = -1 / perspective
        var t = CATransform3DMakeTranslation(-anchor.x, -anchor.y, 0)
        t = CATransform3DConcat(t, CATransform3DMakeRotation(degrees * .pi / 180, 0, 1, 0))
        t = CATransform3DConcat(t, eye)
        return CATransform3DConcat(t, CATransform3DMakeTranslation(anchor.x, anchor.y, 0))
    }
}

/// The cover page (`#face` and `#sh`): the cover with its shadow, the outer corners round,
/// the spine's corners less so as it opens, a faint light edge and the spine's shade.
struct InnerSleeveFace: View {
    let cover: CGImage?
    let outer: CGFloat, inner: CGFloat
    let open: CGFloat

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: outer, bottomLeadingRadius: outer,
                                           bottomTrailingRadius: inner, topTrailingRadius: inner, style: .circular)
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(Color.black)
                .shadow(color: .black.opacity(0.42), radius: 25, y: 22)
            ZStack(alignment: .trailing) {
                if let cover {
                    Image(decorative: cover, scale: 1).resizable().interpolation(.high).scaledToFill()
                } else {
                    InnerEmptyCover(side: 450)
                }
                LinearGradient(stops: [.init(color: .black.opacity(0.34), location: 0), .init(color: .black.opacity(0.08), location: 0.4),
                                       .init(color: .clear, location: 1)], startPoint: .trailing, endPoint: .leading)
                    .frame(width: 34)
                    .opacity(open)
                shape.strokeBorder(Color.white.opacity(0.13), lineWidth: 0.75)
            }
            .clipShape(shape)
        }
    }
}

/// The song page (`#leaf`): the album's own dark color, its name and second line, and its songs;
/// or their wait, or Can't Reach (Designer 2's four answers, 12-23). Shuffle and Repeat come later.
struct InnerSongPage: View {
    let state: AppState
    let album: Album
    let measures: InnerMeasures
    let tint: InnerBackdrop.RGB?
    /// The page's turn in degrees (0 open): it darkens as it turns away.
    let turn: CGFloat
    var scrolls = true
    var input: @MainActor (Action) -> Void = { _ in }
    /// #1259: when the songs wait began, kept after the read ends for the shapes' arrival.
    @State private var waitSince = 0.0

    var body: some View {
        let c = tint ?? InnerBackdrop.RGB(0x36 / 255, 0x40 / 255, 0x4a / 255)
        let light = Color(red: c.r * 0.88 + 0.12, green: c.g * 0.88 + 0.12, blue: c.b * 0.88 + 0.12)
        let look = state.innerPage, h = InnerPageHeader.of(measures)
        VStack(alignment: .leading, spacing: 0) {
            // No "…" (#1252, Jason's BUILD OK 00:16 JST 12-24): a title or second line wider than
            // its room rolls as Now Playing's lines do, title first, with the 22 point fade at the
            // room's right edge. A second line too long first drops the minutes (the mock's `#b2`),
            // and rolls only if that is not enough. The roll starts from the left at each open.
            let words = Self.words(state, album, look: look, measures: measures)
            RollLines(widths: [words.title.width, words.line.width], rooms: [words.title.room, words.line.room]) { shifts in
                VStack(alignment: .leading, spacing: h.lineGap) {
                    RollLine(text: Text(album.name).font(.system(size: h.titleSize, weight: .bold)).tracking(Self.titleTracking),
                             shift: shifts[0])
                        .frame(height: h.titleLine)
                        .padding(.trailing, h.titleTrailing)
                    RollLine(text: Text(words.line.text), shift: shifts[1])
                        .font(.system(size: h.lineSize, weight: .medium)).foregroundStyle(Color.white.opacity(0.68))
                        .frame(height: h.lineLine)
                        .padding(.trailing, h.lineTrailing)
                }
            }
            .id(album.id)
            .lineLimit(1)
            // The Duo's words are centered under the top padding as built; on its side they sit at
            // the top: the title's line at y 10, the second line's at 40.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: measures == .duo ? .leading : .topLeading)
            .padding(EdgeInsets(top: h.top, leading: h.leading, bottom: 0, trailing: 0))
            .frame(height: h.height)
            // Shuffle and Repeat (spec 8, the mock's `#leaf header`): Repeat's key ends
            // `keysTrailing` - 10 from the page's right edge, the keys' middle `keysMid` under
            // the page's top. The words end before them.
            .overlay(alignment: .trailing) {
                InnerMixButtons(state: state, gap: h.keysGap, input: input).padding(.trailing, h.keysTrailing)
                    .offset(y: h.keysMid - h.height / 2)
            }
            Group {
                if look == .cantReach {
                    InnerSongsLost(measures: measures, input: input)
                } else {
                    songs(loading: look == .loading)
                }
            }
            // The rows area is the page under the header and no taller: twelve rows must not
            // stretch the page (they did on c8fea11: the page grew to 640 and moved up).
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(measures.pageSide) - h.height, alignment: .top)
            .clipped()
        }
        .foregroundStyle(Color.white)
        .background {
            // The mock's `linear-gradient(160deg, color-mix(c 88%, white), c 60%)`.
            LinearGradient(stops: [.init(color: light, location: 0), .init(color: Color(red: c.r, green: c.g, blue: c.b), location: 0.6)],
                           startPoint: UnitPoint(x: 0.281, y: -0.103), endPoint: UnitPoint(x: 0.719, y: 1.103))
        }
        .overlay(alignment: .leading) {
            LinearGradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .black.opacity(0.12), location: 0.35),
                                   .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                .frame(width: 34)
                .opacity(Double(1 - turn / 180))
                .allowsHitTesting(false)
        }
        .overlay { Color.black.opacity(0.55 * sin(Double(min(90, turn)) * Double.pi / 180)).allowsHitTesting(false) }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: 14, topTrailingRadius: 14))
        .onChange(of: state.inner.songs?.since, initial: true) { _, since in if let since { waitSince = since } }
    }

    /// #1259 (Jason's BUILD OK 15:57 JST 12-24): the songs wait while the album's whole list is
    /// read; when the read ends, the rows arrive over the shapes top to bottom (`LoadArrival`:
    /// 0.2 s a row, 40 ms apart) and each shape row fades out with its row. Rows read before (or
    /// shown offline) come at once, with no clock. Reduce Motion: no arrival.
    private func songs(loading: Bool) -> some View {
        let length = max(LoadArrival.rowStep * Double(InnerSongsWait.names.count - 1) + LoadArrival.rowTime, LoadArrival.sweepFade)
        return LoadClock(loading: loading, length: length) { phase, _ in
            ZStack(alignment: .top) {
                switch phase {
                case .loading:
                    InnerSongsWait(since: state.inner.songs?.since ?? waitSince, measures: measures)
                case .arriving(let age):
                    // The shapes as they were when the read ended: a read that ended within 0.2 s
                    // showed none, so none fade out.
                    InnerSongsWait(since: waitSince, measures: measures,
                                   shownUntil: Date.timeIntervalSinceReferenceDate - age,
                                   gone: { LoadArrival.row($0, since: age) })
                case .over:
                    EmptyView()
                }
                if !phase.loading {
                    InnerSongRows(state: state, album: album, measures: measures, scrolls: scrolls, input: input,
                                  arrived: { LoadArrival.row($0, since: phase.age) })
                }
            }
        }
    }
}

extension InnerSongPage {
    static let titleTracking: CGFloat = -0.2

    /// The title and the second line, each with its width and its room. The second line is the
    /// whole line when it fits, else the line without the minutes.
    static func words(_ state: AppState, _ album: Album, look: InnerPageLook, measures: InnerMeasures)
        -> (title: (width: Double, room: Double), line: (text: String, width: Double, room: Double)) {
        let h = InnerPageHeader.of(measures), page = measures.songPage
        let titleRoom = page - Double(h.leading + h.titleTrailing), lineRoom = page - Double(h.leading + h.lineTrailing)
        let title = RollSchedule.width(album.name, size: h.titleSize, weight: .bold, tracking: titleTracking)
        func line(_ minutes: Bool) -> (String, Double) {
            let text = Labels.innerPageLine(album.id, in: state, counted: look == .songs, minutes: minutes)
            return (text, RollSchedule.width(text, size: h.lineSize, weight: .medium))
        }
        let whole = line(true), short = whole.1 <= lineRoom ? whole : line(false)
        return ((title, titleRoom), (short.0, short.1, lineRoom))
    }
}

/// The song page's header and rows (the mock's `#leaf header`, `#b1`, `#b2`, `#list`).
/// The Duo: 92 high (padding 6 / 22 / 28), title 22 bold on a 28 line, second line 14 on 20; the
/// words end 109 from the right, before the keys (padding + Repeat's 23 + 10 + Shuffle's 44 + 10);
/// the keys 22 in (Repeat's key reaches 10 past it), their middle 49 down.
/// A phone on its side (Jason's BUILD OK 15:54 JST 12-23, sideways spec "Two squares", the song
/// page 300 square): 66 high, padding 10 / 20 / 22, so the title (20 on 25, y 10 to 35) is 258
/// wide; the second line (13 on 18, 5 under the title: y 40 to 58) is 174 wide (Jason's BUILD OK
/// 00:16 JST 12-24, #1252: 14 more free before Shuffle), and the keys sit on its row: Repeat's
/// key ends 9 from the right, Shuffle's 51 (2 over Repeat's), their middle 49 down.
/// Rows: 10 in from the left, 8 from the right, 8 between number, name and time (the Duo 16, 12, 12).
struct InnerPageHeader: Equatable {
    var height: CGFloat, top: CGFloat, leading: CGFloat, titleTrailing: CGFloat, lineTrailing: CGFloat
    var keysTrailing: CGFloat, keysMid: CGFloat, keysGap: CGFloat
    var titleSize: CGFloat, titleLine: CGFloat, lineSize: CGFloat, lineLine: CGFloat, lineGap: CGFloat
    var listLeading: CGFloat, listTrailing: CGFloat, rowGap: CGFloat

    static let duo = InnerPageHeader(height: 92, top: 6, leading: 28, titleTrailing: 109, lineTrailing: 109,
                                     keysTrailing: 22, keysMid: 49, keysGap: -1,
                                     titleSize: 22, titleLine: 28, lineSize: 14, lineLine: 20, lineGap: 0,
                                     listLeading: 16, listTrailing: 12, rowGap: 12)
    static let side = InnerPageHeader(height: 66, top: 10, leading: 22, titleTrailing: 20, lineTrailing: 104,
                                      keysTrailing: 19, keysMid: 49, keysGap: -2,
                                      titleSize: 20, titleLine: 25, lineSize: 13, lineLine: 18, lineGap: 5,
                                      listLeading: 10, listTrailing: 8, rowGap: 8)

    static func of(_ m: InnerMeasures) -> InnerPageHeader { m == .duo ? duo : side }
}

/// The songs, 44 high: number (or the playing bars), name, time; the playing row lit and bold.
/// It opens with the playing song in view (the mock's `song * 44 - 132`).
struct InnerSongRows: View {
    let state: AppState
    let album: Album
    let measures: InnerMeasures
    var scrolls = true
    var input: @MainActor (Action) -> Void = { _ in }
    /// #1259: each row's arrival by its place from the top of the rows area (1 = shown).
    var arrived: (Int) -> Double = { _ in 1 }
    /// Keep Screen On's dark copy (CLA-402): drawn with no scroll view, at the live list's place.
    @Environment(\.pocketSnapshot) private var snapshot
    @Environment(\.innerBackdropCache) private var shared

    var body: some View {
        let songs = state.tracks(in: album.id), h = InnerPageHeader.of(measures)
        // The playing song by its own ID, whatever list it plays from (Codex on #1211: a song
        // started from Liked Songs opens its album, `innerPlayingAlbum`, and is marked there too).
        let playing = state.current.flatMap { ref in songs.firstIndex { $0.id == ref.track } }
        // #1259: the first row in view, for the arrival's order (the list opens with the playing
        // song about 132 points down, as the still copy below places it).
        let first = Self.firstInView(playing: playing, count: songs.count, room: Double(measures.pageSide) - Double(h.height))
        let rows = VStack(spacing: 0) {
            ForEach(Array(songs.enumerated()), id: \.offset) { i, song in
                Button { input(.songTap(row: i)) } label: { row(i, song, on: i == playing) }
                    .buttonStyle(.plain)
                    .opacity(arrived(max(0, i - first)))
                    .id(i)
            }
        }
        .padding(EdgeInsets(top: 2, leading: h.listLeading, bottom: 18, trailing: h.listTrailing))
        // The mock's `#list` mask, over the rows area (358 on the Duo): in over the top 10, out
        // over the last 36.
        let room = CGFloat(measures.pageSide) - h.height
        let fade = LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 10 / room),
                                          .init(color: .black, location: 1 - 36 / room), .init(color: .clear, location: 1)],
                                  startPoint: .top, endPoint: .bottom)
        Group {
            if scrolls && !snapshot {
                ScrollViewReader { reader in
                    ScrollView(.vertical) { rows }
                        .scrollIndicators(.hidden)
                        .onAppear { if let playing { reader.scrollTo(playing, anchor: UnitPoint(x: 0, y: 0.37)) } }
                        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, y in
                            shared?.songTops[album.id] = y
                        }
                }
            } else if snapshot, let y = shared?.songTops[album.id] {
                rows.offset(y: -y)
            } else {
                let top = min(max(0, CGFloat(playing ?? 0) * 44 - 132), max(0, CGFloat(songs.count) * 44 + 20 - room))
                rows.offset(y: playing == nil ? 0 : -top)
            }
        }
        // The rows area's own height, so the mask's foot is the page's foot (2f7dcbb: a flexible
        // frame took the rows' full height, so the fade fell below the page).
        .frame(maxWidth: .infinity)
        .frame(height: room, alignment: .top)
        .clipped()
        .mask(fade)
    }

    /// #1259: the first row in view when the list opens: the playing song about 132 points down,
    /// as the still copy places it; the list's foot never above the room's.
    static func firstInView(playing: Int?, count: Int, room: Double) -> Int {
        guard let playing else { return 0 }
        let top: Double = min(max(0, Double(playing) * 44 - 132), max(0, Double(count) * 44 + 20 - room))
        return Int(top / 44)
    }

    private func row(_ i: Int, _ song: Track, on: Bool) -> some View {
        HStack(spacing: InnerPageHeader.of(measures).rowGap) {
            Group {
                if on { InnerPlayingBars(playing: state.isPlaying) } else { Text("\(i + 1)") }
            }
            .frame(width: 24)
            .font(.system(size: 14, weight: .medium).monospacedDigit())
            .foregroundStyle(Color.white.opacity(0.6))
            // No "…" (#1252): a long name fades out over its last 22 points, before the time.
            FadeLine(Text(song.title).font(.system(size: CGFloat(measures.rowText), weight: on ? .bold : .medium)))
                .frame(maxWidth: .infinity, alignment: .leading)
            // The mock's row weight carries to the time: medium, bold when playing.
            Text(Labels.time(song.duration)).font(.system(size: 14, weight: on ? .bold : .medium).monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.6))
        }
        .padding(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 12))
        .frame(height: CGFloat(measures.row))
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(on ? 0.12 : 0)))
        .contentShape(Rectangle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The mock's `.eq`: three white bars 3 wide, 2.5 apart, 13 high, each between 28 % and full
/// height at its own pace (0.62, 0.86 and 0.7 s, ease in and out, back and forth). Paused or
/// with Reduce Motion: still, at 70 %.
struct InnerPlayingBars: View {
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let pace: [(duration: Double, delay: Double)] = [(0.62, 0), (0.86, -0.4), (0.7, -0.25)]

    var body: some View {
        TimelineView(.animation(paused: !playing || reduceMotion)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.white)
                        .frame(width: 3, height: 13)
                        .scaleEffect(x: 1, y: playing && !reduceMotion ? Self.height(i, at: t) : 0.7, anchor: .bottom)
                }
            }
            .frame(height: 13)
        }
        .accessibilityLabel(playing ? "Playing" : "Paused")
    }

    static func height(_ bar: Int, at t: Double) -> Double {
        let (d, delay) = pace[bar]
        let phase = ((t - delay) / d).truncatingRemainder(dividingBy: 2)
        let x = phase < 1 ? phase : 2 - phase
        return 0.28 + 0.72 * (1 - cos(.pi * x)) / 2
    }
}

/// Songs not read yet (Designer 2's answer 1): nothing for 0.2 s, then grey shapes on the rows'
/// places with the loading covers' passing light. VoiceOver reads "Loading".
struct InnerSongsWait: View {
    let since: Double
    var measures = InnerMeasures.duo
    /// #1259: the read ended at this time: the shapes stay as they were then, and fade out.
    var shownUntil: Double?
    /// #1259: each shape row's fade out as its real row arrives (0 = the shape shows).
    var gone: (Int) -> Double = { _ in 0 }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    static let names: [CGFloat] = [172, 128, 206, 150, 190, 118, 164, 140]

    var body: some View {
        // With Reduce Motion there is no passing light, but the view must still draw again when
        // the shapes are due (Codex on #1211: a paused timeline left the page blank).
        if reduceMotion {
            TimelineView(.explicit(Self.reveal(since: since))) { time in shapes(at: time.date.timeIntervalSinceReferenceDate, moving: false) }
        } else {
            TimelineView(.animation) { time in shapes(at: time.date.timeIntervalSinceReferenceDate, moving: true) }
        }
    }

    /// A time after the shapes are fully shown (0.4 s), for the still timeline; 0.5 so that
    /// rounding cannot leave them at 0.9999 (Codex on #1211).
    static func reveal(since: Double) -> [Date] { [Date(timeIntervalSinceReferenceDate: since + 0.5)] }

    /// Nothing for 0.2 s, then the shapes come in over 0.2 s.
    static func opacity(at t: Double, since: Double) -> Double { min(1, max(0, (t - since - 0.2) / 0.2)) }

    private func shapes(at t: Double, moving: Bool) -> some View {
        let light = moving ? (t / 1.5).truncatingRemainder(dividingBy: 1) : nil
        let h = InnerPageHeader.of(measures)
        // A name shape never pushes the time shape off the page (the mock's flex row shrinks it):
        // the row less its margins, the number's 24, the time's 28 and the gaps around the spacer.
        let most = CGFloat(measures.songPage) - h.listLeading - h.listTrailing - 20 - 24 - 28 - 3 * h.rowGap
        return VStack(spacing: 0) {
            ForEach(Self.names.indices, id: \.self) { i in
                HStack(spacing: h.rowGap) {
                    shape(12, light).padding(.horizontal, 6)
                    shape(min(Self.names[i], most), light)
                    Spacer(minLength: 0)
                    shape(28, light)
                }
                .padding(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 12))
                .frame(height: 44)
                .opacity(1 - gone(i))
            }
        }
        .padding(EdgeInsets(top: 2, leading: h.listLeading, bottom: 0, trailing: h.listTrailing))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        .mask(LinearGradient(stops: [.init(color: .black, location: 1 - 36 / (measures == .duo ? 356 : CGFloat(measures.pageSide) - h.height)),
                                     .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .opacity(Self.opacity(at: min(t, shownUntil ?? t), since: since))
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }

    /// One grey shape, 12 high; `light` (0...1) runs the passing light over it, left to right.
    private func shape(_ width: CGFloat, _ light: Double?) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.14))
            .overlay(alignment: .leading) {
                if let light {
                    LinearGradient(colors: [.clear, .white.opacity(0.2), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: width * 0.6)
                        .offset(x: width * (-0.8 + 2 * CGFloat(light)))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .frame(width: width, height: 12)
    }
}

/// The songs read failed or took 10 s (Designer 2's answer 2): the words and Try Again in the
/// middle of the rows area. Try Again is the front's retry (`.select`).
struct InnerSongsLost: View {
    let measures: InnerMeasures
    var input: @MainActor (Action) -> Void = { _ in }

    var body: some View {
        let duo = measures == .duo
        VStack(spacing: 0) {
            Text("Can’t Reach Apple Music").font(.system(size: duo ? 20 : 18, weight: .bold)).frame(height: 25)
            Text("Check your connection.").font(.system(size: duo ? 15 : 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.66)).frame(height: 20)
                .padding(.top, 6).padding(.bottom, 18)
            Button { input(.select) } label: {
                Text("Try Again").font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 24).frame(height: 44)
                    .background(Capsule().fill(Color.white.opacity(0.13)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
            }
            .buttonStyle(.plain)
        }
        .multilineTextAlignment(.center)
        .padding(.bottom, 44)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
