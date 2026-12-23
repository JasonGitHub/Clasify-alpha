import ClasifyCore
import SwiftUI

/// The album screen's background (spec 9): the middle album's own cover, blurred wide and dark
/// (`InnerBackdrop`), fading to the next album's during a swipe, under a fine grain. Until an
/// album's picture is made, and with no cover, the states' neutral dark (#36404a to #1b2026).
///
/// #1247 (Designer 2's rule, 12-23): the colour aims at the blend by the strip's place and eases
/// to it in about 0.25 s (`InnerBackdropEase`), so a fast swipe never cuts; a picture not ready
/// keeps the last ready blend; the dark shows only for an album with no cover and before any
/// picture is ready. The frame clock runs only while the colour moves (`TimelineView`, paused
/// once settled) and adds no work at rest.
///
/// Where the pictures are made, and how many stay: `InnerBackdrop.make` runs off the main thread,
/// in a detached task of this view (`made`), from the cover already in memory (`artwork`). Each
/// picture is 119 x 84 pixels (about 40 KB). It keeps at most `kept` pictures (about 0.5 MB), in
/// memory only. Nothing is written to disk, and no cover is loaded for it.
struct InnerBackground: View {
    let state: AppState
    let place: Double
    /// The strip's cover size in pixels: the background is made from the cover the strip asks for.
    let pixels: CGFloat
    /// Pictures made before (tests), by album ID.
    var given: [String: CGImage] = [:]
    /// The pictures made so far. The screen owns it, outside the glide's clock, so a new glide
    /// (a new run of frames) keeps them (Codex on #1196).
    var cache: InnerBackdropCache
    @Environment(\.artwork) private var artwork
    private var made: [String: CGImage] { cache.made }

    /// Pictures kept in memory: the blend's (`InnerBackdropEase.most`), the two drawn, and two
    /// more; 12 x 40 KB, about 0.5 MB.
    static let kept = InnerBackdropEase.most + 4

    var body: some View {
        let albums = state.coverFlowAlbums
        let shown = InnerStripPose.background(place: place, count: albums.count)
        let first = shown.map { albums[$0.album].id }
        let next = shown.map { albums[$0.next].id }
        let wanted = [first, next].compactMap { $0 }
        let ease = cache.ease
        let target = shown.map { s in
            InnerBackdropEase.target(album: albums[s.album].id, next: albums[s.next].id, share: s.share,
                                     ready: { picture($0) != nil }, noCover: noCover, last: ease.target)
        } ?? [InnerBackdropEase.dark: 1]
        // The clock runs only while the colour moves. Reading `rested` here redraws the view when
        // the ease settles, so the clock pauses then.
        let settled = cache.rested >= 0 && (ease.isEmpty || ease.settled(at: Date.timeIntervalSinceReferenceDate))
        // A new task when a drawn album's cover comes into memory, so its picture is made then.
        let key = wanted.map { $0 + (cover($0) == nil ? "-" : "+") }
        ZStack {
            // The mock's `radial-gradient(90% 90% at 50% 20%, #36404a, #1b2026)`.
            EllipticalGradient(colors: [Color(hex: 0x36404a), Color(hex: 0x1b2026)], center: UnitPoint(x: 0.5, y: 0.2),
                               startRadiusFraction: 0, endRadiusFraction: 0.9)
            TimelineView(.animation(minimumInterval: nil, paused: settled)) { context in
                // Before the first aim (a picture of the screen, the first frame): the target at once.
                let weights = ease.isEmpty ? target : ease.weights(at: context.date.timeIntervalSinceReferenceDate)
                let _ = cache.countFrame()
                ZStack {
                    // Any fixed order shows the same blend; by ID, so each layer keeps its place.
                    ForEach(InnerBackdropEase.opacities(weights, order: weights.keys.sorted())) { layer in
                        if let image = picture(layer.id) {
                            Image(decorative: image, scale: 1).resizable().interpolation(.high).opacity(layer.opacity)
                        }
                    }
                }
            }
            InnerGrain.image.resizable(resizingMode: .tile)
        }
        .onChange(of: target, initial: true) { _, aim in cache.aim(aim) }
        .task(id: key) { await make(wanted) }
        .task(id: ease.since) { await cache.restWhenSettled() }
    }

    /// The album's background picture, if made.
    private func picture(_ id: String) -> CGImage? { given[id] ?? made[id] }

    /// The album has no cover to make a picture from: no cover ID, or each of its covers failed.
    private func noCover(_ id: String) -> Bool {
        let ids = CoverSize.ids(small: state.albumCovers[id], large: state.albumLargeCovers[id], pixels: pixels)
        return ids.isEmpty || ids.allSatisfy { artwork.failed($0) }
    }

    /// The album's cover in memory, as the strip draws it.
    private func cover(_ album: String) -> CGImage? {
        CoverSize.album(album, small: state.albumCovers, large: state.albumLargeCovers, pixels: pixels, in: artwork)
    }

