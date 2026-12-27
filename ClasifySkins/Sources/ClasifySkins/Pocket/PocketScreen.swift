#if os(macOS)
import AppKit
#else
import UIKit  // CLA-202
#endif
import ClasifyCore
import QuartzCore  // move-120 plan 3: the move clock's time
import SwiftUI

private struct PocketMeasuresKey: EnvironmentKey {
    static let defaultValue = PocketMeasures()
}

/// CLA-227, open point for Jason: the half screens' list pane (main menu, Playlists, Artists,
/// Albums) turns White with the Screen setting too; its shadow does not change. This default
/// decides it: false keeps the pane Blue. The tests draw both.
private struct PaneGlassKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var paneFollowsScreenGlass: Bool {
        get { self[PaneGlassKey.self] }
        set { self[PaneGlassKey.self] = newValue }
    }

    /// CLA-196, CLA-202: the measures of the screen that `PocketSkin` draws: the classic's by
    /// default, the nano's 224 point height, and later the phone's taller screen.
    var pocketMeasures: PocketMeasures {
        get { self[PocketMeasuresKey.self] }
        set { self[PocketMeasuresKey.self] = newValue }
    }
}

/// One stop of a reflection's fade: its opacity at `location`, from 0 (the cover's edge) to 1
/// (the reflection's end).
struct FadeStop: Equatable, Sendable {
    var opacity: Double, location: CGFloat
    init(_ opacity: Double, at location: CGFloat) { self.opacity = opacity; self.location = location }

    /// #828: the opacity of a fade of `stops` (in order) at `location`, on the straight line
    /// between the two stops around it.
    static func opacity(of stops: [FadeStop], at location: CGFloat) -> Double {
        guard let first = stops.first, let last = stops.last else { return 0 }
        if location <= first.location { return first.opacity }
        for (lo, hi) in zip(stops, stops.dropFirst()) where location <= hi.location {
            guard hi.location > lo.location else { return hi.opacity }
            let t = Double((location - lo.location) / (hi.location - lo.location))
            return lo.opacity * (1 - t) + hi.opacity * t
        }
        return last.opacity
    }
}

/// CLA-202: the screen's sizes in one value, so one set of screens fits each body. The defaults
/// are the Mac's (classic) values; a body gives only what it changes. Values a view can work out
/// from these (the Cover Flow names, the big letter, the fly's end) are worked out, not stored.
struct PocketMeasures: Equatable, Sendable {
    /// The LCD's height in points: the classic's 225, the nano's 224 (CLA-196). The list under
    /// the title bar is 19 points less.
    var screenHeight: CGFloat = Pocket.screenHeight

    /// Now Playing's tilted cover: its side, its top left, its reflection's height and fade, and
    /// the tilt's perspective term (`Tilt`). CLA-228 (Jason 20:23 JST 12-12), the Mac: a 46 unit
    /// reflection that runs down behind the time row (the row draws over it), 0.48 at the cover's
    /// edge, 0.16 at 83 % of its height, 0 at its end.
    var nowCoverSide: CGFloat = 126.6
    var nowCoverLeft: CGFloat = 9, nowCoverTop: CGFloat = 14.6
    var nowReflection: CGFloat = 46
    var nowReflectionFade: [FadeStop] = [FadeStop(0.48, at: 0), FadeStop(0.16, at: 0.83), FadeStop(0, at: 1)]
    var nowTilt: CGFloat = 0.001259
    /// Now Playing's text with a cover: its left edge, and the tops of the title, artist, list
    /// and count lines. CLA-228 (Jason 20:48 JST 12-12, Designer 2's final picture): the Mac's
    /// lines move down by 8.29, 5.96, 5.46 and 23.16 (title 42.7, artist 61.7, album 78.0, count
    /// 113.1 at the glyph tops). The nano keeps `nanoTextTops`.
    var nowTextLeft: CGFloat = 150.6
    var nowTextTops: [CGFloat] = [44.59, 63.16, 79.46, 114.56]
    /// The tops before CLA-228, which the nano keeps.
    static let nanoTextTops: [CGFloat] = [36.3, 57.2, 74, 91.4]

    /// Cover Flow: the middle cover's side and top, the first side cover's offset and the step
    /// past it, the turn's perspective, and how far the side covers move out for the song panel.
    var flowSide: CGFloat = 120, flowTop: CGFloat = 22
    var flowFirst: Double = 68, flowStep: Double = 27
    var flowPerspective: CGFloat = 86
    var flowSpread: Double = 44
    /// #828: the side that picks a Cover Flow cover's pixels (`coverPixels`): the large or the
    /// default cover, and whether the default one may stand in (`CoverSize.smallStandsIn`, at
    /// most 600 px). The phone keeps its old 144 here, so on a Pro Max (563 px, not 631) the
    /// default cover still stands in while the large one loads.
    var flowPixelSide: CGFloat = 120
    /// #828: the strip's reflection: its height as a part of the cover's side, and its fade.
    /// The Mac's 1/4 and 0.35 to 0 (card AE.1); the phone takes Now Playing's height, and both
    /// its screens share one fade (`phoneReflectionFade`).
    var flowReflectionRatio: CGFloat = 0.25
    var flowReflectionFade: [FadeStop] = [FadeStop(0.35, at: 0), FadeStop(0, at: 1)]
    /// The song panel's height: the bar + a row a song, at least `panelMin`, at most `panelMax`.
    /// #1167 (Jason's OK 02:59 JST 12-23): the Mac's is always 188, a 44 bar and 6 whole rows of 24.
    var panelMin: CGFloat = 188, panelMax: CGFloat = 188
    /// The song panel's top bar and song row heights.
    var panelBar: CGFloat = 44, panelRow: CGFloat = 24
    /// #1167 (Jason's OK 02:59 JST 12-23, Designer 3's numbers): the first run's "Music" on a short
    /// screen. `welcomeSilk`: the silk's and the covers' heights times this (Hello's silk too);
    /// `welcomeWordY`: the word's middle on the screen. Today's look: 1 and 142.
    var welcomeSilk: Double = 1, welcomeWordY: CGFloat = 142
    /// The song panel's cover turns about this line on its flight to Now Playing (`FlyEffect`):
    /// 74 points in on the Mac; it grows with Now Playing's cover.
    var flyAxis: CGFloat = 74
    /// Now Playing's shuffle and repeat slider drops this far, to stay on the progress bar,
    /// which keeps its place from the screen's bottom. 0 on the Mac and the nano.
    var sliderDrop: CGFloat = 0
    /// CLA-305: how far Now Playing's bottom row (time, volume and scrub bars, the shuffle and
    /// repeat slider) sits above its built place, with the toast and the hint tip over it. 0 on
    /// the Mac and the nano.
    var nowRowLift: CGFloat = 0

