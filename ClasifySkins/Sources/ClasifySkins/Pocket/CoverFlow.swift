import ClasifyCore
import QuartzCore
import SwiftUI

/// Cover Flow (Round 9, card AE): the albums of Liked Songs as covers in a row. The album in
/// the middle faces you. The others turn 61° toward it, stacked on each side. The names of the
/// middle album show under the covers. The covers glide when the selection moves (card AE
/// change 91), and a fast spin shows the big letter (card AG). The points are the mockup's,
/// from the top left of the 300 x 206 area under the title bar.
struct PocketCoverFlow: View {
    let state: AppState
    var input: @MainActor (Action) -> Void = { _ in }
    /// False from a screen move until the cover flight's 0.4 s end (`PocketScreen.landedSeq`).
    var landed = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.artwork) private var artwork
    /// CLA-202: the covers' pixels pick the default or the large cover (`CoverSize.album`).
    @Environment(\.pocketMeasures) private var m
    @Environment(\.displayScale) private var displayScale
    /// Snapshots only: the arrival's age (`LoadClock`), for the top screen's load alone.
    @Environment(\.loadEndAge) private var loadEndAge
    /// The song panel that showed last, so it can turn back into the cover after MENU.
    @State private var lastPanel: AlbumPanel.Shown?
    /// CLA-308 part 2: the letter strip and its hand-overs (`LetterGlide`), and a count that
    /// draws the view again when they start or end, so the timeline runs or pauses.
    @State private var ownLetters = LetterGlide()
    @State private var letterBeat = 0
    /// Tests only: a letter strip driven step by step, and the clock it reads (the film).
    @Environment(\.letterGlide) private var givenLetters
    @Environment(\.flowNow) private var flowNow
    @Environment(\.flowClock) private var flowClock  // CLA-370, tests only
    private var letters: LetterGlide { givenLetters ?? ownLetters }
    private var now: Double { flowNow?() ?? CACurrentMediaTime() }

    var body: some View {
        let _ = letterBeat  // CLA-308 part 2: a letter strip start or end draws the view again
        let albums = state.coverFlowAlbums  // CLA-220: with the playlists too
        let frame = state.stack.last { $0.screen == .coverFlow } ?? state.top
        let panel = AlbumPanel.Shown(state)
        // Card AH: on a song, the covers and the panel go at once and the cover flies to Now
        // Playing. On MENU they come back when it lands on the panel's place, 0.4 s later.
        let flying = state.nowOverPanel
        // On MENU the cover flies back, and the covers and the panel show when it lands. A timer
        // ends the flight, not a delayed animation: a zero-length animation can skip its delay
        // and show them at once (CLA-64). The flight keeps the move's own curve.
        let back = state.navMove == .fly && !state.navForward && !landed && !reduceMotion
        // Card CI 397 A (CLA-173): Play on the covers flies the middle cover itself to Now
        // Playing, with no turn, and MENU flies it back to the middle of the strip.
        let leaping = state.nowOverCovers
        let leapingBack = back && state.top.screen == .coverFlow
        let flyingBack = back && !leapingBack
        let inFlight = flying || flyingBack
        let covers = state.albumCovers, largeCovers = state.albumLargeCovers
        let middle = albums.indices.contains(frame.sel) ? albums[frame.sel].id : nil
        // CLA-306: while a finger drags the strip or a flick coasts, the strip shows where the
        // store says (`flowShownPos`), frame by frame, with no glide; at the lift it glides on.
        // CLA-370: the same while the thumb's follow draws it (`wheelShownPos`), and during its
        // lift's glide, which keeps the strip's speed (closed form).
        let resting = state.flowGesture == nil && state.wheelFollow == nil
        let glide = reduceMotion || !resting ? nil : CoverFlowStrip.glide
        // CLA-370: frames while the follow's spring moves; none while the thumb holds it still.
        let followMoves = state.wheelFollow.map { !$0.still } ?? false
        ZStack(alignment: .topLeading) {
            CoverFlowTurn(turn: panel == nil ? 0 : 1, panel: panel ?? lastPanel, state: state) { spread in
                // Fast steps retarget the glide, so the covers stream and then ease to a stop.
                // CLA-247: it glides when the middle cover changes, not on every change of its
                // place: when the playlist list comes in under an open Cover Flow, the same
                // cover stays in the middle at a new place, and the strip moves there at once.
                // CLA-306: a lift glides from the finger's place.
                let strip = { (part: CoverFlowStrip.Part) in
                    TimelineView(.animation(paused: !state.flowCoasting && !followMoves && !letters.running(now: now))) { time in
                        let at = self.now
                        // CLA-308 part 2: during a hand-over from the letter strip the real strip
                        // takes its place from the glide's closed form, with no SwiftUI glide.
                        let handOver = letters.realPos(now: at)
                        let lettered = letters.letterStrip(now: at)
                        let front = lettered != nil && spread == 0 && !leaping && !leapingBack  // never under the panel or a flight
                        // Designer 2 on #986: the name lines once, from the letter strip while it
                        // comes and shows, with no cross-fade; from the real strip as it fades out.
                        let lettersNames = front && letters.namesFromLetters
                        ZStack(alignment: .topLeading) {
                            CoverFlowStrip(albums: albums, covers: covers, largeCovers: largeCovers,
                                           pos: handOver ?? state.flowShownPos(at: time.date.timeIntervalSinceReferenceDate)
                                               ?? state.wheelShownPos(at: flowClock?() ?? time.date.timeIntervalSinceReferenceDate).map { $0 + letters.followOffset(now: at) }
                                               ?? Double(frame.sel),
                                           spread: spread, hidesMiddle: spread > 0 || leapingBack, hidesMiddleCover: leaping, part: part,
                                           restsAt: resting ? Double(frame.sel) : nil, softCovers: state.features.coverFlowTiny, drawn: letters.drawn,
                                           namesHidden: lettersNames)
                                .transaction { if handOver != nil { $0.animation = nil } }
                                .animation(nil) { $0.opacity(letters.realHidden(now: at) ? 0 : 1) }
                            if let lettered, front {
                                if part != .names {
                                    CoverFlowStrip(albums: letters.albums(in: albums), covers: covers, largeCovers: largeCovers,
                                                   pos: lettered.pos, part: .covers, softCovers: state.features.coverFlowTiny, swapFades: !reduceMotion)
                                        .environment(\.coverFlowGlide, nil)  // the glide log counts the real strip only
                                        .opacity(lettered.opacity)
                                        .transaction { $0.animation = nil }
                                }
                                if part != .covers && lettersNames {
                                    CoverFlowStrip(albums: letters.albums(in: albums), covers: covers, largeCovers: largeCovers,
                                                   pos: lettered.pos, part: .names)
                                        .environment(\.coverFlowGlide, nil)
                                        .transaction { $0.animation = nil }
                                }
                            }
                        }
                    }
                    .animation(glide, value: middle)
                    .animation(glide, value: resting)
                }
                // CLA-337: on the iPhone, empty covers and a sweep while the albums load. The
                // switch is fixed per platform, so the Mac keeps one strip as before.
                if state.features.loadingShapes {
                    // CLA-343: a new strip when the load ends, already on its album (no glide there).
                    let key = Self.stripKey(frame, in: state)
                    LoadClock(loading: Self.drawsEmptyCovers(frame, in: state), length: LoadArrival.coverTime) { phase, now in
                        // One structure in every phase, so the strip keeps its identity (and a glide
                        // in flight) when the arrival ends. The real covers come in under the empty
                        // ones (none while loading). The sweep lies on the covers and the floor,
                        // under the names and the name shapes (CLA-349).
                        let shown = phase.loading ? 0 : LoadArrival.covers(since: phase.age)
                        ZStack(alignment: .topLeading) {
                            ZStack(alignment: .topLeading) {
                                strip(.covers).id(key).opacity(phase.loading ? 0 : 1)
                                if phase != .over {
                                    // One flattened layer, so empty covers behind others do not show through.
                                    EmptyCoverStrip().compositingGroup().opacity(1 - shown)
                                }
                            }
                            .overlay {
                                if phase != .over && !reduceMotion {
                                    LoadingSweep(phase: LoadArrival.phase(at: now))
                                        .opacity(LoadArrival.sweep(loading: phase.loading, since: phase.age))
                                }
                            }
                            strip(.names).id(key).opacity(phase.loading ? 0 : 1)
                            if phase.loading {
                                EmptyCoverStrip.words
                            }
                        }
                    }
                    // A snapshot's arrival is the top screen's: under the song panel, Cover Flow is read.
                    .environment(\.loadEndAge, state.top.screen == .coverFlow ? loadEndAge : nil)
                } else {
                    strip(.all)
                }
            }
            .animation(nil) { $0.opacity(inFlight ? 0 : 1) }
            // The strip fades out in the flight's first 0.25 s, and back in during its last 0.25 s.
            .animation(reduceMotion ? nil : .linear(duration: 0.25).delay(leaping ? 0 : Self.leapTime - 0.25)) {
                $0.opacity(leaping ? 0 : 1)
            }
            .accessibilityHidden(flying || leaping)
            if albums.indices.contains(frame.sel) {
                let album = albums[frame.sel].id
                let image = CoverSize.album(album, small: covers, large: largeCovers,
                                            pixels: m.coverPixels(m.flowPixelSide, displayScale: displayScale), in: artwork)
                CoverLeap(leap: leaping ? 1 : 0, image: image)
                    // Until it lands: then Now Playing's own cover and reflection take its place,
                    // and two reflections over each other would be darker.
                    .animation(nil) { $0.opacity((leaping && !landed && !reduceMotion) || leapingBack ? 1 : 0) }
                    .accessibilityHidden(true)
            }
            if let shown = panel ?? lastPanel {
                CoverFly(fly: flying ? 1 : 0, panel: shown, state: state)
                    // Only while it flies: before, the panel shows; after, Now Playing's own cover.
                    // CLA-257: hidden while a cover tap waits for its fly back, as it came with no
                    // flight: its edge would show through the edge of Now Playing's cover. MENU
                    // clears the tap and shows it at once, at its place, for the flight back.
                    .animation(nil) { $0.opacity(flyingBack || (flying && state.coverTapToken == nil) ? 1 : 0) }
                    .accessibilityHidden(true)
            }
            if flying || leaping || back {
                // Now Playing's text and time bar fade in over 0.1 s when the cover lands, and go
                // at once on MENU, leaving the cover. From the covers they fade in during the
                // flight's last 0.3 s (card CI).
                let fade: Animation = flying ? .linear(duration: 0.1).delay(Self.flyTime) : .linear(duration: 0.3).delay(Self.leapTime - 0.3)
                let fades: AnyTransition = reduceMotion ? .identity : .asymmetric(insertion: .opacity.animation(fade), removal: .identity)
                // Its own cover shows when the flying cover lands on it, not as the text fades in.
                // CLA-328: from the covers, that cover is a layer of its own outside the fade, so it
                // shows at full strength at the landing even when the fade, which starts with the
                // move's first drawn frame, is not over yet. MENU keeps the same layers (`leapingBack`).
                ForEach(Self.nowLayers(leaping: leaping || leapingBack), id: \.self) { part in
                    PocketNowPlaying(state: state, input: input, hidesCover: (leaping && !landed && !reduceMotion) || back, part: part)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)  // placed as on its own screen
                        // #805: on MENU it stays, hidden at once, until the flight back lands. Removed
                        // in the move's animated change, SwiftUI kept it, cover and all, at full
                        // strength until that change's animations ended, and then it went in one frame.
                        .animation(nil) { $0.opacity(back ? 0 : 1) }
                        .accessibilityHidden(back)
                        .transition(Self.nowLayerFades(part, leaping: leaping) ? fades : .identity)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            // CLA-308 part 2: the letter of the letter strip's drawn middle cover (spec).
            TimelineView(.animation(paused: !letters.running(now: now))) { _ in
                LetterBox(letter: state.coverFlowLetter.map { shown in
                    letters.middle(now: now, in: albums).map { Album.letter($0.name) } ?? shown
                })
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // #814: the strip draws side covers past the screen's right edge. At rest the screen's
        // own clip hides them, but in a slide to or from another screen they showed over it.
        .clipped()
        .modifier(FlowFinger(state: state, input: input, on: fingerOn, letterStrip: {
            // Codex on #986: the letter strip as it shows at the finger down, so a tap on one of
            // its covers picks that album (the finger down ends the strip right after).
            let at = now
            guard letters.leftAt == nil, let shown = letters.letterStrip(now: at) else { return nil }
            return (letters.slots, shown.pos)
        }))  // CLA-306
        .onChange(of: panel, initial: true) { _, new in if let new { lastPanel = new } }
        .onChange(of: state.coverFlowLetterStrip) { _, strip in letterChanged(strip) }
        // CLA-370: the thumb turns during a hand-over from the letter strip: the strip follows the
        // thumb from its place and speed (the hand-over's rest becomes an offset that fades out).
        .onChange(of: state.wheelFollow?.place) { _, _ in
            guard letters.realPos(now: now) != nil, state.letterUntil == 0, let follow = state.wheelFollow else { return }
            let wall = flowClock?() ?? Date().timeIntervalSinceReferenceDate
            letters.follow(from: follow.spring.pos(at: wall), speed: follow.spring.speed(at: wall), now: now)
            letterBeat += 1
        }
        // Codex on #986: a finger during a hand-over: the real strip follows the finger at once.
        // Codex on #986: a wheel step or Next/Previous during a hand-over: the hand-over glides
        // on to the new album with its place and speed, as the built glide does.
        .onChange(of: frame.sel) { _, sel in
            guard letters.realPos(now: now) != nil else { return }
            letters.moved(to: sel, now: now)
            letterBeat += 1
        }
        .onChange(of: state.flowGesture != nil) { _, finger in
            guard finger, letters.realPos(now: now) != nil else { return }
            letters.fingerDown()
            letterBeat += 1
        }
        // Codex on #986: Select, Play, MENU and leaving cut the letter strip also while it fades
        // out or hands over (the store's strip is nil then, so the change above does not come).
        .onChange(of: state.top.screen != .coverFlow || state.nowOverCovers) { _, away in
            guard away, letters.running(now: now) else { return }
            letters.end(.cut, sel: frame.sel, now: now)
            letterBeat += 1
        }
        // CLA-257: a tap on Now Playing's cover put this view under Now Playing, with the cover
        // on Now Playing's place. Now that the view is there, MENU flies it back into the panel.
        .onChange(of: state.coverTapToken, initial: true) { _, token in
            if let token, state.nowOverPanel { input(.nowCoverFly(token: token)) }
        }
    }

    /// CLA-337: Cover Flow draws empty covers in place of "Loading…": on the iPhone, while its
    /// albums load (also while it holds for the playlist list, CLA-247).
    /// CLA-308 part 2: the letter strip came, moved or ended (`LetterGlide`). Select, Play, MENU
    /// and leaving cut it; a finger drag fades it over the real strip; a time-out hands its place
    /// and speed to the real strip and fades it. Reduce Motion: cuts.
    private func letterChanged(_ strip: CoverFlowLetters.Strip?) {
        letters.changed(to: strip, in: state, now: now, reduceMotion: reduceMotion)
        if strip == nil {
            // Draw again once the fade and the hand-over are over, so the timelines pause.
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                letterBeat += 1
            }
        }
        letterBeat += 1
    }

    /// CLA-343: the strip's identity. It changes when the load ends, so the strip is built new
    /// on its album then, with no glide from the loading frame's first album.
    static func stripKey(_ frame: Frame, in state: AppState) -> Bool {
        drawsEmptyCovers(frame, in: state)
    }

    static func drawsEmptyCovers(_ frame: Frame, in state: AppState) -> Bool {
        state.features.loadingShapes && frame.screen == .coverFlow && frame.loading && !frame.error
    }

    /// CLA-306: the strip takes a finger: the phone, on Cover Flow itself (not its song panel),
    /// once the doors or the cover's flight have landed.
    private var fingerOn: Bool {
        state.features.coverFlowSwipe && state.top.screen == .coverFlow && landed && !state.nowOverCovers
    }

    /// CLA-328: Now Playing under a flight. From the song panel it is one layer that fades in as
    /// the cover lands; from the covers, its cover and the rest are two layers.
    static func nowLayers(leaping: Bool) -> [PocketNowPlaying.Part] { leaping ? [.cover, .extras] : [.all] }

    /// CLA-328: whether a layer of `nowLayers` fades in. From the covers the cover does not: it is
    /// hidden until the landing (`hidesCover`) and then shows at full strength at once.
    static func nowLayerFades(_ part: PocketNowPlaying.Part, leaping: Bool) -> Bool { !(leaping && part == .cover) }

    /// The cover's flight between the song panel and Now Playing: 0.4 s, ease-in-out (card AH).
    static let flyTime = 0.4
    static let flyAnimation = Animation.easeInOut(duration: flyTime)
    /// The middle cover's flight from the covers to Now Playing and back: 0.45 s, easing out (card CI).
    static let leapTime = 0.45
    static let leapAnimation = Animation.timingCurve(0.3, 0, 0.2, 1, duration: leapTime)
}

/// Card CI 397 A: the middle cover on its flight from the covers to Now Playing's cover. At 0 it
/// is the strip's 120 point middle cover at (90, 22); at 1 it is Now Playing's 126.6 point
/// tilted cover at (9, 14.6). It does not turn over.
struct CoverLeap: View, Animatable {
    var leap: Double
    let image: CGImage?
    /// CLA-202: the strip's and Now Playing's covers (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m

    // `Animatable` is nonisolated while `View` is on the main actor. `leap` is a plain Double
    // in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { leap }
        set { leap = newValue }
    }

    /// The reflection's height before `LeapEffect` scales it: the strip's (`flowReflectionRatio`
    /// of the side, #828) at 0, Now Playing's `nowReflection` at 1 (scaled from its cover). Its
    /// fade goes from the strip's (`flowReflectionFade`) to Now Playing's (`nowReflectionFade`,
    /// CLA-228), stop by stop, so the landing matches Now Playing's reflection; the strip's thin
    /// border fades out.
    static func reflection(_ leap: Double, m: PocketMeasures = PocketMeasures()) -> (height: CGFloat, fade: [FadeStop], border: Double) {
        let f = min(max(leap, 0), 1)
        let side = m.flowSide
        let end = m.nowReflection * side / m.nowCoverSide
        let start = side * m.flowReflectionRatio
        // The strip's own fade at each of Now Playing's stops (the Mac: 0.35 at the top, 0 at the end).
        let fade = m.nowReflectionFade.map { stop in
            let strip = FadeStop.opacity(of: m.flowReflectionFade, at: stop.location)
            return FadeStop(strip + (stop.opacity - strip) * f, at: stop.location)
        }
        return (start + (end - start) * f, fade, 0.12 * (1 - f))
    }

    var body: some View {
        // Card CI fix (Jason 21:45 JST 11-23): the cover carries its reflection the whole way, so
        // the reflection does not go at the start and come back at the end.
        let art = CoverArt(image: image, notesSize: 51)
        let side = m.flowSide
        let r = Self.reflection(leap, m: m)
        VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped()
                .overlay { Rectangle().strokeBorder(.black.opacity(r.border), lineWidth: 0.5) }
            art.reflection(side: side, height: r.height, fade: r.fade)
        }
        .frame(width: side, height: side + r.height, alignment: .top)
        .modifier(LeapEffect(leap: leap, m: m))
    }
}