    /// Makes the pictures of `ids` that are not made yet, one at a time, off the main thread.
    private func make(_ ids: [String]) async {
        for id in ids where given[id] == nil && made[id] == nil {
            guard let image = cover(id) else { continue }
            let source = InnerBackdropSource(image: image)
            let picture = await Task.detached(priority: .userInitiated) { InnerBackdropSource.picture(of: source.image) }.value
            // #1247: a picture made is kept, also when the place moved on meanwhile (the task
            // was cancelled); before, it was dropped and made again while the dark showed.
            if let picture { cache.add(picture.image, tint: picture.tint, for: id, keeping: ids + cache.ease.ids.sorted()) }
            guard !Task.isCancelled else { return }
        }
    }
}

/// The background pictures in memory, by album ID, newest last: at most `InnerBackground.kept`.
@MainActor @Observable final class InnerBackdropCache {
    private(set) var made: [String: CGImage] = [:]
    /// Each album's own dark color (`InnerBackdrop.tint`), for its song page (Skins 2).
    private(set) var tints: [String: InnerBackdrop.RGB] = [:]
    @ObservationIgnored private var order: [String] = []
    /// CLA-402 (Codex on #1223): each open album's song list scroll, in points from its top, so
    /// Keep Screen On's dark copy (drawn with no scroll view) shows the rows where they are.
    @ObservationIgnored var songTops: [String: CGFloat] = [:]
    /// #1247: the background's blend and its ease.
    private(set) var ease = InnerBackdropEase()
    /// Changes when the ease settles, so the background pauses its frame clock.
    private(set) var rested = 0
    /// Frames the background's clock drew (tests: the clock stops at rest).
    @ObservationIgnored private(set) var frames = 0

    init() {}

    func aim(_ target: [String: Double]) { ease.aim(target, at: Date.timeIntervalSinceReferenceDate) }

    func countFrame() { frames += 1 }

    /// Waits until the ease settles, then tells the background (a new task on each aim).
    func restWhenSettled() async {
        guard !ease.isEmpty else { return }
        let left = ease.settleTime - Date.timeIntervalSinceReferenceDate
        if left > 0 { try? await Task.sleep(nanoseconds: UInt64((left + 0.02) * 1_000_000_000)) }
        guard !Task.isCancelled else { return }
        rested += 1
    }

    /// Keeps `picture` for `id`; the oldest picture not in `drawn` goes first.
    func add(_ picture: CGImage, tint: InnerBackdrop.RGB? = nil, for id: String, keeping drawn: [String]) {
        made[id] = picture
        tints[id] = tint
        order.removeAll { $0 == id }
        order.append(id)
        while order.count > InnerBackground.kept, let old = order.first(where: { !drawn.contains($0) }) {
            order.removeAll { $0 == old }
            made[old] = nil
            tints[old] = nil
        }
    }
}

/// A cover on its way to the background's task.
///
/// `@unchecked Sendable`, and safe: a `CGImage` cannot change once made, and the task only reads
/// it (as `PhoneLockActivity.Picture` does).
struct InnerBackdropSource: @unchecked Sendable {
    let image: CGImage
    /// The cover's own dark color, made from the same pixels (`picture(of:)` only).
    var tint: InnerBackdrop.RGB? = nil

    /// The cover's side, in pixels, as the recipe reads it: its canvas is 179 pixels wide.
    static let side = 180

    /// The background picture of `cover`: its pixels at `side`, through `InnerBackdrop.make`.
    static func picture(of cover: CGImage) -> InnerBackdropSource? {
        let n = side, space = CGColorSpace(name: CGColorSpace.sRGB)!
        var rgba = [UInt8](repeating: 0, count: n * n * 4)
        let drawn = rgba.withUnsafeMutableBytes { bytes -> Bool in
            guard let c = CGContext(data: bytes.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(cover, in: CGRect(x: 0, y: 0, width: n, height: n))  // a cover is opaque: premultiplied is the same
            return true
        }
        guard drawn else { return nil }
        let p = InnerBackdrop.make(rgba: rgba, width: n, height: n)
        let tint = InnerBackdrop.tint(rgba: rgba, width: n, height: n)
        guard let provider = CGDataProvider(data: Data(p.rgba) as CFData),
              let image = CGImage(width: p.width, height: p.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: p.width * 4,
                                  space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return InnerBackdropSource(image: image, tint: tint)
    }
}

/// The mock's fine grain over the background (`b/grain.png`): 160 x 160 pixels drawn at 80
/// points, each pixel black or white at 0 to 7 / 255. Made in memory, the same every time.
enum InnerGrain {
    static let side = 160

    @MainActor static let image: Image = {
        let n = side
        var seed: UInt64 = 0x1170
        func next() -> UInt64 {  // SplitMix64
            seed &+= 0x9E37_79B9_7F4A_7C15
            var z = seed
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        for i in 0..<(n * n) {
            let r = next(), alpha = UInt8(r & 7), white = r >> 8 & 1 == 1
            let v = white ? alpha : 0  // premultiplied
            bytes[i * 4] = v; bytes[i * 4 + 1] = v; bytes[i * 4 + 2] = v; bytes[i * 4 + 3] = alpha
        }
        let image = CGImage(
            width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return Image(decorative: image, scale: 2)
    }()
}

extension EnvironmentValues {
    /// CLA-402: the album screen's cache, for the song list's scroll (`InnerBackdropCache.songTops`).
    @Entry var innerBackdropCache: InnerBackdropCache? = nil
}