    /// The main menu's and Playlists' covers: the side of each, centered in the 150 point pane.
    var artSide: Double = 250

    /// The points that one screen unit takes: 1 on the Mac, where the screen is drawn at its
    /// size; on the phone `PhoneLook.scale`, which `PhoneBody` sets, because it scales the
    /// 300 unit screen to the phone. With the display scale it gives a cover's pixels
    /// (`coverPixels`), so each body gets covers that are sharp at the size it draws them.
    var pointsPerUnit: CGFloat = 1

    /// CLA-251 (Jason 14:31 JST 12-13): the longest time between two drawings of a scrolling
    /// name (the list rows' marquee, Now Playing's lines, the menu's Now Playing bar). The Mac
    /// keeps 30 a second. The phone asks for 120, so the name moves at the display's own rate:
    /// at 30 its steps showed next to the rest of the phone.
    var scrollInterval: Double = 1.0 / 30
    /// #822 (Jason 10:38 JST 12-14): the longest time between two drawings of the skin's timed
    /// effects (glows, hints, the setup and About animations). nil on the Mac, where each keeps
    /// its own rate (30 or 60 a second). The phone asks for 120, as for `scrollInterval`.
    var effectInterval: Double? = nil
    /// The screen push's time and curve: the Mac keeps the mockup's, the phone takes its own
    /// (version 2 "Softer start", Jason 15:45 JST 12-18).
    var push: PushTiming = .mac

    /// The pixels across a cover of `side` units on a display of `displayScale`.
    func coverPixels(_ side: CGFloat, displayScale: CGFloat) -> CGFloat { side * pointsPerUnit * max(displayScale, 1) }

    /// CLA-202 (E5): the iPhone's taller screen, 300 x 284.5 units. Its 9 rows are
    /// (284.5 - 19) / 9 = 29.5 by the list's own rule. The four redrawn layouts (Designer 2's
    /// "Redraws for the taller screen"):
    /// - Main menu and Playlists covers: the pane's height + 25, so -79.75, -12.5 in the pane.
    /// - Now Playing: a 150 point cover at (9, 24) (CLA-305; 18 before), the same tilt (its
    ///   perspective term over 1.185, the cover's growth), a 26 point reflection, text at 176.8.
    /// - Cover Flow (#828, Jason 11:31 JST 12-14): 161.3 point covers at 24.3, 89 then 28.6
    ///   apart, depth 115.6, with Now Playing's reflection: 54.5 / 150 of the side, and one fade
    ///   for both, 0.35 to 0 (`phoneReflectionFade`, Jason 11:37 JST 12-14).
    /// - The song panel: 247.5 high at all lengths; the side covers move 46.8 out (CLA-327).
    /// - The shuffle and repeat slider moves down with the progress bar, under the bigger cover.
    /// #828 (Jason 11:37 JST 12-14): the phone's one reflection fade, for Now Playing's cover and
    /// Cover Flow's: 0.35 at the cover's edge to 0 at its end, in a straight line.
    static let phoneReflectionFade = [FadeStop(0.35, at: 0), FadeStop(0, at: 1)]

    static let phone = PocketMeasures(
        screenHeight: 284.5,
        // CLA-305 (Jason 14:19 JST 12-14, "12 together"): the cover and text 6 down (top 18 and
        // tops [51.3, 70.3, 86.6, 121.7] before), the bottom row 6 up (`nowRowLift`).
        nowCoverSide: 150, nowCoverLeft: 9, nowCoverTop: 24, nowReflection: 54.5,  // CLA-228 (Jason 20:51 JST 12-12): longer
        nowReflectionFade: phoneReflectionFade,  // #828 (Jason 11:37 JST 12-14): one reflection with Cover Flow's
        nowTilt: 0.001259 / 1.185,
        nowTextLeft: 176.8, nowTextTops: [57.3, 76.3, 92.6, 127.7],  // CLA-228: -7.1, -9.4, -9.9, +7.8; CLA-305: +6
        flowSide: 161.3, flowTop: 24.3, flowFirst: 89, flowStep: 28.6, flowPerspective: 115.6,
        flowSpread: 44 * 1.2 - 6,  // CLA-327: 46.8, each side cover's inner edge under the panel (the Mac's 44 has no gap)
        flowPixelSide: 120 * 1.2,
        flowReflectionRatio: 54.5 / 150,
        flowReflectionFade: phoneReflectionFade,
        panelMin: 247.5, panelMax: 247.5, panelBar: 41, panelRow: 23, flyAxis: 74 * 150 / 126.6,
        sliderDrop: 284.5 - Pocket.screenHeight, nowRowLift: 6,
        artSide: 284.5 + 25,
        scrollInterval: 1.0 / 120, effectInterval: 1.0 / 120,
        push: .phone)

