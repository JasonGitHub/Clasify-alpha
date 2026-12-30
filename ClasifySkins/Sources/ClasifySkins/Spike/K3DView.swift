#if os(macOS)  // CLA-202: Mac only (the 3D device). `WheelLook` and `spinColor` are in to Shared/DeviceLook.swift.
import ClasifyCore
import MetalKit
import QuartzCore
import SwiftUI
import simd
import Synchronization

/// CLA-101: the About screen's K.3D.8 flip in true 3D. It is on in every build.
public enum K3DSpike {
    /// The device as it shows now, at 2x, with its covers, for the 3D front: its screen, and
    /// (CLA-119) the whole picture as the 2D layer. `time` pins the skin's loops to one frame;
    /// nil draws them as they are now. `wheel`: the wheel key the pointer is over or presses,
    /// so the picture is the face as it is at the swap. `color`: the color a spin shows, as the
    /// 2D device shows it (`spinColor`), or nil for the state's own.
    @MainActor public static func snapshot(
        _ state: AppState, artwork: Artwork = .none, time: Double? = nil, wheel: WheelLook? = nil, color: DeviceColor? = nil
    ) -> CGImage? {
        let wheel = wheel ?? .live
        // No drop shadow: the picture is the 2D layer of the 3D front, so its round corners stay clear.
        let skin = PocketSkin(state: state, interactive: false, pressed: wheel.pressed, hovered: wheel.hovered)
            .environment(\.artwork, artwork).environment(\.animationTime, time).environment(\.pocketDropShadow, false)
            .environment(\.spinColor, color).environment(\.pocketSnapshot, true)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 2
        return renderer.cgImage
    }
}

/// CLA-196 (the window frame test, Jason OK 01:17 JST 12-04): one line for each frame the 3D
/// view draws, while the app's test flag `frametest.on` is on. Nil, and nothing is logged, else.
public enum K3DFrameLog {
    @MainActor public static var sink: ((String) -> Void)?
    @MainActor private static var lastTick: Double?
    @MainActor private static var lastDraw: (t: Double, angle: Double)?
    /// CLA-299 (log only): when the frame test sent its last pick (`CACurrentMediaTime`), until
    /// the turn's timeline next asks for a frame.
    @MainActor public static var sentAt: Double?
    /// CLA-405 (log only): a turn's timeline got no frame for more than 100 ms, from and to when
    /// (`CACurrentMediaTime`). The frame test logs what the main thread did then (`K3DMainPhases`).
    @MainActor public static var longGap: ((Double, Double) -> Void)?

    /// CLA-299 (log only, CTO 08:12 JST 12-16): the turn's timeline asked for a frame (its body
    /// ran). Logs a gap over 75 ms between two asks while a turn runs, on the log's clock
    /// (`CACurrentMediaTime`). With no main-thread gap at the same time: nobody asked for frames.
    /// CTO 09:15 JST 12-16: also the first ask after a pick (how long SwiftUI took to get here),
    /// and each ask more than 75 ms after the last drawn frame while a turn runs, with its angle
    /// and whether it differs from the drawn one ("asked, not drawn" or nothing new to draw).
    @MainActor static func tick(turning: @autoclosure () -> Bool, angle: @autoclosure () -> Double) {
        guard let sink else { return }
        let now = CACurrentMediaTime(), turns = turning()
        if let sent = sentAt {
            sentAt = nil
            sink("firstAsk afterSend ms=\(String(format: "%.0f", (now - sent) * 1000))")
        }
        defer { lastTick = turns ? now : nil }
        if turns, let drawn = lastDraw, now - drawn.t > 0.075 {
            let a = angle()
            sink(String(format: "askNoDraw angle=%.1f drawnAngle=%.1f changed=%@ sinceDraw=%.0f",
                        a, drawn.angle, abs(a - drawn.angle) > 0.05 ? "true" : "false", (now - drawn.t) * 1000))
        }
        guard turns, let last = lastTick, now - last > 0.075 else { return }
        sink("tickGap from=\(String(format: "%.4f", last)) ms=\(String(format: "%.0f", (now - last) * 1000))")
        if now - last > 0.1 { longGap?(last, now) }
    }

    /// A frame was drawn at `angle` (only called with the log on).
    @MainActor static func drew(angle: Double) { lastDraw = (CACurrentMediaTime(), angle) }

    /// CLA-299 (log only): the steps of one draw, on the main thread. Made only with the log on;
    /// logs one line when the whole draw took over 30 ms.
    struct Steps {
        private var last = CACurrentMediaTime(), parts: [(String, Double)] = []
        mutating func lap(_ name: String) {
            let now = CACurrentMediaTime()
            parts.append((name, now - last))
            last = now
        }
        /// Codex on #954: a draw that returns early (no drawable after its wait) logs the time of
        /// the step it stopped in as "stopped".
        @MainActor func log(angle: Double) {
            let open = CACurrentMediaTime() - last
            let parts = open > 0.001 ? self.parts + [("stopped", open)] : self.parts
            let total = parts.reduce(0) { $0 + $1.1 }
            guard total > 0.03 else { return }
            let each = parts.map { "\($0.0)=\(String(format: "%.1f", $0.1 * 1000))" }.joined(separator: " ")
            sink?("drawSteps angle=\(String(format: "%.1f", angle)) total=\(String(format: "%.1f", total * 1000)) \(each)")
        }
    }
}

/// CLA-119 (build 258: the top of the turned device cut off): the room the window gets round
/// today's margins while the 3D body shows, so the body's frame is never cut at any pose. One
/// size for every turn and the take-apart, so the window does not change size while the 3D
/// body shows. From the bounding box of the parts apart at any angle with tilt ±35°, plus a
/// little: 192 pt above, 184 at the sides, 107 below today's window
/// (`K3DRoomTests` checks every pose). At rest on the front the window has no extra room.
public enum K3DRoom {
    public static let extra = EdgeInsets(top: 200, leading: 190, bottom: 110, trailing: 190)

    /// CLA-299: the box every body fits in: the widest and the tallest body.
    static let largest = CGSize(
        width: max(K3DBody.classic.width, K3DBody.nano.width), height: max(K3DBody.classic.height, K3DBody.nano.height))

