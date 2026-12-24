import ClasifyCore
import QuartzCore
import SwiftUI
import Synchronization

/// DIAG only (not for merge): each schedule asked: start, until, count, last entry.
enum GlideScheduleLog { static let shared = Mutex<[(Double, Double, Int, Double)]>([]) }

/// Skins 1 (#1170, plan section 12, part 6): the album screen of the iPhone Duo's inner display
/// held wide, and of an iPhone on its side: the background, the album strip and the title under
/// the middle cover. Only what the state says is drawn (`innerPlace`, `InnerStripPose`,
/// `InnerLayout`); the finger, the open album and the bar come in later parts. Sizes come from
/// `InnerLayout` (#1185), in design points, scaled to the window. `PocketSkin` shows it on the phone when `innerShows`.
struct InnerAlbumScreen: View {
    let state: AppState
    /// Backgrounds already made, by album ID. Tests pass them in: `ImageRenderer` runs no task.
    var backdrops: [String: CGImage] = [:]
    var input: @MainActor (Action) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.reduceMotionOverride) private var reduceMotionOverride  // tests only (as CLA-394)
    /// The system's Reduce Motion, unless a test sets `reduceMotionOverride` (the CI Mac has it on).
    private var reduceMotion: Bool { PocketScreen.reduceMotion(system: systemReduceMotion, override: reduceMotionOverride) }
    /// #1241: the phone's fast frame rate request (`PhoneFrameRate`); nil on the Mac and in tests.
    @Environment(\.frameRateRequests) private var frameRequests
    /// The background pictures, kept outside the glide's frames (`.id(end)` below). The phone
    /// skin passes its own, so Keep Screen On's dark copy draws the same pictures (Codex on #1223).
    @State private var cache: InnerBackdropCache
    /// The finger on the open album, while it is down; outside the glide's frames too, so a
    /// new run of frames (a page drag ends the open's spring) keeps the finger (Codex on #1216).
    @State private var swipe: InnerPageSwipe?
    /// The finger on the closed strip, while it is down (plan part 10).
    @State private var strip: InnerStripFinger?
    /// #1248 (log only): the drag's touch times, while the finger is down.
    @State private var dragLog: InnerDragLog?
    @Environment(\.innerDragLog) private var innerDragLog

    init(state: AppState, backdrops: [String: CGImage] = [:], cache: InnerBackdropCache? = nil,
         input: @escaping @MainActor (Action) -> Void = { _ in }) {
        self.state = state
        self.backdrops = backdrops
        _cache = State(initialValue: cache ?? InnerBackdropCache())
        self.input = input
    }

    var body: some View {
        GeometryReader { geo in
            // A finger's drag needs no clock: each move is a new state. The glide runs on the
            // screen's clock until the spring rests (Codex on #1196: a settled glide stays in the
            // state); with Reduce Motion there is no glide (spec 10), so no frames either.
            // The sleeve's open and close (`inner.move`) runs on the same clock.
            let ends = [state.inner.glide, state.inner.move].compactMap { $0.map(Self.restTime) }
            let end = reduceMotion ? nil : ends.max()
            // The finger's gesture sits on this stack, outside the frames' `.id(end)`.
            ZStack {
                TimelineView(InnerGlideSchedule(until: end.map(Date.init(timeIntervalSinceReferenceDate:)))) { time in
                    let place = reduceMotion && state.inner.drag == nil
                        ? Double(state.innerIndex) : state.innerPlace(at: time.date.timeIntervalSinceReferenceDate)
                    // Reduce Motion: the album opens and closes at once; a finger on the page still moves it.
                    let fold = reduceMotion && state.inner.page == nil
                        ? (state.inner.open ? 1 : 0) : state.innerFold(at: time.date.timeIntervalSinceReferenceDate)
                    InnerAlbumFrame(state: state, place: place, size: geo.size, given: backdrops, cache: cache, fold: fold,
                                    input: input)
                }
                .id(end)  // a new glide: a new run of frames
            }
            .contentShape(Rectangle())
            .simultaneousGesture(pageSwipe(geo.size),
                                 including: state.inner.open || swipe != nil || strip != nil || state.innerLook == .albums
                                     ? .all : .subviews)
        }
        .ignoresSafeArea()
        // #1241: the strip's drag and glide and the album's open, close and swipe ask for the fast
        // rate, as the front Cover Flow; each state change asks again, and the request ends by
        // itself at its time (`InnerFrameRate.until`).
        .onAppear { askFrameRate() }
        .onChange(of: state.inner) { askFrameRate() }
        .onChange(of: state.innerLook) { askFrameRate() }
        .onChange(of: reduceMotion) { askFrameRate() }
        .onDisappear { frameRequests?.inner(until: nil) }
    }

    /// #1241: the request until the time `InnerFrameRate.until` gives, moved from the state's clock
    /// (`Date`) to the display link's (`CACurrentMediaTime`).
    private func askFrameRate() {
        guard let frameRequests else { return }
        let now = Date.timeIntervalSinceReferenceDate
        let until = InnerFrameRate.until(state, at: now, reduceMotion: reduceMotion)
        frameRequests.inner(until: until.map { CACurrentMediaTime() + ($0 - now) })
    }
}