    /// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the Mac's 4:3 screen (300 x 225), with the
    /// phone's 120 a second scroll and effects and its push. First run "Music" and the song
    /// panel take these values too until their own mock has an OK (Designer 3).
    static let phone43 = PocketMeasures(screenHeight: 225, welcomeSilk: 0.74, welcomeWordY: 106, scrollInterval: 1.0 / 120,
                                        effectInterval: 1.0 / 120, push: .phone)

    /// The room for Now Playing's text lines: from their left edge, right of the cover, to 8 points
    /// from the right. CLA-219: the cover always shows.
    func nowRoom() -> Double { Double(Pocket.screenWidth - nowTextLeft - 8) }
}

/// The Pocket colors, from the mockup's inline styles.
enum Pocket {
    /// The LCD in points: the iPod's 4:3 shape, a 19 point title bar over 9 rows of 22.9.
    /// CLA-196: the nano's LCD is 1 point shorter, 224, so its rows are 22.8. These are the
    /// classic's; views read the drawn body's from the environment (`pocketMeasures`).
    static let screenWidth: CGFloat = 300
    #if os(macOS)
    static let screenHeight: CGFloat = K3DTry.lcd(.classic).height
    #else
    static let screenHeight: CGFloat = 225
    #endif
    /// A half screen's list pane: half the screen, as on the iPod. The covers take the rest.
    static let paneWidth: CGFloat = 150
    /// The title bar: 19 points with its line, as in the photo.
    static let headerHeight: CGFloat = 18
    /// The list under the title bar: 206 on the classic.
    static let listHeight: CGFloat = screenHeight - 19
    static let ink = Color(hex: 0x1b1f24)
    static let gray = Color(hex: 0x3d454e)
    static let line = Color(hex: 0x8f99a3)
    /// A two-line row's detail line (Round 10 card AI): Helvetica Neue Medium 11, light gray, or
    /// pale blue on the selected row.
    static let detailType = PocketType(11, weight: .medium)
    /// The row label, the title bar and the toast, for `SharpText`.
    static let rowType = PocketType(13, bold: true), headerType = PocketType(11.7, bold: true)
    static let toastType = PocketType(11, weight: .medium)
    static let detail = Color(hex: 0x9ba3ad)
    static let detailSelected = Color(hex: 0xe3efff)
    /// Card CR: a missing song's title and artist, and the same row selected.
    static let missing = Color(hex: 0x9aa3ac)
    static let missingSelected = Color.white.opacity(0.62)
    /// The LCD's glass, behind the lists.
    static var glass: LinearGradient { .vertical(Color(hex: 0xf4f8fb), Color(hex: 0xd6e2ec)) }
    /// CLA-227: the screens' background with the iPhone's Screen setting: Blue is `glass`, White
    /// is #ffffff to #f0f1f3. The Mac has no Screen row, so it stays Blue. Dark: `PocketPalette`.
    static func glass(_ screenGlass: ScreenGlass) -> LinearGradient { PocketPalette.set(screenGlass).glass.fill }
    static var selection: LinearGradient { .vertical(Color(hex: 0x5aa3f0), Color(hex: 0x1f6fd1)) }
    /// The empty part of the four Now Playing bars, with no border. CLA-266: shaded like a glass tube, with a thin grey
    /// line at the top and bottom, a light upper half, a step at the middle and a slightly darker lower half.
    static var barTrack: LinearGradient {
        LinearGradient(
            stops: barTrackStops.map { .init(color: Color(hex: $0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom)
    }
    static let barTrackStops: [(Double, UInt32)] = [
        (0, 0xd9dadc), (0.04, 0xd9dadc), (0.09, 0xfefefe), (0.28, 0xf4f4f5), (0.5, 0xf0f0f1), (0.54, 0xe5e5e7),
        (0.74, 0xe8e8ea), (0.88, 0xededef), (0.94, 0xe9e9eb), (0.97, 0xd8d9db), (1, 0xd8d9db),
    ]
    /// CLA-273 "Blue 1": the fill of the playing progress bar, with a hard step at the middle. #820: the volume bar,
    /// the slider knob and the scrub diamond take it too.
    static var progressFill: LinearGradient {
        LinearGradient(
            stops: progressFillStops.map { .init(color: Color(hex: $0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom)
    }
    static let progressFillStops: [(Double, UInt32)] = [
        (0, 0xa9bdd6), (0.04, 0xa9bdd6), (0.09, 0x91b0de), (0.18, 0x79a3df), (0.28, 0x74a7e6), (0.38, 0x73aaea),
        (0.5, 0x6fb0f4), (0.54, 0x3d93dc), (0.64, 0x44a9ef), (0.75, 0x52b6f2), (0.88, 0x5fc1e8), (0.95, 0x62c0dc),
        (1, 0x64b6cc),
    ]
    /// The four Now Playing bars are 13.2 points tall.
    static let softBarHeight: CGFloat = 13.2
    static let offline = Color(hex: 0xa3261c)
    /// The title bar's play and pause mark.
    static let blue = Color(hex: 0x1f6fd1)
    /// Card BF.2: "Not activated" on About's Status row.
    static let grayValue = Color(hex: 0x8a949e)
}

/// The LCD: the header, then a list, a message or Now Playing, then the bar and the toast.
struct PocketScreen: View {
    /// CLA-305: Now Playing's toast rides with its bottom row.
    @Environment(\.pocketMeasures.nowRowLift) private var nowRowLift
    /// CLA-196: the drawn body's LCD height (`pocketMeasures`).
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    /// CLA-227: the list pane's fill follows the Screen setting (`PaneGlassKey`).
    @Environment(\.paneFollowsScreenGlass) private var paneFollowsScreenGlass
    /// The colors of the look (`PhonePalette` sets them on the iPhone).
    @Environment(\.pocketPalette) private var palette
    let state: AppState
    var input: @MainActor (Action) -> Void = { _ in }
    /// Draws only the screen's parts, with no glass, bezel or toast: the main menu's doors
    /// over Cover Flow (`doorsMenu`).
    var doorsOnly = false
    /// CLA-196: false on the nano, whose body draws the bezel on its own window (`NanoBody`).
    var bezel = true

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.reduceMotionOverride) private var reduceMotionOverride  // CLA-394: tests only
    /// CLA-394: the system's Reduce Motion, unless a test sets `reduceMotionOverride` (SwiftUI's
    /// value is read-only, so a test cannot turn it off on a live view). The app never sets it.
    private var reduceMotion: Bool { Self.reduceMotion(system: systemReduceMotion, override: reduceMotionOverride) }
    nonisolated static func reduceMotion(system: Bool, override: Bool?) -> Bool { override ?? system }
    @Environment(\.spinColor) private var spinColor  // a color spin sets the color (289, 290)
    @Environment(\.moveFrames) private var moveFrames  // CLA-304: nil on the Mac
    /// The last `navSeq` whose cover flight to Now Playing has landed.
    @State private var landedSeq = -1
    /// The last `wholeSeq` whose doors have opened.
    @State private var openedSeq = -1

    private var top: Frame { state.top }

    @Environment(\.pocketPreview) private var preview
    @Environment(\.firstRunMark) private var firstRunMark  // first run 120: log only
    @Environment(\.moveMarker) private var moveMarker  // move-120: log only
    @Environment(\.moveDriver) private var moveDriver  // move-120 plan 3: the phone's move clock
    @Environment(\.moveTrace) private var moveTrace  // CLA-375: log only
    @Environment(\.paneEdgeMarker) private var paneEdgeMarker  // CLA-375: log only
    /// PR C: the iPhone first run's flow ("Fade in", mock 26), from Allow on. Nil on the Mac and
    /// in previews.
    private var firstRunFlow: FirstRunFlow? {
        guard !preview, state.firstRunFade, state.firstRun.startAt != nil else { return nil }
        return state.firstRun
    }

    /// While the cover flies to Now Playing, the title bar still says "Cover Flow". It changes
    /// when the cover lands, 0.4 s after Center (card AH).
    private var title: String {
        let flying = state.navMove == .fly && state.navForward && (state.nowOverPanel || state.nowOverCovers)
        guard flying, !reduceMotion, landedSeq != state.navSeq else { return Labels.title(top.screen, in: state) }
        return Labels.title(.coverFlow, in: state)
    }

    /// The mockup's push and pop (`PocketMeasures.push`: 0.22 s on the Mac, 0.28 s on the
    /// phone). The new screen slides in from the right when it
    /// opens and from the left on a way back, and pushes the old screen out to the other side.
    /// The pane's width moves in the same animation. No slide with Reduce Motion.
    private var slide: AnyTransition {
        switch MoveWay.of(reduceMotion: reduceMotion, driver: moveDriver != nil) {
        case .none: return .identity
        // Move-120 plan 3: with the phone's move clock the same slide takes its place from it.
        case .clocked: return ClockedSide.transition(.push, seq: state.navSeq, came: Self.contentCame(contentID, state))
        case .today:
            return .asymmetric(insertion: .modifier(active: Push(side: 1), identity: Push(side: 0)),
                               removal: .modifier(active: Push(side: -1), identity: Push(side: 0)))
        }
    }

    /// The slide's time and curve come from the drawn body (`PocketMeasures.push`).
    @Environment(\.pocketMeasures.push) private var push

    /// A whole-screen move: a push, or the doors between the main menu and Cover Flow.
    private var whole: AnyTransition {
        switch MoveWay.of(reduceMotion: reduceMotion, driver: moveDriver != nil) {
        case .none: return .identity
        case .clocked: return ClockedSide.transition(.screen, seq: state.navSeq, came: state.wholeCame)  // move-120 plan 3
        case .today:
            return .asymmetric(insertion: .modifier(active: ScreenMove(side: 1), identity: ScreenMove(side: 0)),
                               removal: .modifier(active: ScreenMove(side: -1), identity: ScreenMove(side: 0)))
        }
    }

    /// Move-120 plan 3: the moves that take their place from the phone's clock (the push, the pop
    /// and the doors), for the move line's "clocked yes".
    private var clocked: Bool {
        MoveWay.of(reduceMotion: reduceMotion, driver: moveDriver != nil) == .clocked
            && (state.navMove == .push || state.navMove == .doors)
    }

    /// Cover Flow's cover turns over into the song panel and back: 0.35 s, ease-in-out (card AF).
    static let flipTime = 0.35
    static let flipAnimation = Animation.easeInOut(duration: flipTime)

    /// The slide's curve, the turn of the song panel, or for the doors a linear time that
    /// `DoorsStage` shapes.
    private var moveAnimation: Animation? {
        if reduceMotion { return nil }
        switch state.navMove {
        case .doors: return .linear(duration: state.navForward ? DoorsStage.openTime : DoorsStage.closeTime)
        case .flip: return Self.flipAnimation
        case .fly: return leap ? PocketCoverFlow.leapAnimation : PocketCoverFlow.flyAnimation
        case .push: return push.animation
        case .fade: return nil  // the iPhone first run draws its own fade (`FirstRunFlow`)
        }
    }

    /// Move-120 plan 3: `moveAnimation`'s curve over its time, for the phone's move clock
    /// (`MoveDriver`); nil is linear. The same numbers as the animations above.
    var moveCurve: UnitCurve? {
        switch state.navMove {
        case .doors, .fade: nil
        case .flip: .easeInOut
        case .fly: leap ? .bezier(startControlPoint: UnitPoint(x: 0.3, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1)) : .easeInOut
        case .push: Self.curve(push)
        }
    }

    /// Move-120 plan 3: a push's curve as SwiftUI's `UnitCurve` (`PushTiming.animation`'s numbers).
    nonisolated static func curve(_ push: PushTiming) -> UnitCurve {
        .bezier(startControlPoint: UnitPoint(x: push.curve[0], y: push.curve[1]),
                endControlPoint: UnitPoint(x: push.curve[2], y: push.curve[3]))
    }

    /// CLA-364: `moveAnimation`'s length in seconds, for the 120 Hz request's cap.
    private var moveLength: Double {
        switch state.navMove {
        case .doors: state.navForward ? DoorsStage.openTime : DoorsStage.closeTime
        case .flip: Self.flipTime
        case .fly: leap ? PocketCoverFlow.leapTime : PocketCoverFlow.flyTime
        case .push: Self.pushLength(push)
        case .fade: FirstRunFlow.exit
        }
    }

    /// The middle cover flies between the covers and Now Playing, not the song panel's cover (card CI).
    private var leap: Bool { state.nowOverCovers || top.screen == .coverFlow }

    /// The content's identity: a new one slides in. Cover Flow and its song panel are one
    /// view, so the cover turns over in place, and so is Now Playing when the cover flies there
    /// (card AH). A negative ID never meets a `navSeq`.
    private var contentID: Int {
        guard state.coverFlowFrame != nil || state.nowOverPanel || state.nowOverCovers,
            let i = state.stack.lastIndex(where: { $0.screen == .coverFlow })
        else {
            return state.navSeq
        }
        return -1 - i
    }

    /// CLA-375 part 2: the move the list content came in with: its identity is that move's
    /// `navSeq`; Cover Flow's content (a negative identity) takes the move now, as before.
    nonisolated static func contentCame(_ contentID: Int, _ state: AppState) -> Int {
        contentID >= 0 ? contentID : state.navSeq
    }

    /// CLA-364: a push's length, for the 120 Hz request's cap.
    nonisolated static func pushLength(_ push: PushTiming) -> Double { push.time }

    /// How long a part that does not slide stays after its screen leaves: until the slide ends.
    nonisolated static func stayTime(_ push: PushTiming) -> Double { push.time }

    /// Shows at once, and on removal stays until the slide ends.
    private var stay: AnyTransition {
        if reduceMotion { return .identity }
        return .asymmetric(insertion: .identity, removal: .opacity.animation(.linear(duration: 0).delay(Self.stayTime(push))))
    }

    /// The screen's parts: the title bar, the content and the bar, and on a half screen (the
    /// main menu and Playlists) the covers beside the pane.
    @ViewBuilder private var parts: some View {
        // A half screen (the main menu, Playlists) is a 150 point pane (half the screen) with a shadow, over
        // covers on the right. The panel stays between them, so it does not start again.
        // The setup screens are split the same way, with the small device on the right (cards AW, AX).
        let preview = setupPreview
        let logo = pickedService
        let split = state.isHalf(top.screen) || preview != nil || logo != nil
        let width: CGFloat = split ? Pocket.paneWidth : Pocket.screenWidth
        ZStack(alignment: .leading) {
            if split {
                // On the way out, the covers stay until the pane has widened over them.
                Group {
                    if let preview {
                        SetupPreview(color: state.shownColor, device: state.shownBody, screen: preview.screen, cable: preview.cable)
                            .frame(width: Pocket.screenWidth - Pocket.paneWidth)
                    } else if let logo {
                        ServiceLogo(service: logo).frame(width: Pocket.screenWidth - Pocket.paneWidth)
                    } else {
                        // #1264: after the retry, the first covers fade in as a list's covers arrive.
                        MainArtPanel(tracks: state.mainArt, firstFade: state.firstRun.retried ? LoadArrival.coverTime : nil,
                                     listFirst: state.features.listFirst)
                    }
                }
                .padding(.leading, Pocket.paneWidth).transition(stay)
                .modifier(DoorHalf(side: 1))
            }
            VStack(spacing: 0) {
                if top.screen != .hello {  // Hello fills the whole screen, with no title bar
                    VStack(spacing: 0) {
                        header
                        palette.titleBarLine.frame(height: 1)
                    }
                    .overlay(alignment: .topLeading) {
                        // Move-120 (log only): a marker rides with the title bar too, which the
                        // doors move on their own after the panes (Codex on #1059).
                        if let moveMarker {
                            moveMarker().frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .modifier(DoorsHeader())
                }
                ZStack(alignment: .leading) {
                    // Each screen keeps its own width while it slides, so its text does not reflow.
                    content.frame(width: width).frame(maxHeight: .infinity)
                        .overlay(alignment: .topLeading) {
                            // Move-120 (log only): the phone's marker rides with the sliding screen.
                            if let moveMarker {
                                moveMarker().frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true)
                            }
                        }
                        .id(contentID)
                        .transition(slide)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()
                .environment(\.navForward, state.navForward)
            }
            .frame(width: width)
            .overlay(alignment: .topTrailing) {
                // CLA-375 (log only): the phone reads where the list box's right edge is drawn.
                if let paneEdgeMarker {
                    paneEdgeMarker().frame(width: 1, height: 1).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background {
                if split {
                    // Like the covers, the pane's glass stays while it widens over them.
                    (paneFollowsScreenGlass ? palette : .mac).glass.fill.shadow(color: palette.paneShadow, radius: 5, x: 4, y: 0)
                        .transition(stay)
                }
            }
            .modifier(DoorHalf(side: -1))
        }
    }

    /// The main menu as it was under Cover Flow, while its doors open over Cover Flow. A
    /// removed screen keeps the transition and the environment of its last update, so the old
    /// main menu cannot open its own doors: this new copy of it does (CLA-63). MENU closes the
    /// doors with the main menu's insertion, as before.
    private var doorsMenu: AppState? {
        guard !reduceMotion, state.navMove == .doors, state.navForward, top.screen == .coverFlow,
            openedSeq != state.wholeSeq, state.stack.count >= 2
        else { return nil }
        var menu = state
        menu.stack.removeLast()
        return menu
    }

    /// The doors open as the main menu's removal did: from closed (`side` 0) to open (-1).
    private var doorsOpen: AnyTransition {
        // `doorsMenu` is nil with Reduce Motion, so the way never is `.none` here.
        if MoveWay.of(reduceMotion: false, driver: moveDriver != nil) == .clocked {  // move-120 plan 3
            return .asymmetric(insertion: ClockedSide.entering(.screen, seq: state.navSeq, came: state.wholeCame, from: 0, to: -1),
                               removal: .identity)
        }
        return .asymmetric(insertion: .modifier(active: ScreenMove(side: 0), identity: ScreenMove(side: -1)), removal: .identity)
    }

    @ViewBuilder var body: some View {
        if doorsOnly {
            parts.frame(width: Pocket.screenWidth, height: screenHeight, alignment: .leading)
        } else {
            device
        }
    }

    private var device: some View {
        ZStack {
            // Between a half screen and a full one, and to and from Hello, the whole screen moves,
            // with its title bar, the pane and the covers. Other moves slide only the content (`parts`).
            // The newer screen is on top. In the doors move, the main menu's doors open over Cover
            // Flow (`doorsMenu`) and close over it. Cover Flow has its own glass, so the old main
            // menu under it does not show.
            // PR C: the iPhone first run's flow, under the screen. The screen is hidden while the
            // flow runs, then fades in over it (`FirstRunFadeIn`).
            if let flow = firstRunFlow {
                FirstMusicView(flow: flow, helloAt: state.helloAt).zIndex(-1)
            }
            Group {
                if let flow = firstRunFlow, !flow.exited {
                    Color.clear
                } else {
                    parts.onAppear { if firstRunFlow != nil { firstRunMark?("menu built") } }  // first run 120: log only
                }
            }
                .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .leading)
                .background { if top.screen == .coverFlow { palette.glass.fill } }
                .modifier(FirstRunFadeIn(flow: firstRunFlow))
                .id(state.wholeSeq)
                .transition(whole)
                .zIndex(Double(state.wholeSeq))
            if let menu = doorsMenu {
                PocketScreen(state: menu, doorsOnly: true)
                    .id(state.wholeSeq)
                    .transition(doorsOpen)
                    .zIndex(Double(state.wholeSeq) + 0.5)
                    .accessibilityHidden(true)
            }
        }
        .clipped()
        .environment(\.navForward, state.navForward)
        .environment(\.navDoors, state.navMove == .doors)
        .modifier(MoveClockEnvironment(driver: moveDriver))  // move-120 plan 3: nil without a driver
        .task(id: state.navSeq) {
            let seq = state.navSeq
            try? await Task.sleep(for: .seconds(leap ? PocketCoverFlow.leapTime : PocketCoverFlow.flyTime))
            if !Task.isCancelled { landedSeq = seq }
        }
        .task(id: state.wholeSeq) {
            // The open doors leave when the move ends.
            let seq = state.wholeSeq
            try? await Task.sleep(for: .seconds(DoorsStage.openTime + 0.05))
            if !Task.isCancelled { openedSeq = seq }
        }
        .animation(moveAnimation, value: state.navSeq)
        .onChange(of: state.navSeq) {
            // Move-120 plan 3: the phone's move clock starts each animated move, with
            // the animation's own time and curve. Without a driver nothing happens.
            guard let moveDriver, moveAnimation != nil else { return }
            // CLA-375: with the probe, the move waits for SwiftUI's first frame (`MoveProbe`), so
            // the slide and the parts SwiftUI animates (the list box width) start and end together.
            moveDriver.begin(seq: state.navSeq, length: moveLength, curve: moveCurve, at: CACurrentMediaTime(),
                             pending: moveFrames != nil, forward: state.navForward)
        }
        .onChange(of: state.navSeq) {
            // CLA-375 (log only): trace each push and pop, on the clock or not. CLA-394: the doors
            // too (the phone traces them only in the Simulator walk, and sums up their sides).
            guard let moveTrace, moveAnimation != nil, state.navMove == .push || state.navMove == .doors else { return }
            moveTrace.began(MoveFrames.name(state.navMove, forward: state.navForward), state.navSeq, moveLength, clocked)
        }
        .background {
            // CLA-304 (iPhone, log only): the frames of each screen move. Draws nothing.
            if let moveFrames {
                MoveProbe(seq: state.navSeq, name: MoveFrames.name(state.navMove, forward: state.navForward),
                          animation: moveAnimation, length: moveLength, clocked: clocked, curve: moveCurve, report: moveFrames)
            }
        }
        .overlay(alignment: .bottom) {
            if top.screen == .pay {
                EmptyView()  // spec D: no toast or tip over the pay screens
            } else if !state.toast.isEmpty {
                Self.toast(state.toast, bottom: top.screen == .now ? 44 + nowRowLift : 16)
            } else if state.hintTip, let hint = state.hint, state.hintOnDevice {
                HintTip(hint: hint, from: state.hintTipAt, onNow: top.screen == .now)
            }
        }
        .frame(width: Pocket.screenWidth, height: screenHeight)
        .background(palette.glass.fill)  // the photo's glass has no inner shadow
        .clipShape(RoundedRectangle(cornerRadius: 2))
        // The bezel: 6.6 points at the sides and the top, 7.8 at the bottom, with a thin white
        // highlight under it.
        .padding(bezel ? EdgeInsets(top: 6.6, leading: 6.6, bottom: 7.8, trailing: 6.6) : EdgeInsets())
        .background {
            // Card BL's bezel, the same for both colors, with a fainter highlight on Black.
            if bezel {
                RoundedRectangle(cornerRadius: 7.8)
                    .fill(Color(hex: BL.bezel))
                    .shadow(color: .white.opacity((spinColor ?? state.shownColor) == .black ? 0.18 : 0.7), radius: 0, y: 1)
            }
        }
        .foregroundStyle(palette.ink)
        // .contain, not .combine: the shuffle and repeat buttons on Now Playing must stay
        // separate VoiceOver controls.
        .accessibilityElement(children: .contain)
    }

    private var header: some View {
        // The title on the left; OFF and the blue play or pause mark on the right.
        HStack(spacing: 6) {
            FadeLine(Text(title), type: Pocket.headerType)
                .frame(maxWidth: .infinity, alignment: .leading)
            if state.offline {
                Text("OFF").pocketFont(9, bold: true).foregroundStyle(Pocket.offline)
            }
            if Labels.betaTag(on: top.screen, in: state) { BetaTag() }
            // CLA-365: offline (the setting or no network), the airplane mark left of the play
            // mark; it fades (0.2 s). The phone only (`isOffline` is false on the Mac).
            Group {
                if state.isOffline { OfflineMark().padding(.trailing, OfflineMark.gapFix) }
            }
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state.isOffline)
            Group {
                switch Labels.playMark(in: state) {
                case .playing: TitleMark(icon: .play, label: "Playing")
                case .paused: TitleMark(icon: .pause, label: "Paused")
                case nil: EmptyView()
                }
            }
            // CLA-347: the play mark follows the player, as built. With no older song playing,
            // it fades in (0.2 s) when the song fills the empty Now Playing.
            .transition(.opacity)
            .animation(reduceMotion ? nil : PocketNowPlaying.arrivalFade, value: top.screen.nowLoadingList != nil)
            // The battery, 7 points after the play mark. A Mac with no battery shows none, and
            // the setup screens show none (Round 13).
            if setupPreview == nil, let battery = Labels.battery(in: state) {
                BatteryView(battery: battery).padding(.leading, 1)
            }
        }
        .font(Pocket.headerType.font())
        .padding(EdgeInsets(top: 1, leading: 9, bottom: 0, trailing: 8))
        .frame(height: Pocket.headerHeight)  // 19 with the line under it, as in the mockup
        .background(palette.titleBar.fill)
    }

    /// Card BI v2, change 279: the grey BETA pill, 11 points tall, before the play mark.
    struct BetaTag: View {
        var body: some View {
            SharpText { b in Text("BETA").font(.helvetica(7.6 * b, bold: true)).kerning(0.6 * b) }
                .foregroundStyle(.white)
                .padding(.horizontal, 3.5)
                .frame(height: 11)
                .background(LinearGradient.vertical(Color(hex: 0x8592a0), Color(hex: 0x5d6772)))
                .overlay(alignment: .top) { Color.white.opacity(0.35).frame(height: 0.5) }  // the inset top light
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .fixedSize()
                .accessibilityLabel("Beta")
        }
    }

    /// The small device of a setup screen. Nil on other screens, and while a stored login is
    /// restored: that shows "Signing in…" on the whole screen.
    private var setupPreview: (screen: PreviewScreen, cable: SyncCable.Plug?)? {
        if top.screen == .login && state.restoring { return nil }
        return PreviewScreen.of(top.screen, in: state)
    }

    /// The service of the selected row on Pick Your Music, whose logo shows on the right (card
    /// BM, 264), and On This Mac on its "No songs yet" screen (card CR). Nil on other screens.
    private var pickedService: MusicService? {
        if top.screen == .noSongs { return .local }  // card CR: its tile, as on Pick Your Music
        guard top.screen == .pickMusic else { return nil }
        let rows = state.rows(for: top)
        guard rows.indices.contains(top.sel), case .pickService(let service) = rows[top.sel] else { return nil }
        return service
    }

    /// The message that shows in place of the content. The song panel shows its own, inside
    /// the panel, so its cover still turns over while the album loads (CLA-46).
    private var message: Labels.Message? {
        if case .albumPanel = top.screen { return nil }
        // CLA-347: the empty Now Playing draws its own shapes, with no "Loading…".
        if top.screen.nowLoadingList != nil { return nil }
        // CLA-337: on the iPhone, a list that loads draws its row shapes (`PocketList`).
        if PocketList.drawsShapes(top, in: state) || PocketCoverFlow.drawsEmptyCovers(top, in: state) { return nil }
        return Labels.message(for: top, in: state)
    }

    @ViewBuilder private var content: some View {
        if let message {
            // CLA-372: the iPhone draws a mark and one line where the message has one.
            if state.features.messageMarks, let mark = message.mark {
                MessageMarkView(mark: mark, half: state.isHalf(top.screen),
                                label: message.body.isEmpty ? message.title : "\(message.title). \(message.body)")
            } else {
                MessageView(message: message)
            }
        } else if state.coverFlowFrame != nil || state.nowOverPanel || state.nowOverCovers {
            // Cover Flow, its song panel over it, and Now Playing when the cover flew there.
            PocketCoverFlow(state: state, input: input, landed: landedSeq == state.navSeq)
        } else if top.screen == .now || top.screen.nowLoadingList != nil {
            // CLA-347: one view for the empty Now Playing and the song that fills it, so the
            // song arrives in place (`PocketNowPlaying.arrival`).
            PocketNowPlaying(state: state, input: input)
        } else if top.screen == .about && state.platform == .phone {
            PhoneAbout(state: state)  // #1312: the iPhone's own About
        } else if top.screen == .about {
            PocketAbout(state: state)
        } else if case .license(let i) = top.screen {
            PocketLicense(state: state, index: i)
        } else if top.screen == .hello {
            // A click on the screen begins setup too (change 167).
            if state.firstRunFade {  // iPhone first run "Fade in": Hello writes once
                FirstHelloView(helloAt: state.helloAt, waiting: !state.arrived, opens: state.helloOpens)
                    .contentShape(Rectangle()).onTapGesture { input(.select) }
            } else {
                PocketHello(helloAt: state.helloAt, waiting: !state.arrived).contentShape(Rectangle()).onTapGesture { input(.select) }
            }
        } else if top.screen == .pay {
            PocketPay(state: state, input: input)  // paid flow, spec D
        } else if top.screen == .search {
            PocketSearch(state: state)  // CLA-183, card CS
        } else if top.screen == .brightness {
            PocketBrightness(level: state.brightness)  // CLA-360
        } else if case .bodyColor(let part) = top.screen {
            PocketBodyColor(color: state.custom.color(part), bar: state.bodyColorBar)  // CLA-408
        } else {
            PocketList(state: state)
        }
    }

    /// The toast (Round 15 card BD, changes 185 and 186): a dark rounded box that fits its
    /// text, at most 272 points wide, centered `bottom` points above the screen's bottom: 16,
    /// and 44 on Now Playing, over the time bar. The text wraps, with no "…". A first-time
    /// hint's tip has the same look (card BA, change 195).
    static func toast(_ text: String, bottom: CGFloat) -> some View {
        toastBox(bottom: bottom) {
            Text(text).pocketFont(Pocket.toastType).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The toast's box around any content, such as a tip with a wheel mark in its words.
    nonisolated static func toastBox<Content: View>(bottom: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .font(Pocket.toastType.font())  // the content's Texts take `Pocket.toastType` for the phone
            .foregroundStyle(.white)
            .padding(.vertical, 6)
            .padding(.horizontal, 13)
            .background {
                // The box color (#1b1f24 at 60%) over a blur of the screen behind it, with 6 point corners (card
                // BD, change 194). The mockup's blur is 10 points. SwiftUI has no material
                // with a set blur radius, so this keeps `.ultraThinMaterial`.
                ZStack {
                    Rectangle().fill(.ultraThinMaterial)
                    ToastTint()
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            }
            .frame(maxWidth: 272)  // the box fits its text inside this
            .padding(.bottom, bottom)
    }
}

/// The toast's color over its blur.
private struct ToastTint: View {
    @Environment(\.pocketPalette) private var palette
    var body: some View { palette.toastBox }
}

/// A first-time hint's tip (card BA, change 195), in the toast look, 16 points above the
/// screen's bottom. On Now Playing it sits 15 points up, in the time bar's place, and the
/// play/pause or next mark shows in white as on the wheel. It fades in over 0.4 s from
/// `from`, and out over the last 0.4 s of its 10 s. When the action is done, it goes at once.
/// A tour tip (card BA.1) waits for its press, so it does not fade out. With Reduce Motion,
/// nothing fades.
struct HintTip: View {
    let hint: Hint
    let from: Double
    /// On Now Playing, so the tip takes the time bar's place.
    var onNow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    /// CLA-305: on Now Playing the tip rides with the bottom row.
    @Environment(\.pocketMeasures.nowRowLift) private var nowRowLift

    var body: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: reduceMotion || fixedTime != nil)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from
            let words = Labels.hintTip(hint)
            PocketScreen.toastBox(bottom: Self.bottom(hint, onNow: onNow) + (onNow ? nowRowLift : 0)) {
                HStack(spacing: 4) {
                    Text(words.lead).pocketFont(Pocket.toastType)
                    if let mark = words.mark {
                        // The wheel's marks at 7 points tall.
                        IconView(mark, width: mark == .playPause ? 17.5 : 13.3, height: 7)
                        Text(words.rest).pocketFont(Pocket.toastType)
                    }
                }
            }
            .opacity(reduceMotion ? 1 : Self.opacity(at: t, ends: !hint.isTour))
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Labels.hintTip(hint).spoken)
    }

    /// The tip's bottom edge above the screen's bottom: 16 pt as a toast, 15 pt in the time
    /// bar's place. Card CE look A's menu bar label is a toast on a menu or list (Jason
    /// 15:49 JST 11-21, "match exactly"), and like Next on Now Playing.
    static func bottom(_ hint: Hint, onNow: Bool) -> CGFloat {
        hint == .menu || hint == .tourPlay || (hint == .tourMenuBar && !onNow) ? 16 : 15
    }

    /// The tip's opacity `t` seconds after it starts.
    static func opacity(at t: Double, ends: Bool = true) -> Double {
        max(0, min(1, t / 0.4, ends ? (AppState.hintTipTime - t) / 0.4 : 1))
    }
}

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

/// A screen with no list: a spinner, a title and a line of help.
struct MessageView: View {
    let message: Labels.Message
    @Environment(\.pocketPalette) private var palette

    var body: some View {
        VStack(spacing: 8) {
            if message.spinner { Spinner() }
            Text(message.title).pocketFont(14, bold: true)
            if !message.body.isEmpty {
                SharpText { b in Text(message.body).font(.helvetica(11 * b)).lineSpacing(2 * b) }
                    .foregroundStyle(palette.messageDetail)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 18)
    }
}

/// The mockup's spinner: a gray ring with a dark top quarter that turns every 0.8 s.
struct Spinner: View {
    @Environment(\.pocketPalette) private var palette
    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8
            ZStack {
                Circle().stroke(palette.spinnerRing, lineWidth: 2)
                Circle().trim(from: 0.625, to: 0.875).stroke(palette.spinnerArc, lineWidth: 2)
            }
            .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: 20, height: 20)  // with the 2 point ring: 22 points, as CSS content-box gives
        .padding(1)
        .accessibilityHidden(true)
    }
}