/// The mockup's `translate(x, y) matrix3d(tilt) scale(s)` about the cover's top left, each part
/// going straight from the strip's middle cover to Now Playing's cover (`Tilt`).
struct LeapEffect: GeometryEffect {
    let leap: Double
    /// CLA-202: on the Mac, the 126.6 point cover over the 120 point middle cover at (90, 22).
    var m = PocketMeasures()

    func effectValue(size: CGSize) -> ProjectionTransform {
        let f = CGFloat(min(max(leap, 0), 1))
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * f }
        let scale = lerp(1, m.nowCoverSide / m.flowSide)
        var tilt = ProjectionTransform()  // `Tilt`, from none to all of it
        tilt.m11 = lerp(1, 1.164835)
        tilt.m12 = lerp(0, 0.082418)
        tilt.m13 = lerp(0, m.nowTilt)
        let middle = Pocket.screenWidth / 2 - m.flowSide / 2  // the middle cover's left edge
        return ProjectionTransform(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(tilt)
            .concatenating(ProjectionTransform(CGAffineTransform(
                translationX: lerp(middle, m.nowCoverLeft), y: lerp(m.flowTop, m.nowCoverTop))))
    }
}

/// The covers at `pos`, which moves smoothly between two albums while they glide.
struct CoverFlowStrip: View, Animatable {
    let albums: [Album]
    /// The cover ID of each album, by album ID.
    let covers: [String: String]
    /// CLA-202: the large cover ID of each album that has one (`AppState.albumLargeCovers`).
    var largeCovers: [String: String] = [:]
    var pos: Double
    /// How far the side covers have moved out for the song panel, 0 to 1 (card AF): `PocketMeasures.flowSpread` (44 on the Mac, 46.8 on the phone, CLA-327).
    var spread = 0.0
    /// The song panel shows: the middle cover and the names hide (card AF).
    var hidesMiddle = false
    /// The middle cover itself flies to Now Playing (card CI): only it hides, at once, and the
    /// names fade with the strip.
    var hidesMiddleCover = false
    /// CLA-337: which part draws: all (the default), the covers alone, or the names alone (the
    /// iPhone's loading look puts its sweep between the two).
    var part = Part.all
    enum Part { case all, covers, names }
    /// CLA-308 (log only): the place the glide ends at, nil while a finger drags or a flick
    /// coasts. The glide measure ends a glide when the strip reaches it.
    var restsAt: Double?
    /// CLA-308 part 1: the covers' small copies (`Features.coverFlowTiny`, the phone).
    var softCovers = false
    /// CLA-308 part 2: where the strip notes its drawn place each frame (the real strip), so the
    /// letter strip starts from it (`LetterGlide`).
    var drawn: DrawnPlace?
    /// CLA-308 part 2 (Designer 2 on #986): the names are drawn by the letter strip in front.
    var namesHidden = false
    /// CLA-308 part 2: a cover whose album changes at its place fades over 0.15 s to the new one
    /// (the letter strip's start album swap). Off: the built strip, unchanged.
    var swapFades = false
    /// Tests only: the clock the drawn place is noted on (the film's frames).
    @Environment(\.flowNow) private var flowNow
    @Environment(\.artwork) private var artwork
    /// The doors move hides the names until they fade in (card AE, change 82).
    @Environment(\.doorsStage) private var doors
    /// CLA-202: the covers' sizes and places (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m
    @Environment(\.displayScale) private var displayScale
    /// CLA-363: the clear points above and below each cover's flat layer (`FlatLayer`), so a
    /// turned side cover's top and bottom edges are smooth. 0 only in tests (the old drawing).
    var edgeBorder = FlatTilt.border
    /// CLA-308 (log only): the iPhone's glide frame-time measure. Nil on the Mac and in the tests.
    @Environment(\.coverFlowGlide) private var glideProbe

