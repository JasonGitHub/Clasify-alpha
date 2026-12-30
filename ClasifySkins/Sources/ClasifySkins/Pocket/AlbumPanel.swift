import ClasifyCore
import QuartzCore
import SwiftUI

/// Cover Flow with the song panel (Round 9, card AF). Center turns the middle cover over into
/// the panel with the album's songs, and the side covers move `flowSpread` out. MENU turns it
/// back. `turn` goes from 0 (the cover) to 1 (the panel) on the move's 0.35 s ease-in-out.
struct CoverFlowTurn<Strip: View>: View, Animatable {
    var turn: Double
    /// The panel to show, or the one that turns back into the cover.
    let panel: AlbumPanel.Shown?
    let state: AppState
    /// The covers, with the side covers moved out by the given part of `flowSpread`.
    @ViewBuilder let strip: (Double) -> Strip

    // `Animatable` is nonisolated while `View` is on the main actor. `turn` is a plain Double
    // in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { turn }
        set { turn = newValue }
    }

    var body: some View {
        // CLA-385 (log only): the time of this body, a span in the move lines' slow steps.
        MainWork.shared.measure("body:CoverFlowTurn") { coverFlowTurnBody }
    }

    @ViewBuilder private var coverFlowTurnBody: some View {
        ZStack(alignment: .topLeading) {
            strip(turn)
            if turn > 0, let panel {
                AlbumPanelCard(turn: turn, panel: panel, state: state)
            }
        }
    }
}

/// The card that turns over: the album's cover on the front, the song panel on the back.
/// It is the panel's size, scaled down to the cover's 120 points while the cover faces you.
struct AlbumPanelCard: View {
    let turn: Double
    let panel: AlbumPanel.Shown
    let state: AppState
    @Environment(\.artwork) private var artwork
    /// CLA-202: the cover's and the panel's sizes (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m
    @Environment(\.pocketPalette) private var palette
    @Environment(\.displayScale) private var displayScale
    /// The album's cover as Cover Flow's middle cover draws it (`CoverSize.album`).
    private var albumCover: CGImage? {
        CoverSize.album(panel.album, small: state.albumCovers, large: state.albumLargeCovers,
                        pixels: m.coverPixels(m.flowPixelSide, displayScale: displayScale), in: artwork)
    }

    var body: some View {
        let text = panel.text(in: state)
        let height = AlbumPanel.height(songs: text.songs.count, m: m)
        let side = m.flowSide
        Group {
            if turn < 0.5 {
                // The cover, stretched to the card, so the card's scale makes it 120 x 120 again.
                CoverArt(image: albumCover, notesSize: 51)
                    .frame(width: side, height: side).clipped()
                    .overlay { if let edge = palette.coverEdge { Rectangle().strokeBorder(edge, lineWidth: 0.5) } }  // Dark: as the strip's cover
                    .scaleEffect(x: AlbumPanel.width / side, y: height / side, anchor: .topLeading)
                    .frame(width: AlbumPanel.width, height: height, alignment: .topLeading)
            } else {
                AlbumPanel(text: text, sel: panel.sel, off: panel.off, height: height, scrollBar: state.scrollUntil > 0,
                           message: panel.message, loading: panel.loading)
                    // The back of the card: turned over once more, so it reads the right way.
                    .scaleEffect(x: turn < 1 ? -1 : 1, y: 1)
            }
        }
        .frame(width: AlbumPanel.width, height: height)
        .modifier(CoverTurn(turn: turn, m: m))
        .offset(x: AlbumPanel.left, y: AlbumPanel.top)
    }
}

/// The mockup's `cfFlipIn`: `perspective(800px) translateY(ty) scale(sx, sy) rotateY(angle)`
/// about the card's center. At 0 the card is the 120 point cover, at the cover's place; at 1
/// it is the panel, turned 180°. At 1 it is the plain panel, with no transform.
struct CoverTurn: GeometryEffect {
    let turn: Double
    /// CLA-202: the middle cover's side and top (`PocketMeasures`).
    var m = PocketMeasures()