extension InnerAlbumScreen {
    /// The open album (the mock's `page`): a swipe to the left folds the page back under the
    /// finger, a tap beside the page closes. With the list's scroll and the song buttons.
    /// Closed: the strip's drag, lift and tap (`InnerStripFinger`), from a finger above the bar.
    func pageSwipe(_ size: CGSize) -> some Gesture {
        let layout = InnerLayout(width: size.width, height: size.height)
        let m = layout.measures, k = CGFloat(layout.scale)
        let left = (size.width - CGFloat(m.width) * k) / 2
        return DragGesture(minimumDistance: 0)
            .onChanged { v in
                let at = CGPoint(x: (v.startLocation.x - left) / k, y: v.startLocation.y / k)
                if swipe == nil && (strip != nil || (!state.inner.open && state.innerLook == .albums)) {
                    // The closed strip: drag, lift and tap (`InnerStripFinger`).
                    if strip == nil {
                        // #1248: the finger holds the cover under it, from the strip's place now.
                        let now = Date.timeIntervalSinceReferenceDate
                        let count = state.coverFlowAlbums.count, shown = state.innerPlace(at: now)
                        let still = reduceMotion && state.inner.drag == nil  // Reduce Motion shows the middle album
                        strip = InnerStripFinger(at: at, in: m, place: still ? Double(state.innerIndex) : shown, count: count, layout: layout,
                                                 storePlace: still ? InnerStripPhysics.unGiven(shown, count: count) : nil)
                        dragLog = strip == nil ? nil : InnerDragLog(at: CACurrentMediaTime())
                    }
                    if let travel = strip?.move(dx: Double(v.translation.width / k), dy: Double(v.translation.height / k)) {
                        dragLog?.moved(at: CACurrentMediaTime())
                        input(.flowDrag(travel: travel))
                    }
                    return
                }
                guard state.inner.open || swipe != nil else { return }
                if swipe == nil {
                    let now = Date.timeIntervalSinceReferenceDate
                    let fold = reduceMotion && state.inner.page == nil ? 1 : state.innerFold(at: now)
                    swipe = InnerPageSwipe(start: fold, at: at, in: m)
                }
                if let p = swipe?.move(dx: Double(v.translation.width / k), dy: Double(v.translation.height / k)) {
                    input(.pageDrag(progress: p))
                }
            }
            .onEnded { v in
                if let finger = strip {
                    let speed = Double(v.velocity.width / k)
                    let fast = InnerFrameRate.until(state, at: Date.timeIntervalSinceReferenceDate, reduceMotion: reduceMotion) != nil
                    for action in finger.lift(speed: speed, count: state.coverFlowAlbums.count, layout: layout) { input(action) }
                    // #1248 (log only): the drag's touch times, numbers only.
                    if finger.moved, let line = dragLog?.line(at: CACurrentMediaTime(), liftSpeed: speed,
                                                              fastAsked: fast) { innerDragLog?(line) }
                    dragLog = nil
                } else if let action = swipe?.lift(speed: Double(v.velocity.width / k)) { input(action) }
                swipe = nil
                strip = nil
            }
    }