    // `Animatable` is nonisolated while `View` is on the main actor. `pos` is a plain Double
    // in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { pos }
        set { pos = newValue }
    }

    /// About 0.3 s, slowing down at the end. A new step keeps the speed it has.
    static let glide = Animation.spring(response: 0.3, dampingFraction: 1)
    /// The middle cover's side and its top on the Mac (`PocketMeasures.flowSide`, `flowTop`).
    static let side: CGFloat = PocketMeasures().flowSide, top: CGFloat = PocketMeasures().flowTop
    /// The most covers that show on each side. `ArtworkLoader.wantedCovers` keeps one more on
    /// each side (7) in memory, the ones that fade in at the ends.
    static let perSide = 6
    /// CLA-202: the covers within this many places of the selected album may take the large
    /// cover (`CoverSize`), so the one that comes to the middle is already sharp. The others,
    /// turned and stacked, keep the default one, which saves memory and loads on a fast spin.
    static let largeNear = AppState.coverFlowLargeNear

    /// Where an album `d` places from the middle shows: its center's offset from the middle in
    /// points, its turn in degrees, its scale and its opacity. Within one place of the middle
    /// the cover turns and moves gradually, so half way two covers meet in a V. All covers are
    /// equally bright (card AE.1).
    struct Pose: Equatable {
        var x: Double, angle: Double, scale: Double, opacity: Double
    }

    /// The side covers move out by `spread` x `flowSpread` for the song panel (card AF, CLA-327).
    static func pose(_ d: Double, spread: Double = 0, measures: PocketMeasures = PocketMeasures()) -> Pose {
        let m = abs(d), sign: Double = d > 0 ? 1 : -1
        let first = measures.flowFirst, step = measures.flowStep
        // Card AE.1 (change 127): the first side cover 68 points out, then one every 27, turned
        // 61° and scaled to 0.63.
        let x = (m <= 1 ? sign * first * m : sign * (first + (m - 1) * step)) + (m > 0.001 ? sign * measures.flowSpread * spread : 0)
        let angle = -sign * 61 * min(m, 1)
        let scale = 1 - 0.37 * min(m, 1)
        return Pose(x: x, angle: angle, scale: scale, opacity: max(0, min(1, 7 - m)))
    }

    var body: some View {
        let shown = albums.isEmpty ? nil : albums[max(0, min(albums.count - 1, Int(pos.rounded())))]
        let pixels = m.coverPixels(m.flowPixelSide, displayScale: displayScale)
        let low = max(0, Int(pos.rounded(.down)) - Self.perSide - 1)
        let high = min(albums.count - 1, Int(pos.rounded(.up)) + Self.perSide + 1)
        let _ = recordFrame(covers: high - low + 1)
        let _ = drawn?.note(pos, at: flowNow?() ?? CACurrentMediaTime())
        ZStack(alignment: .topLeading) {
            if low <= high && part != .names {
                ForEach(low...high, id: \.self) { k in
                    let d = Double(k) - pos
                    let p = Self.pose(d, spread: spread, measures: m)
                    ZStack(alignment: .topLeading) {
                        // A side cover's outer edge (change 129). The middle cover shows none.
                        let side: Double = d > 0 ? 1 : -1
                        let near = abs(k - Int(pos.rounded())) <= Self.largeNear
                        let art = image(albums[k], large: near, pixels: pixels)
                        let soft = softCovers ? CoverSize.soft(albums[k].id, small: covers, large: largeCovers, pixels: pixels,
                                                               drawn: art, largeAsked: near, in: artwork) : nil  // CLA-308 part 1
                        edge(art, soft: soft, side: side)
                            .modifier(CoverEdge(side: side, angle: p.angle, scale: p.scale, length: m.flowSide, perspective: m.flowPerspective))
                            .opacity(abs(d) > 0.001 ? 1 : 0)
                        cover(art, soft: soft, turned: abs(d) > 0.001).modifier(TurnY(angle: p.angle, scale: p.scale, side: m.flowSide, perspective: m.flowPerspective))
                    }
                    .modifier(SwapFade(album: albums[k].id, on: swapFades))
                    // At once, not with the move's curve: the flying copy takes its place.
                    .animation(nil) { $0.opacity((hidesMiddle || hidesMiddleCover) && abs(d) < 0.5 ? 0 : p.opacity) }
                        .offset(x: Pocket.screenWidth / 2 + p.x - m.flowSide / 2, y: m.flowTop)
                        .zIndex(100 - abs(Double(k) - pos) * 10)
                }
            }
            // The names change when a cover passes the middle.
            if let shown, part != .covers {
                VStack(spacing: 0) {
                    name(shown.name, color: .black)
                    name(Labels.coverFlowLine(shown), color: Pocket.ink)  // CLA-220: "Playlist" for a playlist
                }
                .offset(y: m.flowTop + m.flowSide + 22 - 2)  // 22 under the covers; the mockup's 14 pt lines start 2 pt above the text
                .opacity(hidesMiddle || namesHidden ? 0 : doors.names)
                .zIndex(200)
            }
        }
        .frame(width: Pocket.screenWidth, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel(shown.map { "\($0.name), \(Labels.coverFlowLine($0))" } ?? "")
        .accessibilityHidden(part == .covers)
    }

    /// One line under the covers: bold 14, centered, 10 points in from each side.
    private func name(_ text: String, color: Color) -> some View {
        FadeLine(Text(text)).font(.helvetica(14, bold: true)).foregroundStyle(color)
            .frame(height: 17)
            .frame(width: Pocket.screenWidth - 20)
            .padding(.horizontal, 10)
    }

    /// A cover with its reflection, which turns with it: the cover, then right under it 30
    /// points of the cover turned over, from 35% to clear (card AE.1, change 124).
    /// CLA-363: a `turned` cover's layer has the clear border, so its slanted edges are smooth;
    /// the middle cover at rest has none, so it stays as built to the pixel (its edges are straight,
    /// and the flight to Now Playing starts from it).
    func cover(_ image: CGImage?, soft: CGImage? = nil, turned: Bool = true) -> some View {
        let art = CoverArt(image: image, notesSize: 51, under: soft, softLayer: softCovers)
        let side = m.flowSide
        return VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped()
                .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
            art.reflection(side: side, height: side * m.flowReflectionRatio, fade: m.flowReflectionFade)  // #828
        }
        .frame(width: side, height: side + side * m.flowReflectionRatio, alignment: .top)
        // #824: one layer for `TurnY`, so no seam shows between cover and reflection. CLA-363:
        // with a clear point above and below, so the turned edges are smooth.
        .modifier(FlatLayer(border: turned ? edgeBorder : 0))
    }

    /// A cover's 1 point thick edge on the `side` of it (1 right, -1 left): the art's outer
    /// column, from the same image stretched and clipped, 12% darker (card AE.1, change 129).
    func edge(_ image: CGImage?, soft: CGImage? = nil, side: Double) -> some View {
        CoverArt(image: image, notesSize: 51, under: soft, softLayer: softCovers)
            .frame(width: m.flowSide, height: m.flowSide)
            .frame(width: 1, height: m.flowSide, alignment: side > 0 ? .trailing : .leading)
            .clipped()
            .overlay { Color.black.opacity(0.12) }
    }

    /// CLA-308 (log only): a frame of the glide, when the strip is between two places; the
    /// glide ends when the strip reaches its place (`restsAt`), so a stall inside a glide stays in
    /// it. The names-only strip (the phone's loading look draws the strip twice) does not count.
    private func recordFrame(covers: Int) {
        guard let glideProbe, part != .names else { return }
        if let restsAt, abs(pos - restsAt) <= 0.0005 {
            glideProbe.rest()
        } else if abs(pos - pos.rounded()) > 0.0005 {
            glideProbe.frame(at: CACurrentMediaTime(), covers: covers)
        }
    }

    private func image(_ album: Album, large: Bool, pixels: CGFloat) -> CGImage? {
        CoverSize.album(album.id, small: covers, large: large ? largeCovers : [:], pixels: pixels, in: artwork)
    }
}

