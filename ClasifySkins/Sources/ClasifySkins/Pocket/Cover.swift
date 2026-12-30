import ClasifyCore
import SwiftUI

/// Which cover to ask for: a track has a default cover (`Track.coverID`, about 300 px) and
/// often a large one (`largeCoverID`, about 640 px). A cover drawn over 300 pixels asks for the
/// large one. The default cover stands in while it loads, up to twice its size; past that it
/// looks blurred, so the cover waits for the large one. On the Mac (Now Playing 253 px, the
/// main menu 500 px) this is the same as before; the phone draws them up to 4 times larger.
enum CoverSize {
    /// The default cover's side in pixels.
    static let small: CGFloat = 300

    /// The default cover may show for a cover of `pixels`.
    static func smallStandsIn(_ pixels: CGFloat) -> Bool { pixels <= 2 * small }

    /// The covers to try, best first, for a cover of `pixels`: the large one when it is drawn
    /// over `small` pixels, then the default one while it may stand in.
    static func ids(small: String?, large: String?, pixels: CGFloat) -> [String] {
        let plain = small.map { [$0] } ?? []
        guard let large, pixels > Self.small else { return plain }
        return smallStandsIn(pixels) ? [large] + plain : [large]
    }

    /// The best cover in memory of `ids`, best first. Asking for a cover also starts its load.
    @MainActor static func image(_ ids: [String], in artwork: Artwork) -> CGImage? {
        ids.reduce(nil) { found, id in found ?? artwork.lookup(id) }
    }

    /// CLA-202: an album's cover in Cover Flow, its song panel and its flights, drawn from a
    /// cover of `pixels` (`PocketMeasures.flowPixelSide`): the large cover on the phone, with the
    /// default one standing in while it loads. On the Mac (240 pixels) the default one, as before.
    @MainActor static func album(_ album: String, small: [String: String], large: [String: String],
                                 pixels: CGFloat, in artwork: Artwork) -> CGImage? {
        image(ids(small: small[album], large: large[album], pixels: pixels), in: artwork)
    }

    /// CLA-308 part 1: an album's small copy for Cover Flow (the phone), drawn under the real
    /// cover and in its place while it is not in memory. Nil on the Mac. It starts no load.
    /// Once a real cover is `drawn` and has been in memory longer than `softKept`, the copy is
    /// no longer drawn under it (CTO review of #983: the draw cost). With no real cover it always is.
    /// `largeAsked`: the strip asked for the large cover too (`album` with `large`), so only the
    /// covers it asked for are looked up here, and no new load starts.
    @MainActor static func soft(_ album: String, small: [String: String], large: [String: String], pixels: CGFloat,
                                drawn: CGImage?, largeAsked: Bool = true, in artwork: Artwork,
                                now: Double = Date.timeIntervalSinceReferenceDate) -> CGImage? {
        guard let key = CoverFlowTiny.key(small: small[album], large: large[album]), let soft = artwork.soft(key) else { return nil }
        if let end = softEnd(album, small: small, large: large, pixels: pixels, drawn: drawn, largeAsked: largeAsked, in: artwork),
           now >= end { return nil }
        return soft
    }

    /// CLA-371: when the small copy under the `drawn` real cover goes (`soft` gives nil from
    /// then on): the drawn picture's arrival plus `softKept`. Nil while the copy stays for good:
    /// no real cover drawn, no copy, or no arrival time known. The strip redraws a cover once at
    /// this time (`CoverSoftEnd`), so at rest the copy does not stay until the next update.
    @MainActor static func softEnd(_ album: String, small: [String: String], large: [String: String], pixels: CGFloat,
                                   drawn: CGImage?, largeAsked: Bool = true, in artwork: Artwork) -> Double? {
        guard drawn != nil, let key = CoverFlowTiny.key(small: small[album], large: large[album]), artwork.soft(key) != nil
        else { return nil }
        // Codex on #983: the arrival time of the picture that is drawn, not of another size
        // (an old large cover's time would end the copy as a newer small one fades in).
        let drawnID = ids(small: small[album], large: largeAsked ? large[album] : nil, pixels: pixels).first { artwork.lookup($0) === drawn }
        return drawnID.flatMap { artwork.loadedAt($0) }.map { $0 + softKept }
    }

    /// How long the small copy stays under a real cover that came: its 0.2 s fade, and a margin.
    static let softKept = 0.3
}

/// CLA-371: one redraw of a Cover Flow cover at `at` (`CoverSize.softEnd`), when its small copy
/// goes, and none after. Without it the copy stayed under a cover that came at rest until the
/// next update of the strip (a glide or another cover's arrival), and the cover's reflection drew
/// its top and bottom edge rows up to 61 levels darker all that time. Nil, or a time that has
/// passed: no redraw. A new `at` (the cover loads again) or the cover going away ends the old one.
struct CoverSoftEnd: TimelineSchedule {
    let at: Double?