    /// When `glide` comes to rest (`CoverFlowSpring.rests`), in its own seconds; at most 5 s on.
    static func restTime(_ glide: CoverFlowSpring) -> Double { InnerFrameRate.restTime(glide) }
}

/// Frames at 120 a second from the start until `until`; with no end, only the first frame.
struct InnerGlideSchedule: TimelineSchedule {
    let until: Date?

    func entries(from start: Date, mode: TimelineScheduleMode) -> [Date] {
        guard let until, until > start else {
            GlideScheduleLog.shared.withLock { $0.append((start.timeIntervalSinceReferenceDate, until?.timeIntervalSinceReferenceDate ?? -1, 0, start.timeIntervalSinceReferenceDate)) }
            return [start]
        }
        let count = min(Int(until.timeIntervalSince(start) * 120) + 1, 600)
        GlideScheduleLog.shared.withLock { $0.append((start.timeIntervalSinceReferenceDate, until.timeIntervalSinceReferenceDate, count, start.timeIntervalSinceReferenceDate + Double(count) / 120)) }
        return (0...count).map { start.addingTimeInterval(Double($0) / 120) }
    }
}

/// The screen at one place of the strip.
struct InnerAlbumFrame: View {
    let state: AppState
    let place: Double
    let size: CGSize
    var given: [String: CGImage] = [:]
    var cache = InnerBackdropCache()
    /// How the side fade is drawn: tests compare `asOne` with the others.
    var fadeMode = InnerFadeMode.asOne
    /// The open album's fold (`AppState.innerFold`): 0 closed, 1 open.
    var fold = 0.0
    /// How the side covers fade as the album opens: tests compare `asOne` with the others.
    var openFade = InnerOpenFade.asOne
    /// Song page colors made before (tests), by album ID.
    var tints: [String: InnerBackdrop.RGB] = [:]
    /// False in tests: the song rows are drawn with no scroll view.
    var scrolls = true
    /// Tests: the loading light's time (part 9). Nil: the screen's own clock.
    var lightTime: Double?
    var input: @MainActor (Action) -> Void = { _ in }
    @Environment(\.artwork) private var artwork
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let layout = InnerLayout(width: size.width, height: size.height)
        let m = layout.measures, k = CGFloat(layout.scale)
        let albums = state.coverFlowAlbums
        // The design is centered in the window (a phone on its side wider than 956 x 440 scaled).
        let left = (size.width - CGFloat(m.width) * k) / 2
        // While the album opens or closes, its cover is the sleeve's (the mock's `.cv.mid`), and
        // the side covers move out and fade (`open`).
        let sleeve = fold > 0.0005 || state.inner.open
        let middle = state.innerIndex
        let covers = layout.covers(count: albums.count, place: place, open: fold)
            .filter { !sleeve || $0.index != middle }
            .map { c -> InnerShownCover in
                var pose = c.pose
                if sleeve && openFade.flat && c.index != middle { pose.opacity = 1 }
                return InnerShownCover(index: c.index, pose: pose)
            }
        let pixels = CGFloat(m.side) * k * displayScale
        // Part 9: loading, no albums, can't reach draw their own look on the neutral background.
        let look = state.innerLook, neutral = InnerStates.neutral(look)
        ZStack(alignment: .topLeading) {
            InnerBackground(state: state, place: place, pixels: pixels, given: given, cache: cache)
                .frame(width: size.width, height: size.height)
            if neutral {
                InnerStateBackdrop().frame(width: size.width, height: size.height).transition(.opacity)
            }
            ZStack(alignment: .topLeading) {
                if neutral {
                    InnerStateLayer(state: state, layout: layout, time: lightTime, input: input)
                        .transition(.opacity)
                } else {
                    albumsLook(layout, covers: covers, sleeve: sleeve, middle: middle)
                        .transition(.opacity)
                }
                if InnerStates.airplane(state) { InnerAirplane(measures: m) }
                InnerBar(state: state, measures: m, input: input)  // the bottom bar (part 8)
            }
            .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
            .scaleEffect(k, anchor: .topLeading)
            .offset(x: left)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(Color(hex: 0x0b0c0e))
        .clipped()
        // The albums fade in over 0.3 s when they arrive (spec); none under Reduce Motion.
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: look)
    }

    /// The albums: the strip, the title and the open album.
    @ViewBuilder private func albumsLook(_ layout: InnerLayout, covers: [InnerShownCover], sleeve: Bool, middle: Int) -> some View {
        let m = layout.measures, k = CGFloat(layout.scale), albums = state.coverFlowAlbums
        let pixels = CGFloat(m.side) * k * displayScale
        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                ForEach(covers) { c in
                    let id = albums[c.index].id
                    let image = CoverSize.album(id, small: state.albumCovers, large: state.albumLargeCovers, pixels: pixels, in: artwork)
                        ?? CoverSize.soft(id, small: state.albumCovers, large: state.albumLargeCovers, pixels: pixels,
                                          drawn: nil, in: artwork)
                    InnerCover(image: image, pose: c.pose, side: CGFloat(m.side))
                        .position(x: CGFloat(m.center + c.pose.x), y: CGFloat(m.top + m.side / 2))
                }
            }
            .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
            .innerFade(layout, fadeMode)
            .innerOpenFade(sleeve ? openFade : nil, fold)
            InnerTitle(albums: albums, place: place, open: fold, measures: m)
            if sleeve, albums.indices.contains(middle) {
                let album = albums[middle], page = CGFloat(m.pageSide) * k * displayScale
                InnerSleeve(state: state, album: album, fold: fold, measures: m,
                            // Codex on #1211: the strip's small copy stands in here too.
                            cover: CoverSize.album(album.id, small: state.albumCovers, large: state.albumLargeCovers,
                                                   pixels: page, in: artwork)
                                ?? CoverSize.soft(album.id, small: state.albumCovers, large: state.albumLargeCovers,
                                                  pixels: page, drawn: nil, in: artwork),
                            tint: tints[album.id] ?? cache.tints[album.id], scrolls: scrolls, input: input)
            }
        }
        .frame(width: CGFloat(m.width), height: CGFloat(m.height), alignment: .topLeading)
    }
}