    func effectValue(size: CGSize) -> ProjectionTransform {
        guard turn < 1 else { return ProjectionTransform() }
        let p = CGFloat(max(0, turn))
        // The panel's top is 9 (`AlbumPanel.top`): this runs off the main actor, so it cannot
        // read the views' constants.
        let side = m.flowSide
        // The cover's center is 22 + 60 = 82 points down on the Mac; the panel's is 9 + height / 2.
        let ty = (m.flowTop + side / 2 - 9 - size.height / 2) * (1 - p)
        let sx = side / size.width + (1 - side / size.width) * p
        let sy = side / size.height + (1 - side / size.height) * p
        let cx = size.width / 2, cy = size.height / 2
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 800
        var t = CATransform3DMakeTranslation(-cx, -cy, 0)
        t = CATransform3DConcat(t, CATransform3DMakeRotation(.pi * p, 0, 1, 0))
        t = CATransform3DConcat(t, CATransform3DMakeScale(sx, sy, 1))
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(0, ty, 0))
        t = CATransform3DConcat(t, perspective)
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(cx, cy, 0))
        return ProjectionTransform(t)
    }
}

/// The song panel (card AF): a 41 point blue top bar with the album and its artist, over
/// 23 point song rows in our song list style. The wheel moves the selection.
struct AlbumPanel: View {
    let text: Labels.PanelText
    let sel: Int
    /// The first row on screen, as the reducer keeps it.
    let off: Int
    let height: CGFloat
    let scrollBar: Bool
    /// Loading, an error or no songs: it shows in place of the rows (CLA-46).
    var message: Labels.Message? = nil
    /// CLA-337, the iPhone (`Features.loadingShapes`): whether the album loads. While it does,
    /// row shapes show in place of the rows, and then the rows arrive. Nil: no shapes (the Mac,
    /// which shows `message`).
    var loading: Bool? = nil
    /// #1457 (log only): which copy this is, for the log: the card that turns, or the flight's.
    var copy = "turn"
    /// #1457 (log only): times the rows' build (`PanelBuild`).
    @State private var build = PanelBuild()

    /// 244 points wide, 28 from each side and 9 under the title bar.
    static let width: CGFloat = 244, left: CGFloat = 28, top: CGFloat = 9
    /// The top bar and the rows: 44 and 24 on the Mac, 41 and 23 on the iPhone
    /// (`PocketMeasures.panelBar`, `panelRow`).
    @Environment(\.pocketMeasures) private var m
    @Environment(\.pocketPalette) private var palette
    @Environment(\.panelBuildsEveryRow) private var everyRow  // tests only

    /// The bar + a row a song, at least `PocketMeasures.panelMin` and at most `panelMax`: always
    /// 188 on the Mac (the same 9 point gap below as above).
    static func height(songs: Int, m: PocketMeasures = PocketMeasures()) -> CGFloat {
        max(m.panelMin, min(m.panelMax, m.panelBar + m.panelRow * CGFloat(songs)))
    }

    /// The height of the rows' room: under the top bar.
    static func rowsHeight(_ height: CGFloat, m: PocketMeasures = PocketMeasures()) -> CGFloat {
        height - m.panelBar
    }

    /// CLA-327: the panel's corners (all four) and its shadow: plain black, even all around.
    /// The drawn color and radius are in `PocketPalette` (Dark has others); `shadowRadius` is also the top bar's.
    static let radius: CGFloat = 5
    static let shadowOpacity = 0.34, shadowRadius: CGFloat = 2
    /// CLA-329: the top bar's shadow on the list, the same kind as the edge's (blur 4).
    static let barShadowOpacity = 0.68

    /// How far the rows move up: `off` rows, but never past the last row's bottom at the
    /// bottom of the rows' room.
    static func scroll(off: Int, songs: Int, height: CGFloat, m: PocketMeasures = PocketMeasures()) -> CGFloat {
        min(CGFloat(max(off, 0)) * m.panelRow, max(0, m.panelRow * CGFloat(songs) - rowsHeight(height, m: m)))
    }