    func entries(from start: Date, mode: TimelineScheduleMode) -> [Date] {
        guard let at else { return [start] }
        let end = Date(timeIntervalSinceReferenceDate: at)
        return end > start ? [start, end] : [start]
    }
}

/// A track's cover in Now Playing and the main menu: the loaded image, or else a blue-grey
/// square with white joined notes. The square is the same for a track with no cover, a cover
/// that is loading and a cover that failed (Jason, 2026-11-06).
struct CoverArt: View {
    let image: CGImage?
    /// The size of the joined notes.
    var notesSize: CGFloat = 54
    /// CLA-310: the lock card's Off look: the placeholder's colors through `LockDim`'s formula.
    var dim = false
    /// CLA-308 part 1 (Cover Flow on the phone): the cover's small copy. It is drawn, scaled up
    /// smoothly, under the real cover and in its place while the real one is not in memory; the
    /// real cover fades in over it (`softFade`) while it stays fully opaque: no dip, no empty
    /// moment. Nil: as before (the real cover, or the square).
    var under: CGImage? = nil
    /// CLA-308 part 1: Cover Flow on the phone (`Features.coverFlowTiny`). A cover with a picture
    /// keeps one structure whether its small copy is under it or not, so the copy can go once
    /// the real cover has faded in, with no change on screen. False: as before.
    var softLayer = false
    /// #1425 (`Features.listFirst`, Cover Flow on the phone): a cover that comes to the empty square
    /// fades in over it (`softFade`), and so does its reflection. False: it cuts in, as before.
    var fadesIn = false
    /// CLA-371: one pixel, for the copy's inset under a real cover.
    @Environment(\.displayScale) var displayScale

    /// CLA-308 part 1: the real cover's fade over its small copy, as Now Playing's cover change
    /// (`PocketNowPlaying.coverFade`, 0.2 s).
    static var softFade: Animation { .easeInOut(duration: softFadeTime) }
    /// Only a test changes it, to read the fade part way.
    static var softFadeTime = 0.2
    /// #1425: the empty square under a cover that fades in: at half the time still 99 % there.
    static var squareHold: Animation { .timingCurve(1, 0, 1, 0, duration: softFadeTime) }

    /// A cover that showed, with the cover ID it belongs to.
    struct Shown {
        let coverID: String
        let image: CGImage
    }

    /// The image to draw: the track's cover, or the last cover that showed. The last cover stays
    /// while the next one loads, and always when it is the same cover, so a cover that drops out
    /// of memory never blinks to the square. A track with no cover, or whose cover failed, gets
    /// the square at once.
    static func shown(fresh: CGImage?, coverID: String?, pending: Bool, last: Shown?) -> CGImage? {
        if let fresh { return fresh }
        guard let last, pending || last.coverID == coverID else { return nil }
        return last.image
    }

    /// #1232: as `shown`, but where it gives the square for a track with a cover, `standIn`
    /// (Now Playing after a flight: the flown album cover). The track's cover and the last cover
    /// come first (Codex on #1239: a next song's load keeps the last song's cover, as before).
    static func shown(fresh: CGImage?, coverID: String?, pending: Bool, last: Shown?, standIn: () -> CGImage?) -> CGImage? {
        if let kept = shown(fresh: fresh, coverID: coverID, pending: pending, last: last) { return kept }
        return coverID == nil ? nil : standIn()
    }

    var body: some View {
        if softLayer, fadesIn {
            let empty = under == nil && image == nil
            ZStack {
                // The square stays whole under the cover until the fade is almost done. It is a
                // layer with an opacity, not a view that goes: as one that went, it was gone from
                // the first frame and the white ground showed through (CI on #1434).
                EmptyCover(notesSize: notesSize, dim: dim)
                    .opacity(empty ? 1 : 0)
                    .animation(empty ? nil : Self.squareHold, value: empty)
                softPicture
            }
            .compositingGroup()
            .transaction(value: image == nil) { $0.animation = Self.softFade }
        } else if softLayer, under != nil || image != nil {
            softPicture
        } else if let image {
            // A new image fades in over 0.2 s instead of a hard cut.
            Image(decorative: image, scale: 1).resizable().scaledToFill()
                .id(ObjectIdentifier(image))
                .transition(.opacity)
        } else {
            EmptyCover(notesSize: notesSize, dim: dim)
        }
    }