extension View {
    /// A phone on its side: the strip fades out at both sides of the shown width, as
    /// `InnerLayout.fade(atX:)` (clear at the edge up to `clear`, full from `full`). The Duo: none.
    ///
    /// The strip fades as one finished picture (Designer 2's MATCH on 7811148): `compositingGroup`
    /// flattens the covers and their shadows first, so no cover shows through the one in front.
    /// Without it the mask reached each turned cover by itself. One offscreen pass of the strip
    /// per frame, on a phone on its side only.
    @ViewBuilder func innerFade(_ layout: InnerLayout, _ mode: InnerFadeMode = .asOne) -> some View {
        if mode == .asOne, layout.measures.fade != nil {
            compositingGroup().innerFadeMask(layout)
        } else if mode == .eachLayer {
            innerFadeMask(layout)
        } else {
            self
        }
    }

    @ViewBuilder private func innerFadeMask(_ layout: InnerLayout) -> some View {
        if let f = layout.measures.fade {
            let m = layout.measures, w = CGFloat(layout.shownWidth)
            mask {
                LinearGradient(stops: [.init(color: .clear, location: f.clear), .init(color: .black, location: f.full),
                                       .init(color: .black, location: 1 - f.full), .init(color: .clear, location: 1 - f.clear)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: w, height: CGFloat(m.height))
                    .position(x: CGFloat(m.center), y: CGFloat(m.height) / 2)
            }
        } else {
            self
        }
    }
}

/// How the strip's side fade is drawn. `asOne` in the app; the others for tests only.
enum InnerFadeMode {
    /// The finished strip, flattened, then faded.
    case asOne
    /// The mask on the strip with no flattening (7811148: covers showed through).
    case eachLayer
    /// No fade.
    case none
}

/// How the side covers fade out as the album opens. `asOne` in the app; the others for tests only.
enum InnerOpenFade {
    /// The side covers, flattened, then faded.
    case asOne
    /// Each cover faded by itself (2f7dcbb: covers showed through each other half way open).
    case eachCover
    /// Not faded.
    case none
    /// Gone: the background and the sleeve only.
    case hidden