    /// CLA-299 (option B, step 1): the Metal view's one size, and the body's center in it, for
    /// the most margin the window ever has (`maxMargin`: its margins and all of `extra`). The
    /// view is centered on the device, so neither changes with the window's room or the body:
    /// no frame ever waits for a new size, and no old frame shows at a moved place. Outside the
    /// window, the window cuts it.
    static func metal(_ maxMargin: EdgeInsets) -> (size: CGSize, center: CGPoint) {
        let b = largest
        return (CGSize(width: maxMargin.leading + b.width + maxMargin.trailing, height: maxMargin.top + b.height + maxMargin.bottom),
                CGPoint(x: maxMargin.leading + b.width / 2, y: maxMargin.top + b.height / 2))
    }

    /// CLA-119 (build 269): `room` with its top cut to the space between the window's top and the
    /// top of the screen's visible area (AppKit points, y up), never below 0. macOS moves a window
    /// whose top passes that line down, and the device would jump.
    public static func fit(_ room: EdgeInsets, windowTop: CGFloat, visibleTop: CGFloat) -> EdgeInsets {
        var fit = room
        fit.top = min(room.top, max(0, visibleTop - windowTop))
        return fit
    }

    /// The frame test on #578 (Jason OK 14:20 JST 12-04: the Classic cut at the window's top): a
    /// spin keeps its size, and near 90° the perspective makes the body taller (the Classic 15 pt
    /// up and 15 down). With the window at the screen's top, `fit` leaves too little room above
    /// (the Classic: 8 pt, so 7 pt cut). The scale (at most 1) that keeps the body, drawn at
    /// `scale`, within `topRoom` above the device's top: as much as the missing room needs, as
    /// the Body spin shrinks (`K3DFlip.bodyScale`). It follows the angle, so it is 1 at rest and
    /// has no step. With the full room it is 1. From the body's box, so it is on the safe side.
    @MainActor static func spinFit(_ body: K3DBody, angle: Double, lift: Double, tilt: Double, scale: Double, topRoom: Double) -> Double {
        guard let box = K3DRenderer.renderer(for: body)?.bodyBox, scale > 0 else { return 1 }
        let side = 4000.0, center = side / 2
        let m = K3DRenderer.projection(size: CGSize(width: side, height: side), center: CGPoint(x: center, y: center), depth: body.depth)
            * K3DRenderer.modelView(angle: angle, lift: lift, tilt: tilt)
        var up = 0.0  // how far the body reaches above its center, in points, at scale 1
        for i in 0..<8 {
            let c = SIMD4<Float>(i & 1 == 0 ? box.min.x : box.max.x, i & 2 == 0 ? box.min.y : box.max.y, i & 4 == 0 ? box.min.z : box.max.z, 1)
            let q = m * c
            up = max(up, center - (1 - Double(q.y / q.w)) / 2 * side)
        }
        let allowed = body.size.height / 2 + max(0, topRoom)
        return up * scale > allowed ? allowed / (up * scale) : 1
    }
}

/// CLA-122 (build 279: the device 45 pt too high for one frame as an About drag started): the
/// window and the padded content change size in different frames now and then. The hosting view
/// centred the content in the window, so for that frame the device moved by (top - bottom) / 2 =
/// (200 - 110) / 2 = 45 pt. This layout is the window's root view. It places the content by the
/// room's own split instead of the centre: `fraction` = top / (top + bottom), and leading /
/// (leading + trailing). Then the device is at the same point on the screen whichever of the
/// window and the content has its new size. `fraction` is set as the room is picked, before
/// either changes, and kept as the room goes, so the shrink uses the same split.
///
/// Sizes: a proposal of a real size (the window's content size, as the hosting view lays out)
/// takes that size, so the content is placed in the whole window. A proposal with no size
/// (ideal), 0 (min) or infinity (max) gets the content's own size, so
/// `.windowResizability(.contentSize)` still sizes the window from the content.
public struct K3DRoomAnchor: Layout {
    /// The room's split. A reference, so a layout pass reads the new split even when it still
    /// has the old content.
    public final class Fraction: Sendable {
        private let value = Mutex(CGPoint(x: 0.5, y: 0.5))
        public init() {}
        public var point: CGPoint { value.withLock { $0 } }
        /// Sets the split from `room`. A room of 0 keeps the split it had.
        public func set(_ room: EdgeInsets) {
            let width = room.leading + room.trailing, height = room.top + room.bottom
            value.withLock { point in
                if width > 0 { point.x = room.leading / width }
                if height > 0 { point.y = room.top / height }
            }
        }
    }

    let fraction: Fraction

    public init(fraction: Fraction) { self.fraction = fraction }

    /// The content's top left in `bounds`. Smaller content moves in by its share of the space
    /// left; larger content moves out by its share of the overflow.
    static func origin(in bounds: CGRect, size: CGSize, fraction: CGPoint) -> CGPoint {
        CGPoint(
            x: bounds.minX + fraction.x * (bounds.width - size.width), y: bounds.minY + fraction.y * (bounds.height - size.height))
    }