    /// #1457: the rows to build: only those on screen, also the ones that the top or the bottom
    /// cuts, so at most one more than fit (`shapeRows`). Every row's build made the turn slow.
    static func rowsOnScreen(off: Int, songs: Int, height: CGFloat, m: PocketMeasures = PocketMeasures()) -> Range<Int> {
        let top = scroll(off: off, songs: songs, height: height, m: m)
        let first = min(Int(top / m.panelRow), songs)
        let end = min(Int(((top + rowsHeight(height, m: m)) / m.panelRow).rounded(.up)), songs)
        return first..<max(first, end)
    }

    /// The scroll bar's thumb in a track `track` points long: its length shows the part of the
    /// list on screen, at least `PocketList.minThumb`. Nil when all rows fit.
    static func thumb(track: CGFloat, songs: Int, scroll: CGFloat, height: CGFloat,
                      m: PocketMeasures = PocketMeasures()) -> (length: CGFloat, offset: CGFloat)? {
        let view = rowsHeight(height, m: m), all = m.panelRow * CGFloat(songs)
        guard all > view else { return nil }
        let length = max(PocketList.minThumb, track * view / all)
        return (length, (track - length) * scroll / (all - view))
    }

    var body: some View {
        // CLA-385 (log only): the time of this body, a span in the move lines' slow steps.
        let _ = build.began(text)
        MainWork.shared.measure("body:AlbumPanel") { albumPanelBody }
            .onChange(of: text, initial: true) {
                build.ended(copy: copy, songs: text.songs.count, shown: Self.shapeRows(height, m: m))
            }
    }