    /// The side covers keep full opacity themselves (the strip's opacity fades them).
    var flat: Bool { self != .eachCover }

    /// The strip's opacity at `fold`.
    func strip(_ fold: Double) -> Double {
        switch self {
        case .asOne: InnerStripPose.sideOpacity(open: fold)
        case .eachCover, .none: 1
        case .hidden: 0
        }
    }
}

extension View {
    /// The side covers fade as one picture while the album opens (`mode` nil: closed). One
    /// offscreen pass of the strip, only while the album opens, closes or is open.
    @ViewBuilder func innerOpenFade(_ mode: InnerOpenFade?, _ fold: Double) -> some View {
        if let mode, mode != .eachCover {
            compositingGroup().opacity(mode.strip(fold))
        } else {
            self
        }
    }
}

/// A cover the strip draws, with its place in the album list as its identity.
struct InnerShownCover: Identifiable {
    let index: Int
    let pose: InnerStripPose.Cover
    var id: Int { index }
}

/// One cover of the strip, as the mock's `.cv`: radius 12, a shadow, black over it (`dark`),
/// the shade where the cover in front lies over it, a faint light edge, turned in 3D.
struct InnerCover: View {
    let image: CGImage?
    let pose: InnerStripPose.Cover
    let side: CGFloat
    /// With no picture: the empty cover's note and passing light (part 9's states).
    var empty = InnerEmptyCover.Look()
    static let radius: CGFloat = 12

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .circular)
        let matrix = Self.matrix(pose, side: side)
        ZStack {
            // The shadow is its own picture with room for its blur, turned with the cover. A live
            // `.shadow` did not show under turned covers on the full screen (CI on 9e66712); the
            // cause is not known.
            if let shadow = InnerCoverShadow.image(side: side) {
                let room = side + 2 * InnerCoverShadow.pad
                Image(decorative: shadow, scale: 1).resizable()
                    .frame(width: room, height: room)
                    .projectionEffect(ProjectionTransform(Self.matrix(pose, side: room)))
            }
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1).resizable().interpolation(.high).scaledToFill()
                } else {
                    InnerEmptyCover(side: side, look: empty)
                }
                Color.black.opacity(pose.dark)
                // The mock's gradient runs from the edge away from the cover in front; `shadeSide` -1 mirrors it.
                LinearGradient(stops: [.init(color: .clear, location: 0.04), .init(color: .black.opacity(0.16), location: 0.20),
                                       .init(color: .black.opacity(0.62), location: 0.42)],
                               startPoint: .trailing, endPoint: .leading)
                    .scaleEffect(x: pose.shadeSide, y: 1)
                    .opacity(pose.shade)
                shape.strokeBorder(Color.white.opacity(0.13), lineWidth: 0.75).opacity(pose.edge)
            }
            .frame(width: side, height: side)
            .clipShape(shape)
            .projectionEffect(ProjectionTransform(matrix))
        }
        .frame(width: side, height: side)
        .opacity(pose.opacity)
    }

    /// The mock's `perspective(1400px) translate3d(0, 0, -back) rotateY(angle)` about the cover's center.
    static func matrix(_ pose: InnerStripPose.Cover, side: CGFloat) -> CATransform3D {
        let c = side / 2
        var eye = CATransform3DIdentity
        eye.m34 = -1 / CGFloat(InnerStripPose.perspective)
        var t = CATransform3DMakeTranslation(-c, -c, 0)
        t = CATransform3DConcat(t, CATransform3DMakeRotation(CGFloat(pose.angle * .pi / 180), 0, 1, 0))
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(0, 0, -CGFloat(pose.back)))
        t = CATransform3DConcat(t, eye)
        return CATransform3DConcat(t, CATransform3DMakeTranslation(c, c, 0))
    }
}

