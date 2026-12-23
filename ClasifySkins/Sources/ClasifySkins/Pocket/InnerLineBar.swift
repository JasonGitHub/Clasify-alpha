import ClasifyCore
import SwiftUI

// The bottom bar with a progress line, on a phone on its side (sideways spec, "Bottom bar with a
// progress line"; Jason's BUILD OK 15:54 JST 12-23; mock `.line #now`). `InnerBar` draws the bar,
// its cover and its keys; these are the parts that differ from the Duo's bar: the song and the
// artist on one line, and the progress row under them in place of the ring.

/// The cover, then the song and the artist on one line (song 15 semibold white, 8 gap, artist 14
/// at 66 % white), 8 under the bar's top. A message takes the line's place, in the middle of the
/// bar's height. A line too long for its room has no "...": its last 22 points fade out, and it
/// scrolls as Now Playing's lines do (`Labels.nowScroll`). A new song starts from the left.
struct InnerLineSong<Cover: View>: View {
    let state: AppState
    let ref: TrackRef
    let cover: Cover
    let toast: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let words = InnerSongLine.words(state, ref)
        HStack(spacing: 12) {
            cover
            ZStack(alignment: .topLeading) {
                InnerSongLine(title: words.title, artist: words.artist)
                    .id(ref.playlist + "\u{1F}" + ref.track)  // a new song starts from the left
                    .padding(.top, 8)
                    .opacity(toast == nil ? 1 : 0)
                InnerBarMessage(text: toast ?? "", room: InnerSongLine.room)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .opacity(toast == nil ? 0 : 1)
            }
            .frame(width: InnerSongLine.room)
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

    /// The bar song's words, as the Duo's bar shows them.
    static func words(_ state: AppState, _ ref: TrackRef) -> (title: String, artist: String) {
        let track = state.track(ref), now = ref == state.current ? Labels.now(in: state) : nil
        return (now?.title ?? track?.title ?? state.words.service, now?.artist ?? track?.artist ?? "")
    }

    /// The line's room: x 238 to 610 of the side design (spec "372 wide").
    static let room: CGFloat = 372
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
    static func shift(width: Double, at t: Double) -> Double {
        guard let scroll = Labels.nowScroll(widths: [width], room: Double(room), at: t) else { return 0 }
        return scroll.shift * (width + Double(copyGap))
    }

    /// #1252: drawn by the shared roll (`RollLines`, `RollLine`), as every long line of the album screen.
    var body: some View {
        RollLines(widths: [Self.width(title: title, artist: artist)], rooms: [Double(Self.room)]) { shifts in
            RollLine(shift: shifts[0]) { copy }
                .frame(width: Self.room, height: 20, alignment: .leading)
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
/// fade only (`RollLine` with no shift: cut at the room's edge, the last 22 points fade, no "…").
struct InnerBarMessage: View {
    let text: String
    let room: CGFloat

    var body: some View {
        RollLine(text: Text(text).font(.system(size: 15, weight: .semibold)), shift: nil)
            .frame(width: room, height: 20, alignment: .leading)
    }
}

/// The Duo bar's song (15 semibold) over its artist (13 at 66 % white), one line each in the
/// bar's room (#1252). Long lines fade at the end and roll with Now Playing's rule, in turn
/// (`RollLines`). The caller gives it an `.id` per song, so a new song starts from the left.
struct InnerDuoLines: View {
    let title: String
    let artist: String
    let room: CGFloat

    var body: some View {
        let widths = [InnerSongLine.textWidth(title, size: 15, weight: .semibold), InnerSongLine.textWidth(artist, size: 13, weight: .regular)]
        RollLines(widths: widths, rooms: [Double(room), Double(room)]) { shifts in
            VStack(alignment: .leading, spacing: 0) {
                RollLine(text: Text(title).font(.system(size: 15, weight: .semibold)), shift: shifts[0])
                    .frame(width: room, height: 20, alignment: .leading)
                RollLine(text: Text(artist).font(.system(size: 13)).foregroundStyle(Color.white.opacity(0.66)), shift: shifts[1])
                    .frame(width: room, height: 18, alignment: .leading)
            }
        }
    }
}

/// The progress row: time played, the line, time left ("-2:56"). x 60 and y 32 in the bar
/// (x 238, y 386 of the design), 374 x 16. The times are 12 medium at 66 % white with even-width
/// digits, 8 from the line. The line is 4 high with round ends, white on 20 % white, and only
/// shows the place: it cannot be dragged.
struct InnerProgressRow: View {
    let state: AppState
    let ref: TrackRef

    static let left: CGFloat = 60, top: CGFloat = 32, width: CGFloat = 374, height: CGFloat = 16

    /// The two times and the line's share. Time left is the length minus the whole seconds
    /// played, so the two always add up to the song's length. Nothing played yet: 0:00, an empty
    /// line, and the whole length left.
    static func times(_ state: AppState, _ ref: TrackRef) -> (played: String, left: String, fraction: Double) {
        let length = max(state.track(ref)?.duration ?? 0, 0)
        let t = state.current == nil ? 0 : min(max(state.t, 0), length)
        return (Labels.time(t), "-" + Labels.time(length - t.rounded(.down)), length > 0 ? t / length : 0)
    }

    var body: some View {
        let times = Self.times(state, ref)
        HStack(spacing: 8) {
            time(times.played)
            InnerProgressLine(fraction: times.fraction).frame(height: 4)
            time(times.left)
        }
        .frame(width: Self.width, height: Self.height)
        .offset(x: Self.left, y: Self.top)
    }

    private func time(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).monospacedDigit()
            .foregroundStyle(Color.white.opacity(0.66)).lineLimit(1).fixedSize()
    }
}

/// The line: 4 high, radius 2; the played part white over the 20 % white track, cut by the track's ends.
struct InnerProgressLine: View {
    let fraction: Double

    var body: some View {
        SwiftUI.Canvas { c, size in
            let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 2, style: .circular)
            c.fill(track, with: .color(.white.opacity(0.2)))
            let played = size.width * min(max(fraction, 0), 1)
            guard played > 0 else { return }
            c.clip(to: track)
            c.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: played, height: size.height), cornerRadius: 2, style: .circular),
                   with: .color(.white))
        }
    }
}