    /// `softLayer`: the cover, over its small copy when it has one.
    private var softPicture: some View {
        ZStack {
            if let under {
                // CLA-371: under a real cover the copy is inset 1 pixel, so it never adds its
                // coverage to the cover's soft edge pixel (that edge drew up to 55 levels
                // stronger for `softKept`). The copy is square, so it stays inside its inset
                // frame. With no real cover the inset is 0: the copy-only look as before.
                Image(decorative: under, scale: 1).resizable().interpolation(.high).scaledToFill()
                    .padding(image == nil ? 0 : 1 / displayScale)
                    .animation(nil, value: image == nil)
            }
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .id(ObjectIdentifier(image))
                    .transition(.opacity)
            }
        }
        // One layer: the reflection's fade mask and a turned cover's edge smoothing then see
        // one picture, not two stacked ones (CI on #983: the reflection drew about twice as
        // strong while the copy was under the real cover).
        .compositingGroup()
        // Only over a small copy: with none under it, a change of picture keeps the
        // transaction it came in (as the plain branch below), so it draws as before.
        .transaction(value: image.map(ObjectIdentifier.init)) { if under != nil { $0.animation = Self.softFade } }
    }

    /// The reflection under a cover of `side` points: the cover's lower part mirrored, fading out downward.
    func reflection(side: CGFloat, height: CGFloat, strength: Double = 0.35) -> some View {
        reflection(side: side, height: height, fade: [FadeStop(strength, at: 0), FadeStop(0, at: 1)])
    }

    /// The same with a fade of several stops (CLA-228, Now Playing on the Mac). The placeholder
    /// keeps its own 0.45 fade.
    @ViewBuilder func reflection(side: CGFloat, height: CGFloat, fade: [FadeStop]) -> some View {
        if fadesIn {
            let empty = image == nil && under == nil
            ZStack {
                reflectionLayer(side: side, height: height, fade: fade).id(empty).transition(.opacity)
            }
            .animation(Self.softFade, value: empty)
        } else {
            reflectionLayer(side: side, height: height, fade: fade)
        }
    }

    private func reflectionLayer(side: CGFloat, height: CGFloat, fade: [FadeStop]) -> some View {
        Group {
            if image != nil || under != nil {
                self.frame(width: side, height: side)
                    .scaleEffect(x: 1, y: -1, anchor: .center)
                    .frame(width: side, height: height, alignment: .top)
                    .clipped()
            } else {  // the mockup turns the placeholder's gradient over, without the notes
                EmptyCover(notesSize: nil, dim: dim)
            }
        }
        .frame(width: side, height: height)
        .mask {
            if image == nil && under == nil {
                LinearGradient.vertical(.black.opacity(0.45), .clear)
            } else {
                LinearGradient(stops: fade.map { .init(color: .black.opacity($0.opacity), location: $0.location) },
                               startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// The empty cover: a gradient with the joined notes, or for the reflection (`notesSize` nil) the
/// gradient turned over, without them. A view of its own, because `CoverArt.reflection` is called
/// outside `CoverArt`'s body, where a value from the environment is only its default.
private struct EmptyCover: View {
    let notesSize: CGFloat?
    let dim: Bool
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        let top = tone(palette.emptyCoverTop, palette.emptyCoverDimTop)
        let bottom = tone(palette.emptyCoverBottom, palette.emptyCoverDimBottom)
        if let notesSize {
            LinearGradient.vertical(top, bottom).overlay {
                IconView(.note, width: notesSize, height: notesSize)
                    .foregroundStyle(tone(palette.emptyCoverNote, palette.emptyCoverDimNote))
            }
        } else {
            LinearGradient.vertical(bottom, top)
        }
    }

    /// `dim` (the Always-On card): the palette's own dim value, else `LockDim`'s formula.
    private func tone(_ hex: UInt32, _ dimHex: UInt32?) -> Color {
        guard dim else { return Color(hex: hex) }
        return dimHex.map { Color(hex: $0) } ?? LockDim.color(hex)
    }
}

/// The photo's tilt: the mockup's CSS `matrix3d(1.164835, 0.082418, 0, 0.001259, 0,1,0,0,
/// 0,0,1,0, 0,0,0,1)` with `transform-origin: 0 0`. A point (x, y) moves to
/// (1.164835 x, 0.082418 x + y) / (1 + 0.001259 x), so the 126.6 point cover is 126.6 tall
/// on the left and about 109 on the right.
/// CLA-202: a larger cover takes a smaller perspective term (`PocketMeasures.nowTilt`), so it
/// tilts the same.
struct Tilt: GeometryEffect {
    var perspective: CGFloat = 0.001259

    func effectValue(size: CGSize) -> ProjectionTransform {
        var t = ProjectionTransform()
        t.m11 = 1.164835
        t.m12 = 0.082418
        t.m13 = perspective
        return t
    }
}