/// The mockup's `perspective(86px) rotateY(angle) scale(scale)` about the cover's center
/// (60, 60), which leaves the reflection under it turning with it. Card AE.1 (change 127)
/// makes the depth stronger: 86 points, from 360.
struct TurnY: GeometryEffect {
    var angle: Double, scale: Double
    /// CLA-202: the cover's side and the perspective's depth (`PocketMeasures`).
    var side: CGFloat = 120, perspective: CGFloat = 86

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(angle, scale) }
        set { (angle, scale) = (newValue.first, newValue.second) }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(Self.matrix(angle: angle, scale: scale, side: side, perspective: perspective))
    }

    static func matrix(angle: Double, scale: Double, side: CGFloat = 120, perspective depth: CGFloat = 86) -> CATransform3D {
        let c = side / 2  // the cover's center
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / depth
        var t = CATransform3DMakeTranslation(-c, -c, 0)
        t = CATransform3DConcat(t, CATransform3DMakeScale(scale, scale, 1))
        t = CATransform3DConcat(t, CATransform3DMakeRotation(angle * .pi / 180, 0, 1, 0))
        t = CATransform3DConcat(t, perspective)
        return CATransform3DConcat(t, CATransform3DMakeTranslation(c, c, 0))
    }
}

/// A cover's 1 point edge strip (card AE.1, change 129), as the mockup draws it: the strip
/// stands on the cover's right edge (`side` 1) or left edge (-1), turned 90° so it goes 1
/// point back from the face, and then turns with the cover (`TurnY`). Its view is 1 x 120
/// points at the cover's top left.
struct CoverEdge: GeometryEffect {
    let side: Double
    var angle: Double, scale: Double
    /// CLA-202: the cover's side and the perspective's depth (`PocketMeasures`).
    var length: CGFloat = 120, perspective: CGFloat = 86