    @ViewBuilder private var albumPanelBody: some View {
        let scroll = Self.scroll(off: off, songs: text.songs.count, height: height, m: m)
        VStack(spacing: 0) {
            // CLA-329 (Jason 12:40 JST 12-15): softer text shadows (were 45 % and 40 %, no blur).
            VStack(alignment: .leading, spacing: 0) {
                FadeLine(Text(text.album), type: PocketType(15, bold: true)).font(.helvetica(15, bold: true)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 0.5, y: -1)
                FadeLine(Text(text.artist), type: PocketType(12, bold: true)).font(.helvetica(12, bold: true)).foregroundStyle(.white.opacity(0.88))
                    .shadow(color: .black.opacity(0.22), radius: 0.5, y: -1)
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .frame(height: m.panelBar - 1)
            .frame(height: m.panelBar, alignment: .top)
            // CLA-329: no dark line under the bar (was 1 pt #2d3642): its last point is the bar's
            // bottom color. The bar throws a soft even shadow on the list, from the bar's shape
            // only (no text), over the rows (`zIndex`); the panel's clip cuts it at the sides.
            .background(alignment: .top) {
                // CLA-329 (Jason 12:40 JST 12-15): iPhone 4 blue, light over dark, with a soft
                // blend in the middle, no hard line (`PocketPalette.panelBar`).
                // The bottom color fills the whole bar and the gradient lies on it, so no seam
                // pixel lets the shadow show through where the two meet.
                ZStack(alignment: .top) {
                    palette.panelBar.bottom
                    palette.panelBar.fill.frame(height: m.panelBar - 1)
                }
                .frame(height: m.panelBar)
                // One layer first: `.shadow` on a stack shadows each part, so one part's shadow
                // fell onto the other and made the bar's last 3 points darker.
                .compositingGroup()
                .shadow(color: .black.opacity(Self.barShadowOpacity), radius: Self.shadowRadius)
            }
            .zIndex(1)
            Group {
                if let message {
                    MessageView(message: message).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let loading {
                    // CLA-337: the shapes at the row pitch, the first with the selection bar.
                    let slots = Self.shapeRows(height, m: m)
                    LoadingRows(loading: loading, rows: slots) { arrived in
                        VStack(spacing: 0) {
                            ForEach(0..<slots, id: \.self) { i in
                                Self.shape(i, m: m, arrived: arrived(i), keepsSelection: sel == off, line: Self.line(selected: i == 0, palette))
                            }
                        }
                    } real: { arrived in
                        songRows(scroll: scroll) { arrived($0 - off) }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                } else {
                    songRows(scroll: scroll) { _ in 1 }
                }
            }
            .frame(width: Self.width, height: Self.rowsHeight(height, m: m), alignment: .top)
            .clipped()
        }
        .overlay(alignment: .topTrailing) { scrollBarView(scroll: scroll) }
        .frame(width: Self.width, height: height)
        .background(palette.panel)
        // CLA-327 (Jason 12:03 JST 12-15): round on all four corners (the last row is cut by the
        // round bottom), no outline, and a soft even shadow, as his iPod's panel (was: top
        // corners 3, a black 25 % line, 35 % y 4). The shadow comes from a shape behind the
        // panel, so the rows' text gets none.
        .clipShape(RoundedRectangle(cornerRadius: Self.radius))
        .background {
            RoundedRectangle(cornerRadius: Self.radius).fill(palette.panel)
                .shadow(color: palette.panelShadow, radius: palette.panelShadowRadius)
            // Dark: a thin light line around the panel (the mock's `0 0 0 .5px`, outside it).
            if let edge = palette.panelEdge {
                let w = PocketPalette.panelEdgeWidth
                RoundedRectangle(cornerRadius: Self.radius + w).strokeBorder(edge, lineWidth: w).padding(-w)
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// The song rows on screen (`rowsOnScreen`), each at its own place in the full list's height,
    /// so the rest of the panel lays out as if every row were there.
    private func songRows(scroll: CGFloat, opacity: @escaping (Int) -> Double) -> some View {
        let songs = text.songs.count
        let rows = everyRow ? 0..<songs : Self.rowsOnScreen(off: off, songs: songs, height: height, m: m)
        return VStack(spacing: 0) {
            ForEach(rows, id: \.self) { i in
                let _ = build.built(row: i)
                row(text.songs[i], selected: i == sel).opacity(opacity(i))
            }
        }
        .padding(.top, m.panelRow * CGFloat(rows.lowerBound))
        .frame(height: m.panelRow * CGFloat(songs), alignment: .top)
        .offset(y: -scroll)
    }

    /// CLA-337: the shapes that fill the rows' room, the last one cut.
    static func shapeRows(_ height: CGFloat, m: PocketMeasures = PocketMeasures()) -> Int {
        max(1, Int((rowsHeight(height, m: m) / m.panelRow).rounded(.up)))
    }

    /// Row `i`'s shape: the title's bar at 11 points in, the length's 24 point bar 11 points
    /// from the right, and the row's faint bottom line, as a song row.
    static func shape(_ i: Int, m: PocketMeasures = PocketMeasures(), arrived: Double = 0, keepsSelection: Bool = false,
                      line: Color) -> some View {
        ShapeRow(first: ShapeWidths.panel(i), trailing: ShapeWidths.panelTime, selected: i == 0,
                 height: m.panelRow, leading: 11, trailingInset: 11, arrived: arrived, keepsSelection: keepsSelection)
            .overlay(alignment: .bottom) { line.opacity(1 - arrived).frame(height: 1) }
    }

    static let rowType = PocketType(13, bold: true)

    /// The line under a row. The blue selection is the same in every palette, and so is its line.
    static func line(selected: Bool, _ palette: PocketPalette) -> Color {
        selected ? PocketPalette.mac.panelLine : palette.panelLine
    }

    /// A song row: bold 13, the title on the left and the length on the right, 11 points in
    /// from each side. The selected row has our blue bar and white text, and a long title scrolls.
    private func row(_ song: Labels.PanelText.Song, selected: Bool) -> some View {
        HStack(spacing: 12) {
            let label = Text(song.title)
            if selected {
                ViewThatFits(in: .horizontal) {
                    label.pocketFont(Self.rowType).lineLimit(1)
                    Marquee(text: label, loop: Labels.marqueeLoop(song.title), type: Self.rowType)
                }
            } else {
                FadeLine(label, type: Self.rowType)
            }
            Spacer(minLength: 0)
            SharpText { b in Text(song.length).font(Self.rowType.font(b)).monospacedDigit() }.fixedSize()
        }
        .font(Self.rowType.font())
        .padding(.horizontal, 11)
        .frame(height: m.panelRow)
        .foregroundStyle(selected ? Color.white : palette.ink)
        .background { if selected { Pocket.selection } }
        .overlay(alignment: .bottom) { Self.line(selected: selected, palette).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Our song list's scroll bar: 3 points, 2 points under the top bar and 2 from
    /// the right. It shows on open and while the wheel moves, then fades out over 0.4 s.
    @ViewBuilder private func scrollBarView(scroll: CGFloat) -> some View {
        let track = Self.rowsHeight(height, m: m) - 4
        if let thumb = Self.thumb(track: track, songs: text.songs.count, scroll: scroll, height: height, m: m) {
            Capsule().fill(palette.scrollBar)
                .frame(width: 3, height: thumb.length)
                .offset(y: thumb.offset)
                .frame(height: track, alignment: .top)
                .padding(.top, m.panelBar + 2)
                .padding(.trailing, 2)
                .opacity(scrollBar ? 1 : 0)
                .animation(.easeInOut(duration: 0.4), value: scrollBar)
                .accessibilityHidden(true)
        }
    }

    /// The panel that shows: its album, the selected song and the first row on screen.
    struct Shown: Equatable {
        let album: String
        let sel: Int, off: Int
        /// Loading, an error or no songs (CLA-46). Not loading on the iPhone: it draws shapes.
        let message: Labels.Message?
        /// CLA-337: on the iPhone, whether the album loads (`AlbumPanel.loading`). Nil on the Mac.
        let loading: Bool?

        /// Nil unless the song panel is on top, or under Now Playing while its cover flies there.
        init?(_ state: AppState) {
            let frame = state.nowOverPanel ? state.stack[state.stack.count - 2] : state.top
            guard case .albumPanel(let album) = frame.screen else { return nil }
            self.album = album
            sel = frame.sel
            off = frame.off
            let shapes = state.features.loadingShapes
            loading = shapes ? frame.loading && !frame.error : nil
            message = loading == true ? nil : Labels.message(for: frame, in: state)
        }

        /// The panel's text. While a message shows, it has no songs, so the panel is its
        /// smallest size.
        func text(in state: AppState) -> Labels.PanelText {
            var text = Labels.panel(album, in: state)
            if message != nil { text.songs = [] }
            return text
        }
    }
}

private struct PanelBuildsEveryRowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Tests only (#1457): the song panel builds a row for every song, as it did before, to compare
    /// its pictures and its row count with the built panel's.
    var panelBuildsEveryRow: Bool {
        get { self[PanelBuildsEveryRowKey.self] }
        set { self[PanelBuildsEveryRowKey.self] = newValue }
    }
}

/// #1457 (log only): how long SwiftUI takes to build the song panel's rows, from the panel's body
/// with new text to the end of that update (`onChange`), and how many rows it builds against the
/// album's songs and how many fit on the panel. The update runs inside a run loop pass, so the move lines call it only
/// "main tasks". The time holds the whole update, also the parts beside the panel. Counts and
/// times only, no names.
@MainActor final class PanelBuild {
    private var text: Labels.PanelText?
    private var start: Double?
    private var rows: Set<Int> = []

    func began(_ new: Labels.PanelText) {
        guard PlayLog.shared.isOn, new != text else { return }
        text = new
        rows = []
        start = CACurrentMediaTime()
    }

    func built(row: Int) {
        if start != nil { rows.insert(row) }
    }

    func ended(copy: String, songs: Int, shown: Int) {
        guard let start else { return }
        self.start = nil
        PlayLog.shared.add(Self.line(copy: copy, songs: songs, built: rows.count, shown: shown, seconds: CACurrentMediaTime() - start))
    }

    nonisolated static func line(copy: String, songs: Int, built: Int, shown: Int, seconds: Double) -> String {
        "song panel built (\(copy)): \(songs) songs, \(built) rows built, \(min(songs, shown)) fit, \(String(format: "%.1f", seconds * 1000)) ms"
    }
}

/// The song panel's cover on its flight to Now Playing (card AH), the mockup's `cfFly`. At 0
/// the card is the panel, as `AlbumPanelCard` leaves it. While it flies, it turns over once
/// more (180° to 360°) into the cover, and lands on Now Playing's 126.6 point tilted cover at
/// (9, 14.6). `fly` goes from 0 to 1 on the move's 0.4 s ease-in-out; MENU plays it back.
struct CoverFly: View, Animatable {
    var fly: Double
    let panel: AlbumPanel.Shown
    let state: AppState
    @Environment(\.artwork) private var artwork
    /// CLA-202: the cover's and the panel's sizes (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m
    @Environment(\.pocketPalette) private var palette
    @Environment(\.displayScale) private var displayScale
    /// The album's cover as Cover Flow's middle cover draws it (`CoverSize.album`).
    private var albumCover: CGImage? {
        CoverSize.album(panel.album, small: state.albumCovers, large: state.albumLargeCovers,
                        pixels: m.coverPixels(m.flowPixelSide, displayScale: displayScale), in: artwork)
    }

    // `Animatable` is nonisolated while `View` is on the main actor. `fly` is a plain Double
    // in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { fly }
        set { fly = newValue }
    }

    var body: some View {
        // CLA-385 (log only): the time of this body, a span in the move lines' slow steps.
        MainWork.shared.measure("body:CoverFly") { coverFlyBody }
    }

    @ViewBuilder private var coverFlyBody: some View {
        let text = panel.text(in: state)
        let height = AlbumPanel.height(songs: text.songs.count, m: m)
        let side = m.flowSide
        Group {
            if fly < 0.5 {
                // The panel's back, turned the right way, as in `AlbumPanelCard`.
                AlbumPanel(text: text, sel: panel.sel, off: panel.off, height: height, scrollBar: false,
                           message: panel.message, loading: panel.loading, copy: "flight")
                    .scaleEffect(x: -1, y: 1)
            } else {
                CoverArt(image: albumCover, notesSize: 51)
                    .frame(width: side, height: side).clipped()
                    .overlay {
                        // Dark: it lands with the edge of Now Playing's cover.
                        if let edge = palette.coverEdge {
                            Rectangle().strokeBorder(edge, lineWidth: CoverLeap.edgeWidth(1, m: m))
                        }
                    }
                    .scaleEffect(x: AlbumPanel.width / side, y: height / side, anchor: .topLeading)
                    .frame(width: AlbumPanel.width, height: height, alignment: .topLeading)
            }
        }
        .frame(width: AlbumPanel.width, height: height)
        .modifier(FlyEffect(fly: fly, m: m))
        .offset(x: AlbumPanel.left, y: AlbumPanel.top)
    }
}

/// The mockup's `cfFly` about the card's top left: `perspective(800px) translate(tx, ty)
/// translate(cx) rotateY(angle) translate(-cx) matrix3d(tilt) scale(sx, sy)`, each part
/// going straight from its start to its end.
struct FlyEffect: GeometryEffect {
    let fly: Double
    /// CLA-202: Now Playing's cover (`PocketMeasures`).
    var m = PocketMeasures()

    func effectValue(size: CGSize) -> ProjectionTransform {
        let f = CGFloat(min(max(fly, 0), 1))
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * f }
        // Lands as Now Playing's cover: 126.6 points at (9, 14.6) on the Mac.
        let side = m.nowCoverSide
        var t = CATransform3DMakeScale(lerp(1, side / size.width), lerp(1, side / size.height), 1)
        var tilt = CATransform3DIdentity  // `Tilt`, from none to all of it
        tilt.m11 = lerp(1, 1.164835)
        tilt.m12 = lerp(0, 0.082418)
        tilt.m14 = lerp(0, m.nowTilt)
        t = CATransform3DConcat(t, tilt)
        let cx = lerp(size.width / 2, m.flyAxis)  // the turn's axis: the panel's middle, then 74 points in
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(-cx, 0, 0))
        t = CATransform3DConcat(t, CATransform3DMakeRotation(.pi * (1 + f), 0, 1, 0))
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(cx, 0, 0))
        // From the panel's top left, (28, 9) (`AlbumPanel.left`, `top`): this runs off the main
        // actor, so it cannot read the views' constants.
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(lerp(0, m.nowCoverLeft - 28), lerp(0, m.nowCoverTop - 9), 0))
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 800
        t = CATransform3DConcat(t, perspective)
        return ProjectionTransform(t)
    }
}