    /// A real proposed length, or the content's length for none, 0 or infinity.
    static func length(_ proposed: CGFloat?, content: CGFloat) -> CGFloat {
        guard let proposed, proposed > 0, proposed.isFinite else { return content }
        return proposed
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first?.sizeThatFits(.unspecified) else { return .zero }
        return CGSize(
            width: Self.length(proposal.width, content: content.width), height: Self.length(proposal.height, content: content.height))
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        let size = content.sizeThatFits(.unspecified)
        content.place(
            at: Self.origin(in: bounds, size: size, fraction: fraction.point), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}

extension EnvironmentValues {
    /// CLA-122: the device window's room split, set by the skin as it picks the room.
    @Entry public var roomSplit: K3DRoomAnchor.Fraction? = nil
}

/// Shows `content`, the 2D device, while the front rests flat. While the device turns or shows
/// its back, the 3D body shows in its place, over the window's margins too, with the 2D
/// device's drop shadow cast from its outline. The two hand over by angle within 2° of the resting
/// front. A click on the 3D body calls `onTap`.
///
/// The Metal view stays mounted behind the 2D device, drawn at the pose the device rests in, so
/// its frame is ready when a turn starts. Until it has shown its first frame, the 2D device
/// stays opaque (build 167 showed the desktop through the device for 2 frames at each click:
/// the Metal view was made at the click and had not drawn yet).
public struct K3DFlipView<Content: View>: View {
    let flip: K3DFlip
    let black: Bool
    /// CLA-196: the body to draw (`K3DBody.shown`): the classic, or the nano in its color.
    let shape: K3DBody
    /// CLA-196: the device's color (`AppState.shownColor`); nil: Black or Silver from `black`.
    let color: DeviceColor?
    /// The color the 2D device keeps while no spin sets it: the color it showed before a pick,
    /// until the spin for that pick is set (Jason's recording 13:10 JST 12-04: one frame in the
    /// new color first). Nil: the device's own color.
    let held: DeviceColor?
    let margin: EdgeInsets
    /// CLA-299: the most margin the window ever has, for the Metal view's one size (`K3DRoom.metal`).
    let maxMargin: EdgeInsets
    let onTap: () -> Void
    /// CLA-119: true while the 3D body may show (the device is not at rest on the front), so the
    /// window needs `K3DRoom.extra`; false once the 2D device rests on the front again.
    let onRoom: (Bool) -> Void
    let content: Content
    /// Counts the turns that ended, so the body runs again and pauses the timeline.
    @State private var settled = 0
    /// The Metal view has shown its first frame.
    @State private var ready = false
    /// CLA-196 (#577): the Metal view's last frame of `viewSize` showed the body (`K3DLayerView.onBody`).
    @State private var bodyDrawn = false
    /// CLA-299 step 2 (Codex on #875): a color change with no spin (Reduce Motion, or the device
    /// not on its front) crossfades the 2D device in `ColorPick.colorFade`; the Metal shadow, the
    /// one shadow now, fades with it from this value and time, instead of switching at once.
    @State private var shadowFade: (from: Double, start: Date)?

    public init(
        flip: K3DFlip, black: Bool, shape: K3DBody? = nil, color: DeviceColor? = nil, held: DeviceColor? = nil, margin: EdgeInsets, maxMargin: EdgeInsets,
        onTap: @escaping () -> Void, onRoom: @escaping (Bool) -> Void = { _ in }, @ViewBuilder content: () -> Content
    ) {
        self.flip = flip
        self.black = black
        self.shape = shape ?? .classic
        self.color = color
        self.held = held
        self.margin = margin
        self.maxMargin = maxMargin
        self.onTap = onTap
        self.onRoom = onRoom
        self.content = content()
    }

    public var body: some View {
        // The timeline runs only while the device turns. At rest on either side it pauses, and
        // the pose is the side it rests on. A new turn changes `flip`, which starts it again.
        // Reading `settled` makes the body run again when a turn ends.
        let resting = settled >= 0 && flip.pausesTimeline(at: .now) && shadowFade == nil  // CLA-138: runs while held
        let shadowTarget = (held ?? color ?? (self.black ? .black : .silver)) == .black
        // CTO 12-05 (frame test on #587: a re-pick in a Body spin's end fade, its next spin set a
        // frame late): while the next spin waits (`nextSpinComes`), the window keeps its room, so
        // it does not shrink to the rest size for the frames between the two spins.
        let needsRoom = !(settled >= 0 && flip.restsOnFront(at: .now)) || flip.nextSpinComes
        let canDraw = K3DFlip.canDraw  // CLA-299: read on the main actor, for `K3DShadowSource`
        TimelineView(.animation(paused: resting)) { context in
            let date = resting ? Date.distantFuture : context.date
            let _ = MainActor.assumeIsolated { K3DFrameLog.tick(turning: flip.isSpinning(at: date), angle: flip.pose(at: date).angle) }  // CLA-299, log only
            let flat = flip.flatOpacity(at: date)
            let pose = flip.pose(at: date), look = flip.look(at: date), tilt = flip.tilt(at: date), ex = flip.ex(at: date)
            // The Classic cut at the window's top (#578's frame test): a color spin shrinks as much
            // as the room above needs (`K3DRoom.spinFit`), its shadow with it (`body3D`'s `scale`).
            // Not a Body spin: its drawn body changes at 90°, so the limit would step there, and
            // `K3DFlip.bodyScale` already sizes it.
            let fit = flip.isSpinning(at: date) && !flip.isBodySpinning(at: date)
                ? K3DRoom.spinFit(flip.shape(at: date, live: shape), angle: pose.angle, lift: pose.lift, tilt: tilt, scale: look.scale, topRoom: margin.top)
                : 1
            // A spin shows the old color to 90°. CLA-196 (CTO 12-03): by color, so a nano spin
            // shows the old color's tint and picture to 90° too.
            let live = color ?? (self.black ? .black : .silver), colors = flip.colors(at: date, live: live, shape: flip.shape(at: date, live: shape))
            let black = colors.black, tints = (now: colors.tint, screen: colors.screenTint, old: colors.oldTint)
            let flatDevice = content.environment(\.spinColor, flip.colorOverride(at: date, live: live) ?? held).environment(\.reportsColor, true)
            // CLA-196: in a Body spin before 90° the 2D device is the new body already (Codex on
            // #575), so the old body's picture (the 3D front's own 2D layer) stands in for it.
            // CLA-299: the Metal view has one size, so no frame waits for a new size any more.
            // Designer 2 on #577 (af3d0c0): it also stands in until the Metal view has drawn the
            // old body (`bodyDrawn`). Without it, the new body's 2D picture showed for up to 125 ms
            // over the turning old body: two bodies, two shadows. The Metal view draws under it
            // (`visible`), so the report comes; its shadow is the one shadow (CLA-299 step 2).
            // Jason's recording 23:15 JST 12-04 (a Body pick in a spin's end fade): and while the
            // 2D device, the new body, would show at all (`flat` above 0), so it never shows
            // before 90°, not even faded.
            let waitsOld = (!bodyDrawn || flat > 0) && flip.isBodySpinning(at: date) && flip.beforeMiddle(at: date)
            let standIn = waitsOld ? flip.oldScreen.flatMap { image in flip.fromBody.map { (image: image, body: $0, black: black) } } : nil
            // CLA-299 (study of fix-series run 4, a double shadow from launch): the one place that
            // decides who draws the shadow; the 2D device and the Metal view both read only this.
            let shadowSource = K3DShadowSource.pick(ready: ready, standIn: standIn != nil, canDraw: canDraw)
            K3DHandover(
                flat: flat, ready: ready && (bodyDrawn || waitsOld), hidesUntilReady: flip.arriving, keepsInput: flip.takesInput(at: date),
                standIn: standIn, shadowSource: shadowSource, content: flatDevice
            ) { shown in
                // CLA-299 step 2 (#875 frame test, switch 14 chain): at rest the shadow is the
                // Metal view's, so it takes the color the 2D device shows: `held` between a
                // chain's spins (Silver shown, Black already picked), else the live color.
                // Never 0, as for `body3D`'s own opacity: a hidden Metal view does not draw.
                body3D(
                    angle: pose.angle, lift: pose.lift, tilt: tilt, ex: ex, scale: look.scale * fit, black: black,
                    shadowBlack: Self.shadowBlack(flip.shadowBlack(at: date, live: held ?? live), fade: flip.isSpinning(at: date) ? nil : shadowFade, at: date),
                    tints: tints, shown: shown, shadowSource: shadowSource,
                    visible: flip.bodyShows(shown: flat, at: date), standsIn: standIn != nil,
                    drawn: flip.shape(at: date, live: shape), screen: flip.shownScreen(at: date), oldScreen: flip.isBodySpinning(at: date) ? nil : flip.oldScreen)
                    .opacity(max(look.opacity, 0.001))
            }
            .offset(y: -flip.drop(at: date))
        }
        // CLA-119: the window grows as a turn starts (the 2D device still covers the first 2°)
        // and shrinks once the 2D device rests on the front again.
        .onChange(of: needsRoom, initial: true) { _, needs in onRoom(needs) }
        .onChange(of: shadowTarget) { old, _ in
            // A spin colors its own shadow (`K3DFlip.shadowBlack`); with none, fade it as the device.
            guard !flip.isSpinning(at: .now), !flip.nextSpinComes else { return }
            let now = Date.now
            // From the color shown now: a change in a running fade goes on from where it is.
            shadowFade = (Self.shadowBlack(old ? 1 : 0, fade: shadowFade, at: now), now)
        }
        .task(id: shadowFade?.start) {
            guard shadowFade != nil else { return }
            try? await Task.sleep(for: .seconds(ColorPick.colorFade + 0.05))
            if !Task.isCancelled { shadowFade = nil }
        }
        .task(id: flip.ends) {
            // When the turn ends, run the body again so the timeline pauses. A hurried short
            // arrival (change 303) ends sooner, so its end starts a new wait.
            let left = flip.ends.timeIntervalSinceNow
            guard left > 0 else { return }
            try? await Task.sleep(for: .seconds(left + 0.05))
            settled += 1
        }
    }

    /// CLA-299 step 2: the Metal shadow's color, 0 Silver to 1 Black: `target`, or during a
    /// color change with no spin, from `fade.from` to `target` over `ColorPick.colorFade`, with the
    /// 2D device's own curve (ease in and out).
    nonisolated static func shadowBlack(_ target: Double, fade: (from: Double, start: Date)?, at now: Date) -> Double {
        guard let fade else { return target }
        let t = min(1, max(0, now.timeIntervalSince(fade.start) / ColorPick.colorFade))
        let eased = t * t * (3 - 2 * t)
        return fade.from + (target - fade.from) * eased
    }

    /// The 3D body and its shadow, under the 2D device that shows with opacity `shown`.
    private func body3D(
        angle: Double, lift: Double, tilt: Double, ex: Double, scale: Double, black: Bool, shadowBlack: Double,
        tints: (now: SIMD3<Double>, screen: SIMD3<Double>, old: SIMD3<Double>), shown: Double, shadowSource: K3DShadowSource, visible: Bool, standsIn: Bool,
        drawn: K3DBody, screen: CGImage?, oldScreen: CGImage?
    ) -> some View {
        // The 3D body takes clicks only while it shows: not at rest behind the 2D device, and not
        // under the stand-in. CLA-299 step 2: its shadow shows always, also then.
        let shows = shown < 1 && !standsIn
        // CLA-196 (card DB.1 A): the frame and the center are the live body's. In a Body spin the
        // drawn body (`drawn`) is the old body to 90°, then the new one, about the same center.
        let size = shape.size
        let ready = $ready, bodyDrawn = $bodyDrawn
        // CLA-299: the Metal view's one size, laid round the live body: the room left of the
        // largest body is split evenly on each side, so the body's center is the same for every body.
        let metal = K3DRoom.metal(maxMargin)
        let dx = (K3DRoom.largest.width - size.width) / 2, dy = (K3DRoom.largest.height - size.height) / 2
        return ZStack {
            // The device's drop shadow, from the 3D body's outline. CLA-299 step 2: the renderer
            // draws it at all times, also at rest (body hidden) and under the stand-in, and the
            // 2D device never draws its own (`K3DHandover`). So one shadow shows at any time,
            // and nothing hands it over (shadow option 1, Jason 17:30 JST 11-14).
            // CLA-105 (Jason OK 17:54 JST 11-16): the shadow is the closed body's, so it fades out
            // as the device opens and back in as it closes. Open, there is none, as in the mock.
            // CLA-196 (frame test, Jason OK 12:44 JST 12-04): the renderer draws it in the body's
            // own frame (`K3DDropShadow`), so the body and its shadow always show the same pose.
            // CLA-299 (run 4 study): only once `K3DShadowSource` says so; before that the 2D
            // device draws its own, so one shadow shows also when the first frame's report is late.
            K3DMetalView(
                angle: angle, lift: lift, tilt: tilt, ex: ex, scale: scale, black: black, shape: drawn, tint: tints.now,
                screen: screen, oldScreen: oldScreen, screenTint: tints.screen, oldTint: tints.old,
                center: metal.center, viewSize: metal.size,
                shadow: shadowSource == .metal, shadowBlack: shadowBlack, visible: visible,
                onFirstFrame: { ready.wrappedValue = true },
                onBody: { bodyDrawn.wrappedValue = $0 })
                // CLA-196 (frame test run 8): the live body's size, whatever the ZStack's size.
                // In a Body spin the shadow is the drawn (old) body's, so to 90° the ZStack was
                // the old body's size, and the Metal view got that size plus the margins: 22 pt
                // too wide at x -11 (the old nano 11 pt left), or 95 pt too tall at y -47.5 (the
                // old classic 47.5 pt up, cut at the window's top), and the view drew nothing until
                // its size wait ended (the empty flash).
                // The frame is outside the negative padding: the padding gives the Metal view the
                // live body's size plus the margins. CLA-299: plus the room left of the largest
                // body, which is `K3DRoom.metal`'s size whatever the body.
                .padding(EdgeInsets(
                    top: -(maxMargin.top + dy), leading: -(maxMargin.leading + dx),
                    bottom: -(maxMargin.bottom + dy), trailing: -(maxMargin.trailing + dx)))
                .frame(width: size.width, height: size.height)
                // The window frame test: when the body goes to full opacity, against the 2D
                // device's opacity (`K3DHandover`'s log), so a commit where both change shows.
                .onChange(of: visible, initial: true) { _, visible in
                    if let sink = K3DFrameLog.sink { sink("metal visible=\(visible)") }
                }
        }
        // No fade or other animation when the shadow comes and goes: the timeline drives it.
        .transaction { $0.animation = nil }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        // At rest behind the 2D device, a click must not reach the 3D body's tap.
        .allowsHitTesting(shows)
    }
}

/// CLA-299 (study of fix-series run 4: one run in ~34 showed two shadows from launch until the
/// first window resize): who draws the device's drop shadow. Exactly one of the two draws it.
/// The Metal view's first frame is reported by its presented handler, which can come late (on
/// #577 only at the window's next resize); until then the Metal view drew its shadow under the
/// 2D device's own. Now the 2D device keeps its shadow until the report (`ready`), and the Metal
/// view draws one only after it, or while the stand-in shows: the stand-in hides the 2D device,
/// its shadow with it. With no renderer (`canDraw` false) there is no Metal view to draw one.
/// A change of source is a hand-over frame for the Metal view (`shows.shadow` changes): drawn at
/// once in the same SwiftUI update, never skipped by `K3DPresentGate`.
enum K3DShadowSource: Equatable {
    case metal, flat

    static func pick(ready: Bool, standIn: Bool, canDraw: Bool) -> K3DShadowSource {
        canDraw && (ready || standIn) ? .metal : .flat
    }
}

/// The flat 2D device over the 3D body, `flat` its opacity. The 2D device fades as one flat
/// picture: without the compositing group, SwiftUI fades each of its layers on its own, so
/// the body and bezel show through the screen and labels and the whole device dims to grey
/// mid-fade (build 166). The 3D body stays mounted behind it; `body3D` gets the opacity the
/// 2D device shows with. Until the 3D body is `ready`, the 2D device stays opaque, except while
/// the device arrives: then neither shows until the 3D body has drawn (change 288).
struct K3DHandover<Flat: View, Body3D: View>: View {
    let flat: Double
    let ready: Bool
    /// The arrival (change 288): until the 3D body is ready, nothing shows, not the 2D device.
    var hidesUntilReady = false
    /// A color spin (changes 289 and 290) or the short arrival (change 303): the hidden 2D
    /// device still takes the wheel's clicks and drags. 0.001, not 0: a view at opacity 0 takes no clicks.
    var keepsInput = false
    /// CLA-196: a picture shown opaque over the 3D body, at its size about the device's center,
    /// while the 3D body has not drawn yet. Nil: none. CLA-299 step 2: it has no shadow; the
    /// Metal view's frame (one fixed size since step 1) draws it under the stand-in.
    var standIn: (image: CGImage, body: K3DBody, black: Bool)?
    /// CLA-299: who draws the device's drop shadow (`K3DShadowSource.pick`). The Metal view, or
    /// until its first frame is reported (a late report, or no Metal device) the 2D device.
    var shadowSource = K3DShadowSource.metal
    let content: Flat
    @ViewBuilder let body3D: (Double) -> Body3D

    /// The 2D device's opacity: `flat`, or 1 while the 3D body has no frame to show. An arrival
    /// hides it then only while it is not due yet (`flat` below 1). Jason's recording on launch
    /// build 615 (one empty frame at 1.95 s on a first start): at the fade's end the 3D body stops
    /// drawing, so `ready` goes false, while the arrival still runs until its task wakes.
    static func shown(flat: Double, ready: Bool, hidesUntilReady: Bool = false) -> Double {
        ready ? flat : hidesUntilReady && flat < 1 ? 0 : 1
    }

    var body: some View {
        let shown = Self.shown(flat: flat, ready: ready, hidesUntilReady: hidesUntilReady)
        // The stand-in is the old body; the 2D device is the new one already, which may be larger
        // (the Classic round the Nano's stand-in), so it does not show under it at all.
        let flatShown = standIn == nil ? shown : 0
        content
            // CLA-299 step 2: the 3D body's renderer draws the one shadow, also at rest: the 2D
            // device's own is off once the Metal view has shown a frame.
            .environment(\.pocketDropShadow, shadowSource == .flat)
            // The shadow's black copy under the 2D device, always, so its edge pixels are as with
            // its own shadow (#875 rest pictures: the edge ring was up to 48 levels lighter). It
            // lies inside the device's compositing group, so it fades and hides with the device:
            // nothing switches at a hand-over.
            .environment(\.pocketShadowCopy, true)
            .compositingGroup()
            .opacity(keepsInput ? max(flatShown, 0.001) : flatShown)
            .allowsHitTesting(flatShown >= 1 || keepsInput)
            .background { body3D(shown) }
            .overlay {
                if let standIn {
                    // CLA-299 step 2: no shadow of its own; the Metal view's shows under it.
                    Image(decorative: standIn.image, scale: 2).resizable()
                    .frame(width: standIn.body.size.width, height: standIn.body.size.height)
                    .allowsHitTesting(false)
                }
            }
            // CLA-196 (frame test run 9: the device gone at rest after a Body spin): the frame
            // test logs each change of the 2D device's opacity.
            .onChange(of: shown) { _, shown in
                if let sink = K3DFrameLog.sink { sink("handover shown=\(String(format: "%.3f", shown)) flat=\(String(format: "%.3f", flat)) ready=\(ready)") }
            }
            .onChange(of: standIn != nil) { _, stands in
                if let sink = K3DFrameLog.sink { sink("handover standIn=\(stands)") }
            }
    }
}

/// The Metal view, drawn on demand: SwiftUI's timeline asks for each frame.
struct K3DMetalView: NSViewRepresentable {
    let angle: Double, lift: Double
    /// Change 307: the tilt toward the viewer while the About drag holds the device, in degrees.
    var tilt = 0.0
    /// CLA-105: how far apart the parts are, 0 closed to 1 apart.
    var ex = 0.0
    /// The body's size on screen about the device's center: 1, or less while it arrives.
    var scale = 1.0
    let black: Bool
    /// CLA-196: the body: its shape picks the renderer, its tint colors it.
    var shape = K3DBody.classic
    /// CLA-196: the tint now (a spin's old color's to 90°), and the tints of the pictures' colors.
    var tint: SIMD3<Double>?
    let screen: CGImage?
    var oldScreen: CGImage?
    var screenTint: SIMD3<Double>?, oldTint: SIMD3<Double>?
    /// The device's center in the view, in points from the top left.
    let center: CGPoint
    /// CLA-138: the view's size once SwiftUI lays it out for `center`. CLA-299: one size (`K3DRoom.metal`).
    let viewSize: CGSize
    /// CLA-196: the drop shadow shows (the 2D device's own is off).
    var shadow = false
    /// CLA-196 (#577): the drop shadow's color, 0 Silver to 1 Black (`K3DFlip.shadowBlack`).
    var shadowBlack = 0.0
    /// At rest behind the opaque 2D device, the 3D body must not show round its edge or through
    /// its shadow. The renderer draws it clear then (`K3DPose.hidden`), and the view still draws
    /// and presents, so its first frame (and `ready`) comes, and the shadow can show alone.
    /// CLA-138: during a Cmd turn's settle it shows already, under the opaque 2D device
    /// (`K3DFlip.bodyShows`), so a frame at the new size is on screen before the 2D device goes.
    var visible = true
    /// Called once, on the main actor, when the view's first frame is on screen.
    let onFirstFrame: @MainActor () -> Void
    /// CLA-196 (#577): called on the main actor when a frame of `viewSize` that shows the body,
    /// or one that does not, follows one that did not (or did).
    var onBody: @MainActor (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> K3DLayerView {
        let view = K3DLayerView()
        view.firstFrame = onFirstFrame
        view.onBody = onBody
        return view
    }

    func updateNSView(_ view: K3DLayerView, context: Context) {
        let pose = K3DPose(
            angle: angle, lift: lift, tilt: tilt, ex: ex, black: black, tint: tint ?? shape.tint, scale: scale, shadow: shadow, hidden: !visible,
            shadowBlack: shadowBlack)
        // Draw only when the picture changes: the view stays mounted while the device rests.
        guard pose != view.pose || screen !== view.screen || oldScreen !== view.oldScreen || center != view.deviceCenter
              || screenTint != view.screenTint || oldTint != view.oldTint
              || viewSize != view.expectedSize || shape.front != view.shape.front || !view.drewOnce else { return }
        // CLA-299 (CTO, run 4 study): a frame that changes who draws the shadow must come now.
        let sourceChanges = pose.shadow != view.pose.shadow
        view.expectedSize = viewSize
        view.shape = shape
        (view.screenTint, view.oldTint) = (screenTint ?? shape.tint, oldTint ?? shape.tint)
        view.pose = pose
        view.screen = screen
        view.oldScreen = oldScreen
        view.deviceCenter = center
        // CLA-132 (build 323: a pale box round the body in a fast Cmd drag): the frame is drawn
        // now, in this SwiftUI update, so it shows in the same transaction as the 2D device's
        // change. Marked for display only, it was drawn in the next display pass, one frame late.
        // Once per changed input: the guard above returns when nothing drawn changed. When
        // nothing could be drawn yet (no size, or not the size `center` is for: CLA-138), the
        // next display pass draws it.
        if !pose.hidden && !view.reportedBody { view.expectBody() }
        if !view.drawNow() {
            view.needsDisplay = true
            // Log only: the shadow's new source draws one display pass late (a frame with none or two).
            if sourceChanges, let sink = K3DFrameLog.sink { sink("shadow source frame drew nothing shadow=\(pose.shadow)") }
        }
    }
}

/// What the renderer draws: the turn, the push back, and the color.
struct K3DPose: Equatable {
    var angle = 0.0, lift = 0.0
    /// Change 307: the pitch, in degrees (k3d_src3.js `tilt`).
    var tilt = 0.0
    /// CLA-105 Take apart: 0 closed, 1 apart. Above 0 the renderer draws the parts too.
    var ex = 0.0
    var black = false
    /// CLA-196: the nano's tint, or nil for the renderer's own body's.
    var tint: SIMD3<Double>?
    /// The size on screen about the device's center (change 288). It scales the projection only,
    /// so the light on the body does not change.
    var scale = 1.0
    /// CLA-196: the drop shadow shows (`K3DDropShadow`), and the body itself does not.
    var shadow = false, hidden = false
    /// CLA-196 (#577): the drop shadow's color, 0 Silver to 1 Black; nil: `black`'s.
    var shadowBlack: Double?
}

/// CLA-299 (frame test on #875: a Body spin never seen, the main thread 0.86 s in
/// `currentDrawable`): with `presentsWithTransaction` a drawable comes back only after a committed
/// transaction has shown the frame after it. A second draw in the same, not yet committed
/// transaction could find all 3 drawables in use and wait for `nextDrawable`'s 1 s timeout, as the
/// commit that frees one cannot run meanwhile. So while a presented frame waits for its commit, a
/// draw of the same kind is skipped and drawn once the commit is done. A hand-over frame (it shows
/// or stops showing the body or the shadow, draws at a new place or size, or ends a turn at 0
/// degrees, CLA-405) is always drawn: it must come in the same transaction as the SwiftUI change it
/// goes with (CLA-196, CLA-138).
struct K3DPresentGate: Equatable {
    /// A presented frame waits for its transaction's commit: the number of that present.
    private(set) var pending: Int?
    /// A draw was skipped: draw again once the commit is done.
    private(set) var redraw = false
    private var count = 0

    /// The presents still in the uncommitted transaction: each holds one of the view's 3
    /// drawables until the commit.
    private(set) var waiting = 0

    /// Whether a frame may take a drawable now. A hand-over frame always may. Fix-series run 6
    /// (TURN_LATE): a spin's first turned frame (`spinStart`) may while fewer than 2 presents
    /// wait, so it takes at most the second drawable and the block on the third cannot come back.
    mutating func mayDraw(handover: Bool, spinStart: Bool = false) -> Bool {
        guard pending != nil, !handover, !(spinStart && waiting < 2) else { return true }
        redraw = true
        return false
    }

    /// A frame was presented in the current transaction. Returns its number for `committed(_:)`.
    mutating func presented() -> Int {
        count += 1
        waiting += 1
        pending = count
        return count
    }

    /// The transaction of present `number` committed, or its safety timer ran. A later present's
    /// number keeps its own wait. Returns true when a skipped frame must be drawn now.
    mutating func committed(_ number: Int) -> Bool {
        guard pending == number else { return false }
        pending = nil
        waiting = 0  // one commit ends every present of its transaction
        defer { redraw = false }
        return redraw
    }

    /// The longest a present keeps the gate shut if no commit is reported (the view left its
    /// window, or Core Animation ran no completion): a stuck gate would freeze the device.
    static let safety = 0.1
}

final class K3DLayerView: MTKView {
    var pose = K3DPose()
    /// CLA-196: the body drawn; its shape picks the renderer.
    var shape = K3DBody.classic
    /// CLA-196: the tints of `screen`'s and `oldScreen`'s colors (nil: the body's).
    var screenTint: SIMD3<Double>?, oldTint: SIMD3<Double>?
    var screen: CGImage?
    /// CLA-119: the old color's picture during a color spin.
    var oldScreen: CGImage?
    var deviceCenter = CGPoint.zero
    /// CLA-138 (build 330: a second, flat device front 190 pt right and 124 pt down for one frame
    /// as the first Cmd turn started): a frame drawn for a center the view's size is not for put
    /// the body at the wrong place. CLA-299: the view has one size now (`K3DRoom.metal`), set once,
    /// so this is only the size it waits for before its first layout.
    var expectedSize = CGSize.zero
    /// Within 1.5 pt of `expected` in both directions: SwiftUI rounds frames to whole pixels.
    nonisolated static func fits(_ size: CGSize, _ expected: CGSize) -> Bool {
        abs(size.width - expected.width) < 1.5 && abs(size.height - expected.height) < 1.5
    }
    /// Called once when the first frame is on screen, then cleared.
    var firstFrame: (@MainActor () -> Void)?
    /// A frame was drawn.
    private(set) var drewOnce = false

    init() {
        super.init(frame: .zero, device: K3DRenderer.shared?.device)
        isPaused = true
        enableSetNeedsDisplay = true
        colorPixelFormat = .bgra8Unorm  // the mock writes its colors as they are, like a canvas
        // CLA-119: the scene is drawn at 2x in the renderer's own targets, then filtered into
        // the drawable, so the drawable needs no samples and no depth.
        depthStencilPixelFormat = .invalid
        sampleCount = 1
        framebufferOnly = true
        clearColor = MTLClearColorMake(0, 0, 0, 0)
        colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer?.isOpaque = false
        // CLA-119 (build 269: pale strips beside the body edge-on in a color spin): the frame
        // shows in the same Core Animation commit as SwiftUI's views, so the body and
        // `K3DShadow` are at the same angle. Presented on its own, the drawable came about one
        // frame late: 4.3° in a 1.4 s spin, a cut 24 pt wider than the body at 90°.
        presentsWithTransaction = true
        // CLA-119 (build 269: the device 1.8x too big for one frame as a turn started): the window's
        // room makes this view larger. Its last frame must never be stretched to the new size.
        // A frame of the new size comes in the same transaction (`setFrameSize`).
        layer?.contentsGravity = .center
    }

    /// A new size draws a new frame, at the new size and center, in the same transaction.
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.isOpaque = false
        layer?.contentsGravity = .center
    }

    /// Clicks go through to SwiftUI, which turns the device back.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let renderer = K3DRenderer.renderer(for: shape) else { return }
        // CLA-299: before its first layout at its one size, the view draws nothing; the layout
        // draws the first frame (`setFrameSize`).
        guard Self.fits(bounds.size, expectedSize) else {
            if let sink = K3DFrameLog.sink { sink(frameLine(center: nil, drew: false)) }
            return
        }
        let center = deviceCenter
        let drew = renderer.draw(in: self, pose: pose, center: center)
        if drew {
            drewLast = true
            drewOnce = true
            setOpacity(Self.opacity(for: pose))
        }
        preparePrintsIfNeeded(renderer)
        if let sink = K3DFrameLog.sink {
            if drew { K3DFrameLog.drew(angle: pose.angle) }  // CLA-299, log only
            sink(frameLine(center: center, drew: drew))
        }
    }

    /// CLA-196 (frame test on #715: a copy of the device 31 pt up for one frame as the window
    /// shrank): under load the screen can show a SwiftUI change one frame before the Metal frame
    /// of the same update, so the layer shows its last frame, of the old size and centered.
    /// A frame that shows neither the body nor its shadow (at rest behind the opaque 2D device)
    /// shows nothing, so the layer stays at 0.001 then (not 0: the view still presents its frames),
    /// and a late or old frame can never show. 1 only for a frame that shows the body or the shadow.
    nonisolated static func opacity(for pose: K3DPose) -> Float {
        pose.hidden && !pose.shadow ? 0.001 : 1
    }

    /// The layer's opacity, in the current transaction with no animation.
    private func setOpacity(_ opacity: Float) {
        guard let layer, layer.opacity != opacity else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = opacity
        CATransaction.commit()
    }

    /// CLA-196: the frame test's line: the body, the pose, the view's real and expected size, the
    /// center asked for and the one drawn, and where they are in the window and on the screen.
    private func frameLine(center: CGPoint?, drew: Bool) -> String {
        func f(_ v: Double) -> String { String(format: "%.1f", v) }
        let inWindow = convert(bounds, to: nil), frame = window?.frame ?? .zero
        // The drawn center on the screen, y down from the top of the window's screen, in points.
        let screenTop = window?.screen?.frame.maxY ?? 0
        let onScreen = center.map { c in
            "\(f(frame.minX + inWindow.minX + c.x)),\(f(screenTop - (frame.minY + inWindow.maxY - c.y)))"
        } ?? "none"
        return "draw body=\(shape.front) angle=\(f(pose.angle)) scale=\(String(format: "%.3f", pose.scale)) drew=\(drew)"
            + " bounds=\(f(bounds.width))x\(f(bounds.height)) expected=\(f(expectedSize.width))x\(f(expectedSize.height))"
            + " asked=\(f(deviceCenter.x)),\(f(deviceCenter.y)) center=\(center.map { "\(f($0.x)),\(f($0.y))" } ?? "clear")"
            + " inWindow=\(f(inWindow.minX)),\(f(inWindow.minY)) window=\(f(frame.minX)),\(f(frame.minY)),\(f(frame.width))x\(f(frame.height))"
            + " screen=\(onScreen) screenTop=\(f(screenTop)) shadow=\(pose.shadow) hidden=\(pose.hidden)"
    }

    /// The last `draw(_:)` drew a frame.
    private var drewLast = false
    /// CLA-196: what the last frame drawn showed: the body, and the drop shadow.
    var drawnShows = (body: false, shadow: false)
    /// CLA-299: the center and size of the last frame drawn (a new one is a hand-over frame).
    var drawnPlace: (center: CGPoint?, size: CGSize) = (nil, .zero)
    /// CLA-299 (fix-series run 6): the angle of the last frame drawn; a frame that leaves angle 0
    /// starts a spin.
    var drawnAngle = 0.0
    /// CLA-405: the tilt of the last frame drawn, in degrees.
    var drawnTilt = 0.0
    /// CLA-299: skips a draw while a presented frame waits for its commit (`K3DPresentGate`).
    private(set) var presentGate = K3DPresentGate()

    /// CLA-299: whether a frame may take a drawable now; a skipped one is drawn after the commit.
    func mayTakeDrawable(handover: Bool, spinStart: Bool = false) -> Bool {
        let may = presentGate.mayDraw(handover: handover, spinStart: spinStart)
        if !may, let sink = K3DFrameLog.sink {
            sink(String(format: "draw skipped angle=%.1f%@ (a frame waits for its commit)", pose.angle, spinStart ? " spin start, 2 wait" : ""))
        }
        return may
    }

    /// CLA-299: a frame was presented in the current transaction. Its commit, or at the latest
    /// `K3DPresentGate.safety` later, opens the gate again.
    func presentedInTransaction() {
        let number = presentGate.presented()
        // Right after Core Animation commits the main thread's transaction: a one-shot run loop
        // observer ordered just after Core Animation's own commit observer. That order (2000000)
        // is what macOS does today; Apple does not document it as a contract. If it ran after ours on some macOS, the gate would open one
        // turn early, before the commit: a draw then could wait for a drawable as before this
        // gate (logged as "draw wait currentDrawable"), but never show a mismatched frame, as a
        // hand-over frame is never skipped. If the observer never ran, the timer opens the gate
        // up to `K3DPresentGate.safety` late: the skipped frame (same kind) comes that much later.
        // The frame test logs which one opened the gate ("gate open via").
        let handler = Self.commitHandler(for: self, number: number)
        let observer = CFRunLoopObserverCreateWithHandler(
            nil, CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.exit.rawValue, false, 2_000_001
        ) { _, _ in handler() }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        DispatchQueue.main.asyncAfter(deadline: .now() + K3DPresentGate.safety) { [weak self] in self?.presentCommitted(number, via: "timer") }
    }

    /// Made outside the main actor, as `K3DRenderer.presentedHandler`: the run loop observer calls it.
    nonisolated static func commitHandler(for view: K3DLayerView, number: Int) -> @Sendable () -> Void {
        { [weak view] in
            // Core Animation commits the main thread's transaction on the main thread: open the
            // gate at once there, so the skipped frame comes in the next display pass.
            if Thread.isMainThread {
                MainActor.assumeIsolated { view?.presentCommitted(number, via: "observer") }
            } else {
                Task { @MainActor in view?.presentCommitted(number, via: "observer off main") }
            }
        }
    }

    func presentCommitted(_ number: Int, via: String) {
        let opens = presentGate.pending == number
        let redraw = presentGate.committed(number)
        if redraw { needsDisplay = true }
        // Frame test: every opening by the timer, and each one by the observer that ends a skip.
        if opens, via != "observer" || redraw, let sink = K3DFrameLog.sink { sink("gate open via \(via) redraw=\(redraw)") }
    }

    /// Draws and presents one frame now, in the current transaction, through MTKView's own
    /// `draw()`: it gives the frame a new drawable and lets go of it after the draw, as in a
    /// display pass. Returns false when it drew nothing. It changes no SwiftUI state: the first
    /// frame's call and the prints' redraw come later, from their own tasks.
    func drawNow() -> Bool {
        drewLast = false
        draw()
        return drewLast
    }

    private func preparePrintsIfNeeded(_ renderer: K3DRenderer) {
        // CLA-105: apart before the prints are bound, the parts show plain. Draw again once
        // they are, as the device may rest and SwiftUI then asks for no new frame.
        if pose.ex > 0, !renderer.printsReady, !waitsForPrints {
            waitsForPrints = true
            let task = renderer.preparePrints()
            Task { [weak self] in
                await task.value
                guard let self else { return }
                self.waitsForPrints = false
                if renderer.printsReady { self.needsDisplay = true }
            }
        }
    }

    /// A redraw waits for the prints.
    private var waitsForPrints = false

    /// CLA-196 (#577): called when a frame of `expectedSize` shows the body and the last one
    /// reported did not, or the other way round. The 2D device waits for it before it goes.
    var onBody: (@MainActor (Bool) -> Void)?
    /// The last value reported to `onBody`.
    private(set) var reportedBody = false
    /// The renderer calls this after it drew a frame of `expectedSize`, which `shows` the body or not.
    func bodyFrameDrawn(_ shows: Bool) {
        guard shows != reportedBody else { return }
        reportedBody = shows
        if let sink = K3DFrameLog.sink { sink("body drawn=\(shows)") }
        onBody?(shows)
    }
    /// The safety net (CTO 12-04): a frame with the body that is asked for and not reported in
    /// `bodyTimeout` (the Metal view failed or is off screen) lets the 2D device go anyway, so it
    /// never stays stuck. One timer at a time, from the first request.
    private var waitsForBody = false
    static let bodyTimeout = 0.3
    func expectBody() {
        guard !waitsForBody else { return }
        waitsForBody = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.bodyTimeout) { [weak self] in
            guard let self else { return }
            self.waitsForBody = false
            guard !self.pose.hidden, !self.reportedBody else { return }
            if let sink = K3DFrameLog.sink { sink("body drawn timeout") }
            self.reportedBody = true
            self.onBody?(true)
        }
    }
    /// The renderer calls this when a frame drawn while `firstFrame` was set is on screen.
    func firstFrameShown() {
        let call = firstFrame
        firstFrame = nil
        if call != nil, let sink = K3DFrameLog.sink, let asks = firstAsks {
            // CLA-299 (run 4 study, log only): how late the first frame's report came, against the
            // first and the last frame that waited for it (the log's clock, `CACurrentMediaTime`).
            let now = CACurrentMediaTime()
            sink(String(format: "firstFrameShown frames=%d sinceFirst=%.0f sinceLast=%.0f body=%@ shadow=%@",
                        asks.count, (now - asks.first) * 1000, (now - asks.last) * 1000,
                        asks.shows.body ? "true" : "false", asks.shows.shadow ? "true" : "false"))
        }
        firstAsks = nil
        call?()
    }
    /// CLA-299 (log only): the frames drawn with a presented handler for the first frame: how
    /// many, when the first and the last were committed, and what the first showed.
    private var firstAsks: (count: Int, first: Double, last: Double, shows: (body: Bool, shadow: Bool))?
    func firstFrameAsked(shows: (body: Bool, shadow: Bool)) {
        let now = CACurrentMediaTime()
        if let asks = firstAsks {
            firstAsks = (asks.count + 1, asks.first, now, asks.shows)
        } else {
            firstAsks = (1, now, now, shows)
            if let sink = K3DFrameLog.sink {
                sink("firstFrame asked body=\(shows.body) shadow=\(shows.shadow)")
            }
        }
    }
}

#endif