    /// Animates like `TurnY`, so the strip stays on the face while the cover turns.
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(angle, scale) }
        set { (angle, scale) = (newValue.first, newValue.second) }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(Self.matrix(side: side, angle: angle, scale: scale, length: length, perspective: perspective))
    }

    static func matrix(side: Double, angle: Double, scale: Double, length: CGFloat = 120, perspective: CGFloat = 86) -> CATransform3D {
        // The strip turns about its edge on the cover: its left on the right edge, or its right
        // on the left edge. Then it moves there: x 120 or 0 (the cover's `length`).
        let pivot: CGFloat = side > 0 ? 0 : 1, at: CGFloat = side > 0 ? length : 0
        var t = CATransform3DMakeTranslation(-pivot, -length / 2, 0)
        t = CATransform3DConcat(t, CATransform3DMakeRotation(side * .pi / 2, 0, 1, 0))
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(at, length / 2, 0))
        return CATransform3DConcat(t, TurnY.matrix(angle: angle, scale: scale, side: length, perspective: perspective))
    }
}

/// The big letter of a fast spin (card AG): a 62 point box, radius 10, dark 78%, with the
/// letter in bold 40 white, over the middle cover. It fades in over 0.15 s and out over 0.3 s.
struct LetterBox: View {
    let letter: String?
    /// The letter that fades out after the spin ends.
    @State private var last = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// CLA-202: centered over the middle cover (`PocketMeasures`).
    @Environment(\.pocketMeasures) private var m

