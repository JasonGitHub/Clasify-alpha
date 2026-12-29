#if os(macOS)
import AppKit
#else
import UIKit  // CLA-202
#endif
import ClasifyCore
import QuartzCore  // move-120 plan 3: the move clock's time
import SwiftUI

/// The rows of a list screen, with the selection and a scroll bar for long lists.
struct PocketList: View {
    /// CLA-196: the drawn body's LCD height (`pocketMeasures`).
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    @Environment(\.pocketPalette) private var palette
    let state: AppState

    var body: some View {
        let top = state.top
        let rows = state.rows(for: top)
        let first = top.off  // the reducer keeps the selection inside state.shownRows
        let shown = Array(rows.indices.dropFirst(first).prefix(state.shownRows))
        let scrolls = rows.count > state.shownRows
        // The rows fill the list exactly: 206 points under the title bar. Menus show 9 rows of
        // 22.9. Song rows have two lines, so 5 of them fit, 41.2 each. The iPhone's taller screen
        // shows 6 (`Features.twoLineRows`): 44.25 units each.
        let list = screenHeight - 19, height = list / CGFloat(state.shownRows)
        let words = Labels.setupWords(for: top, in: state)
        VStack(spacing: 0) {
            if let words { SetupMessage(words: words) }  // card AX: the rows start under it
            if top.screen == .yourMusic && top.loading {  // card AY, at the row place
                SetupProgress(done: state.readDone, total: state.readTotal,
                              playlists: state.namesAt > 0 ? state.playlistCount : nil, albums: state.readAlbums,
                              namesFrom: state.namesAt > 0 ? state.namesAt : nil, names: state.firstReadNames.count,
                              songs: state.firstReadSongs, late: state.namesLate,
                              waitsForNames: state.refreshing.contains(AppState.readKey(.playlists)),
                              songWords: (state.words.oneSong, state.words.manySongs))
            }
            if (Self.shapeScreen(top.screen) || Self.retryMenu(top, in: state)) && state.features.loadingShapes {
                // CLA-337: the row shapes while the list loads, then the rows arrive. #1264: the
                // main menu too while the retry's read runs, one shape per menu row.
                let shapes = top.screen == .main ? min(rows.count, state.shownRows) : state.shownRows
                LoadingRows(loading: Self.drawsShapes(top, in: state), rows: shapes) { arrived in
                    VStack(spacing: 0) {
                        ForEach(0..<shapes, id: \.self) { i in
                            Self.shape(i, two: Self.twoLine(top.screen), height: height, arrived: arrived(i),
                                       keepsSelection: top.sel == first)
                        }
                    }
                    // The rows' whole room, so the sweep covers the list also under the menu's 7 shapes.
                    .frame(height: height * CGFloat(state.shownRows), alignment: .top)
                } real: { arrived in
                    VStack(spacing: 0) {
                        ForEach(shown, id: \.self) { index in
                            PocketRow(text: Labels.row(rows[index], on: top.screen, in: state),
                                      selected: index == top.sel, scrolls: scrolls, height: height)
                                .opacity(arrived(index - first))
                        }
                    }
                }
            } else {
                ForEach(shown, id: \.self) { index in
                    PocketRow(text: Labels.row(rows[index], on: top.screen, in: state),
                              selected: index == top.sel, scrolls: scrolls, height: height)
                }
            }
            // Its line sits at the bottom. CLA-196: Pick Your myPod has the color step's words.
            if top.screen == .color || top.screen == .pickBody { ColorPickWords(state: state).layoutPriority(1) }
            Spacer(minLength: 0)
            let footnote = top.screen == .pickMusic ? Labels.pickMusicFootnote : words?.footnote
            if let footnote, !footnote.isEmpty {  // at the bottom, as on the color pick
                Text(footnote)
                    .pocketFont(10)
                    .foregroundStyle(palette.setupDetail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(EdgeInsets(top: 0, leading: 9, bottom: 10, trailing: 6))
            }
        }
        .overlay(alignment: .topTrailing) {
            if scrolls { scrollBar(first: first, count: rows.count) }
        }
        // #1473: the big letter of a fast wheel turn, in the middle of the list.
        .overlay { if state.features.letterLists { LetterBox(letter: state.listLetter, onList: true, soft: state.features.letterThumb != nil) } }
    }

    /// CLA-337: the lists that show row shapes while they load: songs and albums (two lines),
    /// playlists and artists (one line). Cover Flow and the song panel draw their own.
    static func shapeScreen(_ screen: Screen) -> Bool {
        switch screen {
        case .tracks, .albums, .playlists, .artists: true
        default: false
        }
    }

    static func twoLine(_ screen: Screen) -> Bool {
        switch screen {
        case .tracks, .albums: true
        default: false
        }
    }

    /// The list draws its row shapes in place of "Loading…": on the iPhone, while it loads.
    static func drawsShapes(_ frame: Frame, in state: AppState) -> Bool {
        state.features.loadingShapes && frame.loading && !frame.error && (shapeScreen(frame.screen) || retryMenu(frame, in: state))
    }

    /// #1264: the iPhone's main menu after a retry on "Can’t reach" (`AppState.firstRun.retried`):
    /// it waits for the read in the list-loading look, and its rows arrive when the read ends.
    static func retryMenu(_ frame: Frame, in state: AppState) -> Bool {
        frame.screen == .main && state.firstRun.retried
    }

    /// Row `i`'s shape (0 = the top row, which has the selection bar), at the rows' text inset.
    /// `keepsSelection`: the real selection is on row 0 too (`ShapeRow.keepsSelection`).
    static func shape(_ i: Int, two: Bool, height: CGFloat, arrived: Double = 0, keepsSelection: Bool = false) -> ShapeRow {
        two ? ShapeRow(first: ShapeWidths.twoLine(i).0, second: ShapeWidths.twoLine(i).1, selected: i == 0, height: height,
                       arrived: arrived, keepsSelection: keepsSelection)
            : ShapeRow(first: ShapeWidths.oneLine(i), selected: i == 0, height: height, arrived: arrived, keepsSelection: keepsSelection)
    }

    /// The shortest thumb, so a long list does not shrink it to a thin line.
    static let minThumb: CGFloat = 12

    /// The thumb's length and its offset from the top of a track `height` points long. The
    /// length shows the part of the list on screen, but never under `minThumb`. At the last
    /// row, the thumb's bottom touches the track's bottom.
    static func thumb(height: CGFloat, shown: Int, count: Int, first: Int) -> (length: CGFloat, offset: CGFloat) {
        let length = min(height, max(minThumb, height * CGFloat(shown) / CGFloat(max(count, 1))))
        let last = max(1, count - shown)
        return (length, (height - length) * CGFloat(min(first, last)) / CGFloat(last))
    }

    private func scrollBar(first: Int, count: Int) -> some View {
        GeometryReader { geo in
            let thumb = Self.thumb(height: geo.size.height, shown: state.shownRows, count: count, first: first)
            Capsule().fill(palette.scrollBar)
                .frame(height: thumb.length)
                .offset(y: thumb.offset)
        }
        // A 3 point thumb with round ends and no track, 1.5 points from the right edge.
        .frame(width: 3)
        .padding(.vertical, 2)
        .padding(.trailing, 1.5)
        // It shows for 1.5 s after a wheel step or a screen change, then fades out over 0.4 s.
        .opacity(state.scrollUntil > 0 ? 1 : 0)
        .animation(.easeInOut(duration: 0.4), value: state.scrollUntil > 0)
        .accessibilityHidden(true)
    }
}

struct PocketRow: View {
    let text: Labels.RowText
    let selected: Bool
    /// A scroll bar shows, so the row leaves room for it.
    let scrolls: Bool
    var height: CGFloat = 22.9
    @Environment(\.pocketPalette) private var palette