/// The mock's cover shadow (`box-shadow: 0 22px 50px rgba(0,0,0,.42)`) as one picture per cover
/// size, made once and kept in memory: the cover's rounded square, 22 down, blurred 50, black 42 %,
/// in a square `pad` larger on each side. Every cover draws it under itself, turned as the cover is,
/// so the shadow costs one more flat picture per cover and no blur per frame.
@MainActor enum InnerCoverShadow {
    /// Room for the blur (50: about two thirds falls inside 50) and the 22 down.
    static let pad: CGFloat = 100
    private static var made: [String: CGImage] = [:]
    private static var order: [String] = []
    /// Pictures kept: one window draws two sizes (the cover and the open song page, Skins 2), and a
    /// resized window (iPad) makes new ones, so the oldest goes (about 1.1 MB each). Two per window.
    static let kept = 2 * 2

    static func image(side: CGFloat) -> CGImage? { image(width: side, height: side, radius: InnerCover.radius) }

    /// The shadow of a `width` x `height` rounded rectangle, in a picture `pad` larger on each side:
    /// `down` lower, blurred `blur`, black at `alpha` (the covers' 22, 50, 42 % unless given).
    static func image(width: CGFloat, height: CGFloat, radius: CGFloat = 14,
                      down: CGFloat = 22, blur: CGFloat = 50, alpha: CGFloat = 0.42) -> CGImage? {
        let key = "\(width)x\(height)x\(radius)x\(down)x\(blur)x\(alpha)"
        if let image = made[key] { return image }
        let wide = Int((width + 2 * pad).rounded()), high = Int((height + 2 * pad).rounded())
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // The shape is drawn far to the left; its shadow, moved back by the same, lands in place.
        // Core Graphics has y up, so `down` lower is y - down.
        let away = CGFloat(wide) * 2
        c.setShadow(offset: CGSize(width: away, height: 0), blur: blur, color: CGColor(gray: 0, alpha: alpha))
        let shape = CGRect(x: pad - away, y: pad - down, width: width, height: height)
        c.addPath(CGPath(roundedRect: shape, cornerWidth: radius, cornerHeight: radius, transform: nil))
        c.setFillColor(CGColor(gray: 0, alpha: 1))
        c.fillPath()
        let image = c.makeImage()
        made[key] = image
        order.append(key)
        while order.count > kept { made[order.removeFirst()] = nil }
        return image
    }