    var body: some View {
        Text(letter ?? last)
            .font(.helvetica(40, bold: true)).foregroundStyle(.white)
            .frame(width: 62, height: 62)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1c2026).opacity(0.78)))
            .opacity(letter == nil ? 0 : 1)
            .animation(reduceMotion ? nil : .linear(duration: letter == nil ? 0.3 : 0.15), value: letter == nil)
            .offset(x: Pocket.screenWidth / 2 - 31, y: m.flowTop + m.flowSide / 2 - 31)
            .onChange(of: letter) { _, new in if let new { last = new } }
            .accessibilityHidden(letter == nil)
            .allowsHitTesting(false)
    }
}

/// CLA-306: a finger on the iPhone's Cover Flow strip. It sends the finger's moves in covers
/// (`.flowDrag`, from the finger down; `.flowLift` with its speed) and a tap with the cover
/// under it (`.flowTap`). The store decides what they do (`CoverFlowSwipe`).
private struct FlowFinger: ViewModifier {
    let state: AppState
    let input: @MainActor (Action) -> Void
    let on: Bool
    /// CLA-308 part 2: the letter strip's albums (indexes in the list) and drawn place, when it
    /// shows; nil when it does not.
    var letterStrip: @MainActor () -> (slots: [Int], pos: Double)? = { nil }
    @Environment(\.pocketMeasures) private var m
    /// True from the finger down to the lift.
    @State private var down = false
    /// The letter strip seen at the last finger down: a tap there picks among its covers.
    @State private var seen: (slots: [Int], pos: Double)?