    /// The second line's color. Card CR: a missing song's artist is as gray as its title.
    private var detailColor: Color {
        if text.missing { return selected ? Pocket.missingSelected : Pocket.missing }
        return selected ? Pocket.detailSelected : palette.detail
    }

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                let label = Text(text.label)
                if selected {
                    // The label as it is when it fits the room left by the row's other parts, else the marquee.
                    ViewThatFits(in: .horizontal) {
                        label.pocketFont(Pocket.rowType).lineLimit(1)
                        Marquee(text: label, loop: Labels.marqueeLoop(text.label), type: Pocket.rowType)
                    }
                } else {
                    FadeLine(label, type: Pocket.rowType)
                }
                if !text.detail.isEmpty {
                    FadeLine(Text(text.detail), type: Pocket.detailType)
                        .foregroundStyle(detailColor)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: text.opens && (!text.value.isEmpty || text.swatch != nil) ? 6 : 4) {  // card BF.2: 6 pt from "Activated"
                if !text.value.isEmpty {
                    // A setting's value: bold and blue (gray for "Not activated"), or white on the selected row.
                    Text(text.value).pocketFont(12, bold: true)
                        .foregroundStyle(selected ? Color.white : text.grayValue ? Pocket.grayValue : palette.value)
                }
                if let swatch = text.swatch { BodySwatch(code: swatch, side: 10, selected: selected) }  // CLA-408
                if text.playing {
                    // The photo's soft blue, or white on the selected row.
                    IconView(.speakerLoud, width: 13, height: 11, label: "Now playing")
                        .foregroundStyle(selected ? Color.white : palette.rowSpeaker)
                }
                // Only the selected row shows its chevron, in white.
                if text.opens && selected { IconView(.chevron, width: 8, height: 12) }
            }
            .fixedSize()
        }
        .padding(.leading, 9)
        .padding(.trailing, scrolls ? 14 : 10)
        .frame(height: height)
        .foregroundStyle(text.missing ? (selected ? Pocket.missingSelected : Pocket.missing) : selected ? Color.white : palette.ink)
        .overlay(alignment: .leading) { FaultRow(label: text.label) }  // TEST FAULT, never merge
        .background { if selected { Pocket.selection } }
        .overlay {
            // Two-line rows have a faint line between them, except under the selection.
            if !text.detail.isEmpty && !selected { RowDivider() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The 1 point line at the bottom of a two-line row. Rows are 36.6 or 41.2 points tall, so a row's
/// bottom is often between two display pixels. The line moves up to the pixel above it, so every
/// line is equally sharp and thick.
/// The phone scales the screen (`PocketMeasures.pointsPerUnit`): there the line is the whole
/// pixels of one unit, rounded down, and the move is in units.
struct RowDivider: View {
    @Environment(\.pocketPalette) private var palette
    @Environment(\.displayScale) private var displayScale
    @Environment(\.pocketMeasures.pointsPerUnit) private var pointsPerUnit

    /// The line's height and its top in the row, in units. `bottom` is the row's bottom in
    /// global points (after the phone's scale), `rowHeight` the row's height in units.
    static func place(bottom: CGFloat, rowHeight: CGFloat, displayScale: CGFloat, pointsPerUnit: CGFloat) -> (height: CGFloat, top: CGFloat) {
        let scale = max(displayScale, 1), unit = max(pointsPerUnit, 0.01)
        let snapped = (bottom * scale).rounded(.down) / scale
        // On the Mac (1 unit = 1 point) this is 1, exactly.
        let height = max((scale * unit).rounded(.down), 1) / (scale * unit)
        return (height, rowHeight - height - (bottom - snapped) / unit)
    }

    var body: some View {
        GeometryReader { g in
            let line = Self.place(bottom: g.frame(in: .global).maxY, rowHeight: g.size.height,
                                  displayScale: displayScale, pointsPerUnit: pointsPerUnit)
            palette.rowLine
                .frame(width: g.size.width, height: line.height)
                .offset(y: line.top)
        }
    }
}

/// The mockup's `mq2` marquee: two copies of the label, each with 28 points after it.
/// They hold still for the first 18 % of a loop, then move left by one copy, and the loop starts again.
/// A new selection makes a new view, so it starts from the left. With Reduce Motion it stays still.
struct Marquee: View {
    let text: Text
    let loop: Double
    /// With a type: the copies at final pixels on the phone (`SharpText`).
    var type: PocketType?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.scrollInterval) private var scrollInterval
    @State private var start = Date.timeIntervalSinceReferenceDate

    /// How far the copies have moved at time `t`, as a part of one copy's width.
    static func shift(at t: Double, loop: Double) -> Double {
        let p = max(0, t).truncatingRemainder(dividingBy: loop) / loop
        return p < 0.18 ? 0 : (p - 0.18) / 0.82
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: scrollInterval, paused: reduceMotion || fixedTime != nil)) { context in
            let t = reduceMotion ? 0 : fixedTime ?? context.date.timeIntervalSinceReferenceDate - start
            Self.copies(text, shift: Self.shift(at: t, loop: loop), type: type)
        }
        .clipped()
    }

    /// The two copies, moved left by `shift` of one copy's width, in a frame as wide as its room.
    static func copies(_ text: Text, shift: Double, type: PocketType? = nil) -> some View {
        HStack(spacing: 0) {
            copy(text, type).padding(.trailing, 28)
            copy(text, type).padding(.trailing, 28).accessibilityHidden(true)
        }
        .fixedSize()
        .visualEffect { content, geo in content.offset(x: -shift * geo.size.width / 2) }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)  // minWidth 0: else the frame is as wide as both copies
    }
}

extension Marquee {
    @ViewBuilder static func copy(_ text: Text, _ type: PocketType?) -> some View {
        if let type { text.pocketFont(type) } else { text }
    }
}