    /// CLA-402: a CSS `box-shadow: 0 <down>px <blur>px rgba(0,0,0,<alpha>)` of a `width` x `height`
    /// square, worked out as CSS defines it: the shape blurred by a Gaussian of sigma `blur` / 2.
    /// The states' cover drew `image(...)` (Core Graphics' blur) lighter than the mock: 47 beside the
    /// cover where the mock has 38, 31 below it where the mock has 24 (saved pictures, sRGB 0-255).
    /// The corners (radius 12 against a sigma of 30) are left square: under 1 % apart.
    static func css(width: CGFloat, height: CGFloat, down: CGFloat, blur: CGFloat, alpha: CGFloat) -> CGImage? {
        let key = "css\(width)x\(height)x\(down)x\(blur)x\(alpha)"
        if let image = made[key] { return image }
        let wide = Int((width + 2 * pad).rounded()), high = Int((height + 2 * pad).rounded())
        var bytes = [UInt8](repeating: 0, count: wide * high * 4)
        for y in 0..<high {
            let v = cssCover(Double(y) + 0.5, from: Double(pad + down), to: Double(pad + down + height), blur: Double(blur))
            for x in 0..<wide {
                let u = cssCover(Double(x) + 0.5, from: Double(pad), to: Double(pad + width), blur: Double(blur))
                bytes[(y * wide + x) * 4 + 3] = UInt8((Double(alpha) * u * v * 255).rounded())
            }
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: wide, height: high, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: wide * 4,
                                  space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        made[key] = image
        order.append(key)
        while order.count > kept { made[order.removeFirst()] = nil }
        return image
    }

    /// The share of a Gaussian (sigma `blur` / 2) around `at` that falls between `from` and `to`.
    nonisolated static func cssCover(_ at: Double, from: Double, to: Double, blur: Double) -> Double {
        let k = 1 / (blur / 2 * 2.0.squareRoot())
        return 0.5 * (erf((to - at) * k) - erf((from - at) * k))
    }
}

/// The spec's empty cover: light from the top center (#5d6976, #434d58 at 48 %, #323a43) and a
/// white note, 31 % of the side, at 62 %; the note is one outline (`Icon.note`, #1244).
struct InnerEmptyCover: View {
    let side: CGFloat
    var look = Look()

    /// Part 9: the states' empty places have no note (no albums, can't reach); loading's pass a light.
    struct Look: Equatable {
        var note = true
        /// The passing light's place (`InnerStates.light`), nil: none.
        var light: Double?
    }

    var body: some View {
        RadialGradient(stops: [.init(color: Color(hex: 0x5d6976), location: 0), .init(color: Color(hex: 0x434d58), location: 0.48),
                               .init(color: Color(hex: 0x323a43), location: 1)],
                       center: .top, startRadius: 0, endRadius: side * 1.1)
            .overlay {
                if look.note {
                    IconView(.note, width: side * 0.31, height: side * 0.31).foregroundStyle(Color.white.opacity(0.62))
                }
            }
            .overlay(alignment: .topLeading) {
                if let light = look.light { InnerPassingLight(side: side, light: light) }
            }
    }
}

/// The title and artist under the middle cover. They fade out half way to the next cover and
/// slide with the strip (`InnerStripPose.title`). A playlist's second line is "Playlist" (Jason's
/// card answer, 02:31 JST 12-23).
struct InnerTitle: View {
    let albums: [Album]
    let place: Double
    var open = 0.0
    let measures: InnerMeasures
    /// The text's left and right margins in design points: 120 in both mocks (Duo and sideways).
    static let inset: CGFloat = 120

    var body: some View {
        if let t = InnerStripPose.title(place: place, count: albums.count, open: open) {
            let album = albums[t.album], m = measures
            // No "…" (#1252): centered when it fits; wider than its room, it starts at the left
            // and its last 22 points fade out. The fade moves with the text in a swipe.
            VStack(spacing: 0) {
                FadeLine(Text(album.name).font(.system(size: CGFloat(m.titleSize), weight: .bold)).tracking(-0.3))
                    .foregroundStyle(Color.white)
                    .frame(height: CGFloat(m.titleLine))
                FadeLine(Text(Labels.coverFlowLine(album)).font(.system(size: CGFloat(m.artistSize), weight: .medium)))
                    .foregroundStyle(Color.white.opacity(0.66))
                    .frame(height: CGFloat(m.artistLine))
                    .padding(.top, CGFloat(m.subtitleGap))
            }
            .frame(width: CGFloat(m.width) - 2 * Self.inset)
            .offset(x: Self.inset + CGFloat(t.x), y: CGFloat(m.top + m.side + m.titleGap))
            .opacity(t.opacity)
            .accessibilityElement(children: .combine)
        }
    }
}

extension EnvironmentValues {
    /// #1248 (log only): the album strip's drag line at each lift (`InnerDragLog`), numbers only.
    @Entry public var innerDragLog: (@MainActor @Sendable (String) -> Void)? = nil
}