    func body(content: Content) -> some View {
        content
            // The whole strip takes the finger, also between the covers; only while it is on, so
            // with it off (the Mac, the song panel, a flight) nothing new is hit or caught.
            .background { if on { Color.clear.contentShape(Rectangle()) } }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged {
                        if !down {
                            down = true
                            seen = letterStrip()  // before the drag ends the letter strip
                        }
                        input(.flowDrag(travel: Double($0.translation.width) / m.flowFirst))
                    }
                    .onEnded {
                        down = false
                        input(.flowLift(velocity: -Double($0.velocity.width) / m.flowFirst))
                    },
                including: on ? .all : .subviews)
            .simultaneousGesture(
                SpatialTapGesture().onEnded { tap in
                    if let index = cover(at: Double(tap.location.x)) { input(.flowTap(index: index)) }
                },
                including: on ? .all : .subviews)
    }

    /// The cover under `x` (screen units from the strip's left), as the strip draws them now;
    /// over the letter strip seen at the finger down, the album of its cover there.
    private func cover(at x: Double) -> Int? {
        if let seen {
            return CoverFlowStrip.cover(at: x - Double(Pocket.screenWidth) / 2, letters: seen.slots, pos: seen.pos, measures: m)
        }
        let count = state.coverFlowAlbums.count
        guard count > 0, let frame = state.coverFlowFrame else { return nil }
        let pos = state.flowShownPos(at: Date().timeIntervalSinceReferenceDate) ?? Double(frame.sel)
        return CoverFlowStrip.cover(at: x - Double(Pocket.screenWidth) / 2, pos: pos, count: count, measures: m)
    }
}

extension CoverFlowStrip {
    /// CLA-308 part 2 (Codex on #986): the album (index in the list) under a finger at `dx` over
    /// the letter strip, whose covers are the albums `slots`, drawn at `pos`.
    static func cover(at dx: Double, letters slots: [Int], pos: Double, measures m: PocketMeasures) -> Int? {
        cover(at: dx, pos: pos, count: slots.count, measures: m).map { slots[$0] }
    }

    /// CLA-306: the cover a finger at `dx` (screen units from the strip's middle) touches, with
    /// the strip at `pos`. CLA-332: the cover drawn on top there, as the strip draws them (the
    /// one nearest `pos` is on top; a side cover's outer edge is drawn larger). Past every cover,
    /// the side cover whose center is nearest.
    static func cover(at dx: Double, pos: Double, count: Int, measures m: PocketMeasures) -> Int? {
        guard count > 0 else { return nil }
        let low = max(0, Int(pos.rounded(.down)) - perSide - 1), high = min(count - 1, Int(pos.rounded(.up)) + perSide + 1)
        if low <= high {
            let under = (low...high).filter { drawnSpan(Double($0) - pos, measures: m).contains(dx) }
            if let top = under.min(by: { abs(Double($0) - pos) < abs(Double($1) - pos) }) { return top }
        }
        let mid = Int(pos.rounded())
        if abs(dx - pose(Double(mid) - pos, measures: m).x) <= Double(m.flowSide) / 2 { return mid }
        let side = dx > 0 ? 1 : -1
        let near = stride(from: mid + side, through: mid + side * (perSide + 1), by: side).filter { (0..<count).contains($0) }
        return near.min { abs(pose(Double($0) - pos, measures: m).x - dx) < abs(pose(Double($1) - pos, measures: m).x - dx) }
    }

