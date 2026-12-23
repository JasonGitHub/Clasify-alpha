import ClasifyCore
import SwiftUI

// The bottom bar with a progress line (sideways spec, "Bottom bar with a progress line"; Jason's
// BUILD OK 15:54 JST 12-23; mock `.line #now`; the Duo too since #1255, BUILD OK 00:24 JST 12-24,
// duo/line-bar spec). `InnerBar` draws the bar, its cover and its keys; these are the song and
// the artist on one line and the progress row under them. Sizes are `InnerMeasures`'.

/// The cover, then the song and the artist on one line (song 15 semibold white, 8 gap, artist 14
/// at 66 % white), `barSongTop` under the bar's top (8 on its side, 12 on the Duo). A message takes the line's place, in the middle of the
/// bar's height. A line too long for its room has no "...": its last 22 points fade out, and it
/// scrolls as Now Playing's lines do (`Labels.nowScroll`). A new song starts from the left.
struct InnerLineSong<Cover: View>: View {
    let state: AppState
    let ref: TrackRef
    let measures: InnerMeasures
    let cover: Cover
    let toast: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = InnerSongLine.words(state, ref), room = CGFloat(measures.barSongWidth)
        HStack(spacing: 12) {
            cover
            ZStack(alignment: .topLeading) {
                InnerSongLine(title: words.title, artist: words.artist, room: room)
                    .id(ref.playlist + "\u{1F}" + ref.track)  // a new song starts from the left
                    .padding(.top, CGFloat(measures.barSongTop))
                    .opacity(toast == nil ? 1 : 0)
                InnerBarMessage(text: toast ?? "", room: room)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .opacity(toast == nil ? 0 : 1)
            }
            .frame(width: room)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: toast)
        }
        .padding(.trailing, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The one line of song and artist, cut to its room, with the fade and the scroll when it is long.
struct InnerSongLine: View {
    let title: String
    let artist: String
    /// The line's room: `barSongWidth` (372 on its side, 366 on the Duo).
    let room: CGFloat

    /// The bar song's words, as the Duo's bar shows them.
    static func words(_ state: AppState, _ ref: TrackRef) -> (title: String, artist: String) {
        let track = state.track(ref), now = ref == state.current ? Labels.now(in: state) : nil
        return (now?.title ?? track?.title ?? state.words.service, now?.artist ?? track?.artist ?? "")
    }

    /// The space between the song and the artist, and after a copy when the line scrolls.
    static let gap: CGFloat = 8, copyGap: CGFloat = 28

    /// The line's width in points: the song in 15 semibold, 8, the artist in 14.
    static func width(title: String, artist: String) -> Double {
        let song = textWidth(title, size: 15, weight: .semibold)
        return artist.isEmpty ? song : song + Double(gap) + textWidth(artist, size: 14, weight: .regular)
    }

    static func textWidth(_ text: String, size: CGFloat, weight: PlatformFont.Weight) -> Double {
        RollSchedule.width(text, size: size, weight: weight)
    }

    /// How far the line has moved at time `t`, in points: Now Playing's timing for one line
    /// (wait 1.5 s, once at 28 points a second over the line and a 28 point gap, rest 8 s).
    static func shift(width: Double, room: CGFloat, at t: Double) -> Double {
        guard let scroll = Labels.nowScroll(widths: [width], room: Double(room), at: t) else { return 0 }
        return scroll.shift * (width + Double(copyGap))
    }

    /// #1252: drawn by the shared roll (`RollLines`, `RollLine`), as every long line of the album screen.
    var body: some View {
        RollLines(widths: [Self.width(title: title, artist: artist)], rooms: [Double(room)]) { shifts in
            RollLine(shift: shifts[0]) { copy }
                .frame(width: room, height: 20, alignment: .leading)
        }
    }

    private var copy: some View {
        HStack(alignment: .firstTextBaseline, spacing: Self.gap) {
            Text(title).font(.system(size: 15, weight: .semibold))
            if !artist.isEmpty { Text(artist).font(.system(size: 14)).foregroundStyle(Color.white.opacity(0.66)) }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// A message in either bar (#1252, spec "Message in the bar, both bars"): 15 semibold, one line,
/// fade only (`RollLine` with no shift: cut at the room's edge, the last 22 points fade, no "...").
struct InnerBarMessage: View {
    let text: String
    let room: CGFloat

    var body: some View {
        RollLine(text: Text(text).font(.system(size: 15, weight: .semibold)), shift: nil)
            .frame(width: room, height: 20, alignment: .leading)
    }
}

/// The progress row: time played, the line, time left ("-2:56"), 16 high, at `barWordsLeft`,
/// `barRowTop` in the bar, `barRowWidth` wide (side: x 60, y 32, 374; Duo: x 66, y 36, 366). The times are 12 medium at 66 % white with even-width
/// digits, 8 from the line. The line is 4 high with round ends, white on 20 % white, and only
/// shows the place: it cannot be dragged.
struct InnerProgressRow: View {
    let state: AppState
    let ref: TrackRef
    let measures: InnerMeasures

    static let height: CGFloat = 16

    /// The two times and the line's share. Time left is the length minus the whole seconds
    /// played, so the two always add up to the song's length. Nothing played yet: 0:00, an empty
    /// line, and the whole length left.
    /// #1256: while a finger drags the line, the place it shows (`innerLineShown`).
    static func times(_ state: AppState, _ ref: TrackRef) -> (played: String, left: String, fraction: Double) {
        let length = max(state.track(ref)?.duration ?? 0, 0)
        let t = state.current == nil ? 0 : min(max(state.innerLineShown ?? state.t, 0), length)
        return (Labels.time(t), "-" + Labels.time(length - t.rounded(.down)), length > 0 ? t / length : 0)
    }

    /// #1256: the line's drawn width now, in design points: the row less the two times and their
    /// 8 point gaps. The full line is the full song.
    static func lineWidth(_ state: AppState, _ ref: TrackRef, measures: InnerMeasures) -> Double {
        let times = times(state, ref)
        let font = PlatformFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        func width(_ text: String) -> Double {
            Double(ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width))
        }
        return measures.barRowWidth - 16 - width(times.played) - width(times.left)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let times = Self.times(state, ref), held = state.innerLineShown != nil
        HStack(spacing: 8) {
            time(times.played, held: held)
            // #1256: held, the line is 8 high and the times white (0.2 s ease out).
            InnerProgressLine(fraction: times.fraction).frame(height: held ? 8 : 4)
            time(times.left, held: held)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: held)
        .frame(width: CGFloat(measures.barRowWidth), height: Self.height)
        .offset(x: CGFloat(measures.barWordsLeft), y: CGFloat(measures.barRowTop))
    }

    private func time(_ text: String, held: Bool) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).monospacedDigit()
            .foregroundStyle(Color.white.opacity(held ? 1 : 0.66)).lineLimit(1).fixedSize()
    }
}

/// #1256: the finger's area over the bar's progress line (`InnerMeasures.lineTouch`), placed from
/// the bar's top left. A drag moves the place in the song (`InnerLineFinger`); a tap opens the
/// playing album, as the bar's song does. VoiceOver: "Place in the song", 5 s a step.
struct InnerLineTouch: View {
    let state: AppState
    let ref: TrackRef
    let measures: InnerMeasures
    let input: @MainActor (Action) -> Void
    @State private var finger: InnerLineFinger?
    @GestureState private var down = false

    var body: some View {
        let area = measures.lineTouch
        Color.clear
            .frame(width: area.width, height: area.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($down) { _, down, _ in down = true }
                .onChanged { v in
                    if finger == nil { finger = InnerLineFinger(lineWidth: InnerProgressRow.lineWidth(state, ref, measures: measures)) }
                    if let action = finger?.move(dx: Double(v.translation.width), dy: Double(v.translation.height)) { input(action) }
                }
                .onEnded { _ in
                    if let finger { input(finger.lift) }
                    finger = nil
                })
            .onChange(of: down) { _, isDown in
                // The system ended the touch: no onEnded comes. A next turn, so a normal end
                // (whose onEnded clears `finger`) never also cancels.
                guard !isDown, let left = finger else { return }
                Task { @MainActor in
                    guard finger == left else { return }
                    finger = nil
                    if let action = left.cancel { input(action) }
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Place in the song")
            .accessibilityValue(InnerProgressRow.times(state, ref).played)
            .accessibilityAdjustableAction { direction in
                let length = state.track(ref)?.duration ?? 0, step = direction == .increment ? 5.0 : -5.0
                guard length > 0 else { return }
                input(.lineDrag(fraction: step / length))
                input(.lineLift)
            }
            .offset(x: CGFloat(area.left - measures.barLeft), y: CGFloat(area.top - measures.barTop))
    }
}

/// The line: 4 high, radius 2; the played part white over the 20 % white track, cut by the track's ends.
struct InnerProgressLine: View {
    let fraction: Double

    var body: some View {
        SwiftUI.Canvas { c, size in
            let r = size.height / 2  // round ends at 4 and at 8 high (#1256)
            let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: r, style: .circular)
            c.fill(track, with: .color(.white.opacity(0.2)))
            let played = size.width * min(max(fraction, 0), 1)
            guard played > 0 else { return }
            c.clip(to: track)
            c.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: played, height: size.height), cornerRadius: r, style: .circular),
                   with: .color(.white))
        }
    }
}