    /// CLA-332: from where to where a cover `d` places from the middle is drawn, in screen units
    /// from the strip's middle: its left and right edges (at half its height) through the same
    /// `pose` and `TurnY` as the drawing.
    static func drawnSpan(_ d: Double, measures m: PocketMeasures) -> ClosedRange<Double> {
        let p = pose(d, measures: m)
        let t = TurnY.matrix(angle: p.angle, scale: p.scale, side: m.flowSide, perspective: m.flowPerspective)
        let side = Double(m.flowSide), v = side / 2
        func x(_ u: Double) -> Double {
            (u * Double(t.m11) + v * Double(t.m21) + Double(t.m41)) / (u * Double(t.m14) + v * Double(t.m24) + Double(t.m44))
        }
        let left = p.x - side / 2, a = x(0), b = x(side)
        return (left + min(a, b))...(left + max(a, b))
    }
}

/// CLA-337 (iPhone, `Features.loadingShapes`): Cover Flow while its albums load: a strip of
/// empty covers, the middle one and `CoverFlowStrip.perSide` on each side, in the built empty
/// cover look (no edge), and `words` (two line shapes, CLA-349) at the album names' place, over the sweep.
/// When the load ends the shapes go at once, and the strip fades out over the real covers in
/// 0.3 s, so they all fade in together.
struct EmptyCoverStrip: View {
    @Environment(\.pocketMeasures) private var m
    /// CLA-363: as `CoverFlowStrip.edgeBorder`.
    var edgeBorder = FlatTilt.border

    var body: some View {
        let side = m.flowSide
        ZStack(alignment: .topLeading) {
            ForEach(-CoverFlowStrip.perSide...CoverFlowStrip.perSide, id: \.self) { k in
                let p = CoverFlowStrip.pose(Double(k), measures: m)
                cover(turned: k != 0)
                    .modifier(TurnY(angle: p.angle, scale: p.scale, side: side, perspective: m.flowPerspective))
                    .opacity(p.opacity)
                    .offset(x: Pocket.screenWidth / 2 + p.x - side / 2, y: m.flowTop)
                    .zIndex(100 - Double(abs(k)) * 10)
            }
        }
        .frame(width: Pocket.screenWidth, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    /// One empty cover with its reflection, as one flat layer (#824); the clear border only on a
    /// `turned` one, as `CoverFlowStrip.cover`.
    private func cover(turned: Bool) -> some View {
        let side = m.flowSide
        let art = CoverArt(image: nil, notesSize: 51)
        return VStack(spacing: 0) {
            art.frame(width: side, height: side).clipped()
                .overlay { Rectangle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
            art.reflection(side: side, height: side * m.flowReflectionRatio, fade: m.flowReflectionFade)
        }
        .frame(width: side, height: side + side * m.flowReflectionRatio, alignment: .top)
        .modifier(FlatLayer(border: turned ? edgeBorder : 0))  // CLA-363: smooth turned edges
    }

    /// CLA-349: two line shapes at the album name's place, as `CoverFlowStrip`'s two name lines.
    static var words: some View { LoadingNames() }
}

/// CLA-349 (Jason 22:42 / 22:48 JST 12-15): Cover Flow's loading look shows no "Loading…": two
/// line shapes stand for the album and artist lines, centered, radius 2, each on its line's
/// capital letters (`TextLineShape`: in the same 17 point line frame and font as
/// `CoverFlowStrip.name`, bold Helvetica Neue 14 for both lines). Album line 84 wide in the
/// first shape color, artist line 58 wide in the second (`ShapeRow`). VoiceOver still reads
/// "Loading…".
struct LoadingNames: View {
    static let albumWidth: CGFloat = 84, artistWidth: CGFloat = 58
    @Environment(\.doorsStage) private var doors
    @Environment(\.pocketMeasures) private var m

    var body: some View {
        VStack(spacing: 0) {
            line(Self.albumWidth, ShapeRow.firstColor)
            line(Self.artistWidth, ShapeRow.secondColor)
        }
        .offset(y: m.flowTop + m.flowSide + 22 - 2)  // as `CoverFlowStrip`'s name lines
        .opacity(doors.names)
        .frame(width: Pocket.screenWidth, alignment: .topLeading)
        .accessibilityElement()
        .accessibilityLabel("Loading…")
    }

    /// As `CoverFlowStrip.name`: a 17 point line, 10 in from each side.
    private func line(_ width: CGFloat, _ color: Color) -> some View {
        TextLineShape(size: 14, bold: true, width: width, color: color)
            .frame(height: 17)
            .frame(width: Pocket.screenWidth - 20)
            .padding(.horizontal, 10)
    }
}

/// CLA-308 part 2: a cover whose album changes at its place fades to the new one over 0.15 s
/// (`CoverFlowStrip.swapFades`). Off, it adds nothing to the built strip.
private struct SwapFade: ViewModifier {
    let album: String
    let on: Bool

    func body(content: Content) -> some View {
        if on {
            content.id(album).transition(.opacity.animation(.linear(duration: 0.15)))
        } else {
            content
        }
    }
}
