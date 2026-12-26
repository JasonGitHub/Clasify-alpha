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

/// The mesh, textures and pipeline, made once.
@MainActor final class K3DRenderer {
    /// The classic's renderer.
    static var shared: K3DRenderer? { renderer(for: .classic) }
    /// CLA-196: one renderer for each body's shape, the classic and the nano, made at the first
    /// use and kept. The nano's color is the pose's tint, so a color change compiles nothing.
    private static var made: [String: K3DRenderer?] = [:]
    /// CLA-196: the renderers being made off the main thread (`prepare`), by body.
    private static var preparing: Set<String> = []
    /// CLA-196 (frame test on #575: the first Body spin 0.95 s late on CI): makes `body`'s
    /// renderer with its parts (shaders, mesh, textures) made off the main thread. On the main
    /// thread only the small rest and one warm-up frame are left. A spin that needs the
    /// renderer before it is ready makes it at once, as before.
    static func prepare(_ body: K3DBody) {
        let key = body.front
        guard made[key] == nil, !preparing.contains(key) else { return }
        preparing.insert(key)
        Task {
            let start = Date.now
            let parts = await Task.detached(priority: .userInitiated) { K3DRendererParts(body: body, literalTint: nil) }.value
            preparing.remove(key)
            guard made[key] == nil else { return }  // a spin made it meanwhile
            let ready = Date.now
            made[key] = parts.map { K3DRenderer(body: body, parts: $0) }
            if let sink = K3DFrameLog.sink {
                sink("renderer body=\(key) prepared: off the main thread \(Int(ready.timeIntervalSince(start) * 1000)) ms, on it \(Int(Date.now.timeIntervalSince(ready) * 1000)) ms")
            }
        }
    }

    static func renderer(for body: K3DBody) -> K3DRenderer? {
        if let renderer = made[body.front] { return renderer }
        let start = Date.now
        let renderer = K3DRenderer(body: body)
        made[body.front] = renderer
        // CLA-196 (frame test run 9: the first Body spin started 1.3 s late): the cost of a body's renderer.
        if let sink = K3DFrameLog.sink { sink("renderer body=\(body.front) made in \(Int(Date.now.timeIntervalSince(start) * 1000)) ms") }
        return renderer
    }
    /// CLA-196: the body this renderer draws. Only the classic shows in the app; another body is
    /// drawn closed, with no screen picture (`image(_:screen:size:scale:)` with no screen).
    let body: K3DBody
    nonisolated static let samples = 4
    /// CLA-119: the scene is drawn at twice the screen's pixels and filtered down 2:1, as the
    /// mock's canvas (k3d_src3.js lines 7-9: the canvas at 2x, the browser scales it down).
    /// MSAA smooths only the outline; the shader's own edges, text and the steel need the
    /// extra pixels.
    nonisolated static let supersample = 2
    /// The mock's camera: the eye 2600 pt from the body's center, near 500, far 3000.
    static let distance: Float = 2600, near: Float = 500, far: Float = 3000

    let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let pipeline: any MTLRenderPipelineState
    private let depth: any MTLDepthStencilState
    /// Take apart: the window glass, blended over the parts with no depth write (the mock's pass 1).
    private let glassPipeline: any MTLRenderPipelineState
    private let glassDepth: any MTLDepthStencilState
    /// CLA-150 PR 4 (K.3D.12 item 5): the lamp's shadow map pass: each point's distance to the
    /// lamp, one sample, no culling (the mock's `shadowPass`).
    private let shadowPipeline: any MTLRenderPipelineState
    /// The lamp's map and its depth, made at the first apart frame and freed when the device is
    /// closed again (with the prints). About 16 MB; the depth lives in tile memory where it can.
    private var shadowMap: (color: any MTLTexture, depth: any MTLTexture)?
    /// The real shadow on the inside parts. Off: they keep their painted shadows (K.3D.11).
    /// For tests, and the fallback if the pass is too slow.
    var realShadows = true
    /// CLA-119: the 2:1 filter into the screen's pixels.
    private let downPipeline: any MTLRenderPipelineState
    /// CLA-196: the drop shadow, drawn in each frame under the body.
    private let dropShadow: K3DDropShadow
    private let vertices: any MTLBuffer, indices: any MTLBuffer
    /// CLA-119: the closed body's outer points, for the shadow's cut (`K3DShadow.cut`).
    let outerPoints: [SIMD3<Double>]
    /// The body's box in its own points, closed and with the take-apart parts at every `ex`.
    private let closedBox: (min: SIMD3<Float>, max: SIMD3<Float>), apartBox: (min: SIMD3<Float>, max: SIMD3<Float>)
    /// The closed body's box, for `K3DRoom.spinFit`.
    var bodyBox: (min: SIMD3<Float>, max: SIMD3<Float>) { closedBox }
    /// The 2x scene targets, kept while big enough.
    private var targets: (color: any MTLTexture, resolved: any MTLTexture, depth: any MTLTexture)?
    private let closedIndexCount: Int, indexCount: Int
    private let front: any MTLTexture, back: any MTLTexture
    private let linear: any MTLSamplerState, nearest: any MTLSamplerState
    /// The 2:1 filter's sampler: linear, no mipmaps.
    private let filterSampler: any MTLSamplerState
    /// The screen picture now in the front texture.
    private var frontScreen: CGImage?
    /// CLA-119, the mock's 2D layer (`t2`): the whole 2D device as `frontScreen` shows it, and
    /// whether that picture is Black. Nil: no picture, the front is 3D only.
    private let flat: any MTLTexture
    private var flatBlack: Bool?
    /// CLA-196: the tint of each 2D layer's color, so a nano spin picks its picture by color.
    private var flatTint: SIMD3<Double>?, oldTint: SIMD3<Double>?
    /// CLA-119: the old color's picture in a color spin (`K3DFlip.oldScreen`), the 2D device as it
    /// shows to 90°, so the spin starts from the 2D device with no step.
    private let oldFlat: any MTLTexture
    private var oldScreen: CGImage?, oldBlack: Bool?
    /// CLA-196 (Jason 12-04: the small device on Pick Your Color took a wrong color before 90°):
    /// the front texture with the old color's picture in its LCD. With `oldFlat` the 3D front
    /// reads the old picture everywhere to 90°: the 2D layer adds only the 3D light's change on
    /// the LCD, and that change was read from the new picture (Silver to Pink made it mint).
    private let oldFront: any MTLTexture
    /// CLA-119: the 2D layer fades out over the first part of the take-apart (`ex` 0 to this).
    nonisolated static let exFade = 0.05
    /// The 2D picture's sampler: nearest when magnified, so at 0° each pixel is the picture's own.
    private let flatSampler: any MTLSamplerState
    /// CLA-105 B3: the parts' printed textures (`K3DPrints`: tl, tp, tq). Drawn off the main
    /// actor when the device starts to come apart (`preparePrints`); until they are ready the
    /// parts show their plain colors. About 70 MB with mipmaps, so they are released when the
    /// device is closed again.
    private var prints: [any MTLTexture]?
    private var printsTask: Task<Void, Never>?
    /// Whether a frame with the parts apart was drawn since the device was last closed.
    private var wasApart = false
    /// Whether the printed textures are bound to the take-apart frames.
    var printsReady: Bool { prints != nil }
    /// The front texture's bytes as bundled, read once: a turn's new screen goes into a copy.
    private let frontBytes: [UInt8]

    struct Uniforms {
        var mv: simd_float4x4
        var pr: simd_float4x4
        var blk: Float
        /// CLA-105: how far apart the parts are, and the pass (0, or 1 for the window glass).
        var ex: Float = 0
        var pass: Float = 0
        /// CLA-119: 1 when the front shows the 2D layer.
        var flat: Float = 0
        /// CLA-105 B3: 1 when the printed textures are bound; 0 draws each part's plain color.
        var prints: Float = 0
        /// CLA-150 PR 4: 1 when the lamp's map is bound for the inside parts; `shPass` 1 in the
        /// pass that draws it. `lvp`: the lamp's camera. `lp`: the lamp, and the map's far distance.
        var shadow: Float = 0
        var shPass: Float = 0
        var lvp = matrix_identity_float4x4
        var lp = SIMD4<Float>(0, 0, 0, 1)
        /// CLA-196: the body's tint (xyz), so one nano renderer draws every nano color.
        var tint = SIMD4<Float>(0.995, 0.997, 1, 0)
    }

    /// The mock's shadow map: 2048 pixels square (SHN), read 1.5 pixels apart (uShT).
    nonisolated static let shadowSize = 2048
    nonisolated static let shadowTexel = 1.5 / Double(shadowSize)

    /// CLA-105: closed, only the closed device draws, in one pass with back faces culled, as
    /// before. Apart, every part draws; from `ex` .001 their back faces too, and from .0005 the
    /// window glass in a second pass (the mock's `draw`). CLA-150 PR 4: from .0005 too, the
    /// lamp's shadow map is drawn first. Closed, there is no shadow pass.
    nonisolated static func passes(ex: Float) -> (all: Bool, cull: Bool, glass: Bool, shadow: Bool) {
        (ex > 0, ex <= 0.001, ex > 0.0005, ex > 0.0005)
    }

    /// CLA-150 PR 4: the lamp's camera, as the mock's `shadowPass` with the lamp not locked to
    /// the device (`uLock` 0): from the lamp (`K3DShader`'s `lamp`) to the device's center, a
    /// perspective that holds the device (near d - 700, far d + 700, 500 pt round the center).
    /// The mock's matrix is WebGL's (depth -1 to 1); Metal's depth runs 0 to 1, so z is halved.
    /// `far`: the map's far distance, the mock's uShF.
    static func lampCamera(lift: Double) -> (lvp: simd_float4x4, lamp: SIMD3<Float>, far: Float) {
        let c = SIMD3<Double>(0, 0, -Double(distance) - lift)
        let l = SIMD3<Double>(-350, 800, Double(K3DMesh.depth / 2) + 1000 - Double(distance))
        let d = simd_length(c - l), f = (c - l) / d
        let up = abs(f.y) > 0.95 ? SIMD3<Double>(1, 0, 0) : SIMD3<Double>(0, 1, 0)
        let sx = simd_normalize(simd_cross(f, up)), uy = simd_cross(sx, f)
        let view = simd_double4x4(columns: (
            SIMD4(sx.x, uy.x, -f.x, 0), SIMD4(sx.y, uy.y, -f.y, 0), SIMD4(sx.z, uy.z, -f.z, 0),
            SIMD4(-simd_dot(sx, l), -simd_dot(uy, l), simd_dot(f, l), 1)))
        let n = max(50, d - 700), fa = d + 700, t = d / 500
        let lens = simd_double4x4(columns: (
            SIMD4(t, 0, 0, 0), SIMD4(0, t, 0, 0), SIMD4(0, 0, (fa + n) / (n - fa), -1), SIMD4(0, 0, 2 * fa * n / (n - fa), 0)))
        let half = simd_double4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 0.5, 0), SIMD4(0, 0, 0.5, 1)))
        let m = half * lens * view
        func float(_ v: SIMD4<Double>) -> SIMD4<Float> { SIMD4<Float>(Float(v.x), Float(v.y), Float(v.z), Float(v.w)) }
        let lvp = simd_float4x4(columns: (float(m.columns.0), float(m.columns.1), float(m.columns.2), float(m.columns.3)))
        return (lvp, SIMD3<Float>(Float(l.x), Float(l.y), Float(l.z)), Float(fa + 100))
    }

    /// `literalTint`: the tint as a constant in the source, as before CLA-196's uniform (tests only).
    convenience init?(body: K3DBody = .classic, literalTint: Bool = false) {
        guard let parts = K3DRendererParts(body: body, literalTint: literalTint ? body.tint : nil) else { return nil }
        self.init(body: body, parts: parts)
    }

    /// CLA-196: a renderer from its parts, made here or off the main thread (`prepare`).
    init(body: K3DBody, parts p: K3DRendererParts) {
        self.body = body
        device = p.device
        queue = p.queue
        pipeline = p.pipeline
        depth = p.depth
        glassPipeline = p.glassPipeline
        glassDepth = p.glassDepth
        downPipeline = p.downPipeline
        dropShadow = K3DDropShadow(p)
        shadowPipeline = p.shadowPipeline
        closedBox = p.closedBox
        apartBox = p.apartBox
        vertices = p.vertices
        outerPoints = p.outerPoints
        indices = p.indices
        closedIndexCount = p.closedIndexCount
        indexCount = p.indexCount
        front = p.front
        frontBytes = p.frontBytes
        back = p.back
        linear = p.linear
        nearest = p.nearest
        filterSampler = p.filterSampler
        flat = p.flat
        oldFlat = p.oldFlat
        oldFront = p.oldFront
        flatSampler = p.flatSampler
        // Warm-up: one frame of the back, off screen, when the view is mounted. In build 194 the
        // first turn repeated a frame near edge-on, where the back first shows. The likely cause
        // is first-use work for the back texture and its shader path, so it is done here.
        _ = image(K3DPose(angle: 180), screen: nil, size: CGSize(width: body.width, height: body.height), scale: 1)
    }

    /// The shaders and the pipeline. Internal so a test can check that the shaders compile.
    /// `blend`: the window glass pass, as the mock's blendFuncSeparate(SRC_ALPHA,
    /// ONE_MINUS_SRC_ALPHA, ONE, ONE_MINUS_SRC_ALPHA).
    nonisolated static func makeLibrary(_ device: any MTLDevice, body: K3DBody = .classic, literalTint: SIMD3<Double>? = nil) throws -> any MTLLibrary {
        try device.makeLibrary(source: K3DShader.shader(for: body, literalTint: literalTint), options: nil)
    }

    nonisolated static func makePipeline(_ library: any MTLLibrary, blend: Bool = false) throws -> any MTLRenderPipelineState {
        let device = library.device
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "k3dVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "k3dFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        if blend {
            let color = descriptor.colorAttachments[0]!
            color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = .sourceAlpha
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.sourceAlphaBlendFactor = .one
            color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        descriptor.depthAttachmentPixelFormat = .depth32Float
        descriptor.rasterSampleCount = samples
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// CLA-150 PR 4: the lamp's map pass: the same shaders (`shPass` 1), into one 32-bit float
    /// channel, one sample.
    nonisolated static func makeShadowPipeline(_ library: any MTLLibrary) throws -> any MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "k3dVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "k3dFragment")
        descriptor.colorAttachments[0].pixelFormat = .r32Float
        descriptor.depthAttachmentPixelFormat = .depth32Float
        return try library.device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// CLA-119: the 2:1 filter's pipeline: one sample, no depth.
    /// CLA-196: blended over the drop shadow, premultiplied; over a clear frame it is the body as before.
    nonisolated static func makeDownPipeline(_ library: any MTLLibrary) throws -> any MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "k3dDownVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "k3dDownFragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let color = descriptor.colorAttachments[0]!
        color.isBlendingEnabled = true
        (color.sourceRGBBlendFactor, color.destinationRGBBlendFactor) = (.one, .oneMinusSourceAlpha)
        (color.sourceAlphaBlendFactor, color.destinationAlphaBlendFactor) = (.one, .oneMinusSourceAlpha)
        return try library.device.makeRenderPipelineState(descriptor: descriptor)
    }

    /// The box round the mesh's points, in the body's own points. Apart (`apart`), each part
    /// can be anywhere from its closed place to its place at `ex` 1, and the wheel's cable
    /// anywhere along its slide (K3DShader's vertex shader), so the box takes both ends of each.
    /// The shader's moves are straight lines, so the box holds every `ex` between.
    nonisolated static func box(_ mesh: K3DMesh, apart: Bool) -> (min: SIMD3<Float>, max: SIMD3<Float>) {
        var lo = SIMD3<Float>(repeating: .infinity), hi = SIMD3<Float>(repeating: -.infinity)
        let count = apart ? mesh.vertexCount : mesh.closedVertexCount
        for i in 0..<count {
            let e = i * K3DMesh.stride
            let p = K3DShader.turnsDrive(SIMD3(mesh.vertices[e], mesh.vertices[e + 1], mesh.vertices[e + 2]), part: mesh.vertices[e + 12])
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
            guard apart else { continue }
            let m = mesh.vertices[e + 11], pt = mesh.vertices[e + 12]
            let dz = K3DShader.apart[Int(min(max(pt + 0.5, 0), 9))] - K3DShader.apartBack
            let cable = pt > 2.5 && pt < 3.5 && ((m > 13.5 && m < 16.5) || (m > 40.5 && m < 41.5))
            var ends: [SIMD3<Float>] = [p + SIMD3<Float>(0, 0, dz)]
            if cable {
                ends.append(p + SIMD3<Float>(160, 0, -2))
                ends.append(p + SIMD3<Float>(160, 0, dz - 2))
            }
            for q in ends {
                lo = simd_min(lo, q)
                hi = simd_max(hi, q)
            }
        }
        return (lo, hi)
    }

    /// CLA-119: the frame's rect holds the parts' moves only from `ex` 0.002. Below it every
    /// part is less than 0.4 pt from its closed place (the most is the shell's move back, 192
    /// pt at `ex` 1), inside the closed rect's 2 px margin; the parts' own faces and the cable are
    /// hidden there (K3DShader). So a frame a hair apart is drawn in the same rect as the closed
    /// one, and looks the same (K3DApartRenderTests).
    nonisolated static func apartRect(ex: Double) -> Bool { ex > 0.002 }

    /// CLA-119: the part of a frame of `size` points the body can cover at the pose, in pixels
    /// at `pixelScale` from the top left: the box's 8 corners through the same matrices as the
    /// draw, 2 pixels out, on whole pixels, inside the frame. Nil when the body is off the frame.
    static func bodyRect(
        _ box: (min: SIMD3<Float>, max: SIMD3<Float>), pose: K3DPose, size: CGSize, center: CGPoint, pixelScale: Double,
        depth: Double = K3DMesh.depth
    ) -> (x: Int, y: Int, w: Int, h: Int)? {
        let m = projection(size: size, center: center, scale: pose.scale, depth: depth)
            * modelView(angle: pose.angle, lift: pose.lift, tilt: pose.tilt)
        var x0 = Double.infinity, y0 = Double.infinity, x1 = -Double.infinity, y1 = -Double.infinity
        for i in 0..<8 {
            let c = SIMD4<Float>(i & 1 == 0 ? box.min.x : box.max.x, i & 2 == 0 ? box.min.y : box.max.y, i & 4 == 0 ? box.min.z : box.max.z, 1)
            let q = m * c
            let x = (Double(q.x / q.w) + 1) / 2 * size.width, y = (1 - Double(q.y / q.w)) / 2 * size.height
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        }
        let wPx = Int((size.width * pixelScale).rounded()), hPx = Int((size.height * pixelScale).rounded())
        let l = max(0, Int((x0 * pixelScale).rounded(.down)) - 2), t = max(0, Int((y0 * pixelScale).rounded(.down)) - 2)
        let r = min(wPx, Int((x1 * pixelScale).rounded(.up)) + 2), b = min(hPx, Int((y1 * pixelScale).rounded(.up)) + 2)
        guard r > l && b > t else { return nil }
        return (l, t, r - l, b - t)
    }

    nonisolated static func makeDepth(_ device: any MTLDevice, write: Bool) -> (any MTLDepthStencilState)? {
        let descriptor = MTLDepthStencilDescriptor()
        descriptor.depthCompareFunction = .less
        descriptor.isDepthWriteEnabled = write
        return device.makeDepthStencilState(descriptor: descriptor)
    }

    /// An RGBA texture with the bytes as they are (unorm, not sRGB), with mipmaps for the color,
    /// as the mock's power-of-two copies have.
    nonisolated static func texture(
        _ device: any MTLDevice, _ queue: any MTLCommandQueue, _ bytes: [UInt8]?,
        width: Int = K3DTextures.width, height: Int = K3DTextures.height
    ) -> (any MTLTexture)? {
        guard let bytes else { return nil }
        let w = width, h = height
        guard bytes.count == w * h * 4 else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: true)
        descriptor.usage = [.shaderRead, .renderTarget]  // render target: so the blit can make the mipmaps
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        fill(texture, bytes, queue)
        return texture
    }

    /// Puts the bytes in level 0 and makes the smaller levels from them.
    /// CLA-196 (#566): one blit on the queue copies the bytes and makes the levels, in order with
    /// the frames before and after it. `replace(region:)` wrote from the CPU at once, outside
    /// that order: in CI a reference frame now and then drew the picture before (the LCD of the
    /// case before, in 2 of about 1,000 frames), and a second draw was right.
    nonisolated static func fill(_ texture: any MTLTexture, _ bytes: [UInt8], _ queue: any MTLCommandQueue) {
        let w = texture.width, h = texture.height
        guard bytes.count >= w * h * 4,
              let staging = queue.device.makeBuffer(bytes: bytes, length: w * h * 4, options: .storageModeShared),
              let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder()
        else { return }
        blit.copy(
            from: staging, sourceOffset: 0, sourceBytesPerRow: w * 4, sourceBytesPerImage: w * h * 4,
            sourceSize: MTLSize(width: w, height: h, depth: 1),
            to: texture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        buffer.commit()
    }

    nonisolated static func sampler(_ device: any MTLDevice, _ filter: MTLSamplerMinMagFilter) -> (any MTLSamplerState)? {
        let descriptor = MTLSamplerDescriptor()
        descriptor.minFilter = filter
        descriptor.magFilter = filter
        // The id sampler reads level 0 only; the color sampler blends levels, like the mock's tm.
        descriptor.mipFilter = filter == .linear ? .linear : .notMipmapped
        // CLA-119: as the mock's export (k3d_src3.js `up`): anisotropic filtering, up to 8, so the
        // front's print stays sharp at a steep angle.
        if filter == .linear { descriptor.maxAnisotropy = 8 }
        descriptor.sAddressMode = .clampToEdge
        descriptor.tAddressMode = .clampToEdge
        return device.makeSamplerState(descriptor: descriptor)
    }

    nonisolated static func filterSampler(_ device: any MTLDevice) -> (any MTLSamplerState)? {
        let descriptor = MTLSamplerDescriptor()
        descriptor.minFilter = .linear
        descriptor.magFilter = .linear
        descriptor.sAddressMode = .clampToEdge
        descriptor.tAddressMode = .clampToEdge
        return device.makeSamplerState(descriptor: descriptor)
    }

    /// CLA-119: the 2D picture's sampler: nearest when magnified, linear with mipmaps when made
    /// smaller. Drawn at 2x and filtered 2:1, at 0° each pixel of the 2D picture covers 2 x 2
    /// samples, so the frame's pixel is the picture's pixel.
    nonisolated static func flatSampler(_ device: any MTLDevice) -> (any MTLSamplerState)? {
        let descriptor = MTLSamplerDescriptor()
        descriptor.minFilter = .linear
        descriptor.magFilter = .nearest
        descriptor.mipFilter = .linear
        descriptor.sAddressMode = .clampToEdge
        descriptor.tAddressMode = .clampToEdge
        return device.makeSamplerState(descriptor: descriptor)
    }

    /// Puts a new screen picture in the front's LCD now, before a turn starts, so the turn's
    /// first frame has no texture work to do.
    func prepare(screen: CGImage, tint: SIMD3<Double>? = nil) { show(screen: screen, tint: tint) }

    /// Puts a new screen picture in the front's LCD, and the whole picture in the 2D layer.
    /// CLA-196: for every body, at its own texture size and LCD. So the nano shows the
    /// 2D nano's picture at rest, as the classic does, and the hand-over shows no step.
    private func show(screen: CGImage?, tint: SIMD3<Double>? = nil) {
        let tint = tint ?? body.tint
        guard screen !== frontScreen || tint != flatTint else { return }
        let t0 = Date.now
        let picture = screen.flatMap { K3DTextures.picture($0, size: body.textureSize) }
        let t1 = Date.now
        guard let bytes = K3DTextures.front(live: picture, base: frontBytes, lcd: K3DTextures.lcd(body), width: body.textureSize.x)
        else { return }
        let t2 = Date.now
        Self.fill(front, bytes, queue)
        if let picture { Self.fill(flat, picture, queue) }
        flatBlack = picture.map { self.isBlack($0) }
        // CLA-196 (frame test on #576: the first Body spin's prepare took 1.5 s): which step is slow.
        if let sink = K3DFrameLog.sink, Date.now.timeIntervalSince(t0) > 0.05 {
            func ms(_ a: Date, _ b: Date) -> Int { Int(b.timeIntervalSince(a) * 1000) }
            sink("show body=\(body.front) picture \(ms(t0, t1)) ms, front \(ms(t1, t2)) ms, fill \(ms(t2, .now)) ms")
        }
        flatTint = tint
        frontScreen = screen
    }

    /// Puts the old color's picture of a color spin in the 2D layer's second slot, and in the
    /// LCD of the second front texture (`oldFront`).
    func show(old screen: CGImage?, tint: SIMD3<Double>? = nil) {
        let tint = tint ?? body.tint
        guard screen !== oldScreen || tint != oldTint else { return }
        let picture = screen.flatMap { K3DTextures.picture($0, size: body.textureSize) }
        if let picture {
            Self.fill(oldFlat, picture, queue)
            if let bytes = K3DTextures.front(live: picture, base: frontBytes, lcd: K3DTextures.lcd(body), width: body.textureSize.x) {
                Self.fill(oldFront, bytes, queue)
            }
        }
        oldBlack = picture.map { self.isBlack($0) }
        oldTint = tint
        oldScreen = screen
    }

    /// The picture is of the Black device. CLA-196: on the nano, every channel of the plate is
    /// dark (a red nano's plate is dark in sum, but its red is bright).
    private func isBlack(_ picture: [UInt8]) -> Bool {
        body.front == K3DBody.classic.front
            ? K3DTextures.isBlack(picture) : K3DTextures.isBlack(picture, width: body.textureSize.x, everyChannel: true)
    }

    /// CLA-119: the 2D layer for the body's color, and how much it shows: 1 closed, 0 from
    /// `ex` 0.05 apart. Nil: no picture in that color, the front is 3D only.
    /// CLA-196: `front` is the front texture with the same picture in its LCD.
    private func layer(_ pose: K3DPose) -> (texture: any MTLTexture, front: any MTLTexture, weight: Float)? {
        guard pose.ex < Self.exFade else { return nil }
        let weight = Float(1 - Self.smooth(pose.ex / Self.exFade))
        let tint = pose.tint ?? body.tint  // CLA-196: the nano's color by its tint too
        if flatBlack == pose.black && flatTint == tint { return (flat, front, weight) }
        if oldBlack == pose.black && oldTint == tint { return (oldFlat, oldFront, weight) }
        return nil
    }

    /// An angle at or under this is the device at rest (as the frame test's TURN_LATE rule).
    static let restAngle = 0.05

    nonisolated static func smooth(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }

    /// Draws one frame of `pose` in the view. Returns false when it drew nothing.
    /// `center`: the body's center in the view, or nil for a clear frame (CLA-138).
    @discardableResult func draw(in view: K3DLayerView, pose: K3DPose, center: CGPoint?) -> Bool {
        // CLA-299 step 2 (frame test only): a main-thread wait over 30 ms in this draw is logged
        // ("draw wait"), to find the 0.9 s block at a Body pick (switch 9 stalls on #875).
        let logs = K3DFrameLog.sink != nil
        // CLA-299 (log only, #954): the same steps in one `drawSteps` line, as on main.
        var steps = logs ? K3DFrameLog.Steps() : nil
        defer { steps?.log(angle: pose.angle) }
        var mark = logs ? Date.now : .distantPast
        func waited(_ what: String) {
            guard logs else { return }
            let ms = Date.now.timeIntervalSince(mark) * 1000
            if ms > 30, let sink = K3DFrameLog.sink { sink(String(format: "draw wait %@ %.1f ms angle=%.1f hidden=%@", what, ms, pose.angle, pose.hidden ? "true" : "false")) }
            mark = Date.now
        }
        show(screen: view.screen, tint: view.screenTint)
        show(old: view.oldScreen, tint: view.oldTint)
        waited("textures")
        steps?.lap("textures")
        // CLA-299: a frame that changes what shows, or where, is always drawn (`K3DPresentGate`).
        let shows = (body: center != nil && !pose.hidden, shadow: center != nil && pose.shadow)
        // CLA-405: so is the frame that ends a turn. After a pause of the main thread the angle can go
        // from -31.7 to 0 in one step: the 2D device comes back in this same update, and with this
        // frame skipped, the old turned body showed behind it (frame test, main b04fd2f).
        let turned = abs(view.drawnAngle) > Self.restAngle, turnEnds = turned && abs(pose.angle) <= Self.restAngle
        let handover = shows != view.drawnShows || center != view.drawnPlace.center || view.bounds.size != view.drawnPlace.size || turnEnds
        // CLA-405: the 2D device starts to come back at 2 degrees off the front, so the first frame
        // that near, after one further off, is drawn too (frame test: the 2D device 75 % back over a
        // body at -2.1). Only while fewer than 2 frames wait, as for a spin's start: it never takes
        // the last of the 3 drawables.
        let nearsFront = K3DFlip.offRest(angle: view.drawnAngle, tilt: view.drawnTilt) > K3DShader.restAngle
            && K3DFlip.offRest(angle: pose.angle, tilt: pose.tilt) <= K3DShader.restAngle && view.presentGate.waiting < 2
        // Fix-series run 6 (TURN_LATE): the first frame that leaves angle 0 is a spin's start.
        let spinStart = abs(pose.angle) > Self.restAngle && !turned
        guard view.mayTakeDrawable(handover: handover || nearsFront, spinStart: spinStart) else { return false }
        steps?.lap("gate")
        let current = view.currentDrawable
        waited("currentDrawable")
        steps?.lap("drawable")
        guard let drawable = current, let buffer = queue.makeCommandBuffer(), view.bounds.width > 0,
              render(buffer, pose: pose, size: view.bounds.size, center: center,
                     pixelScale: Double(view.drawableSize.width / view.bounds.width), into: drawable.texture)
        else { return false }
        steps?.lap("encode")
        if K3DFrameLog.sink != nil, center != nil {  // CLA-196: the GPU's time for each frame, with its shadow
            buffer.addCompletedHandler(Self.gpuLog(angle: pose.angle, shadow: pose.shadow))
        }
        if view.firstFrame != nil, center != nil {  // CLA-138: a clear frame is not the body's first
            // Before the commit, so the handler cannot miss the presentation.
            drawable.addPresentedHandler(Self.presentedHandler(for: view))
            if logs { view.firstFrameAsked(shows: shows) }  // CLA-299, log only
        }
        // With `presentsWithTransaction`: commit, wait until the GPU has the work, then present in
        // the current transaction (Apple's order). The handler above still fires on presentation.
        // CLA-196 (#577's frame test: an empty frame as a Body spin starts): a frame that shows
        // or stops showing the body or its shadow comes with the 2D device's (or the stand-in's)
        // change, in the same transaction. The window server showed that transaction with the
        // last frame when the GPU was still on the new one (42 ms on CI): no device, or (at a
        // turn's end) two shadows. So for such a frame only, the commit waits until the GPU
        // has finished it, for at most `handoverWait` (CTO 12-04: a GPU stall on CI held the main
        // thread 168 ms; a late picture is the smaller fault). Past that, it presents anyway.
        if center != nil, K3DLayerView.fits(view.bounds.size, view.expectedSize), shows.body != view.reportedBody {
            // Codex on #577: a pixel-rounded size fits too; else the gate waits 0.3 s.
            // In the transaction this frame is presented in, or the next one: never before it. Not
            // the drawable's presented handler: on #577's frame test (body hidden, shadow drawn)
            // those came only at the window's next resize. The 2D device goes in the next update.
            let body = shows.body
            DispatchQueue.main.async { [weak view] in view?.bodyFrameDrawn(body) }
        }
        let done = shows != view.drawnShows ? DispatchSemaphore(value: 0) : nil
        view.drawnShows = shows
        view.drawnPlace = (center, view.bounds.size)
        view.drawnAngle = pose.angle
        view.drawnTilt = pose.tilt
        if let done { buffer.addCompletedHandler(Self.handoverDone(done, logs: K3DFrameLog.sink != nil)) }
        waited("encode")
        buffer.commit()
        if let done {
            let start = Date.now
            let finished = done.wait(timeout: .now() + Self.handoverWait) == .success
            if !finished { buffer.waitUntilScheduled() }
            if let sink = K3DFrameLog.sink {
                sink(String(format: "handover frame waited %.1f ms%@", Date.now.timeIntervalSince(start) * 1000, finished ? "" : " capped"))
            }
        } else {
            buffer.waitUntilScheduled()
        }
        waited(done != nil ? "handover+schedule" : "schedule")
        steps?.lap(done != nil ? "handover" : "schedule")
        drawable.present()
        view.presentedInTransaction()
        waited("present")
        steps?.lap("present")
        return true
    }

    /// The handler for the first frame's presentation. Metal calls it on its own queue
    /// (com.Metal.CompletionQueueDispatch), never on the main thread. A closure written inside
    /// `draw(in:)` is main-actor code in Swift 6, and the runtime stops the app when it runs off
    /// the main queue (build 168 crashed this way 0.3 s after launch). Made here, outside the
    /// main actor, the closure is @Sendable and nonisolated: it only starts a main-actor task.
    /// The view is a main-actor class, so it is Sendable and may be captured.
    nonisolated static func presentedHandler<Drawable>(for view: K3DLayerView) -> @Sendable (Drawable) -> Void {
        { [weak view] _ in Task { @MainActor in view?.firstFrameShown() } }
    }

    /// CLA-196 (frame test): the GPU's time for one frame. Only with `frametest.on`. Made outside
    /// the main actor, as `presentedHandler`: Metal calls it on its own queue.
    /// CLA-196: the longest a hand-over frame holds the main thread for the GPU.
    nonisolated static let handoverWait: DispatchTimeInterval = .milliseconds(50)

    /// The completed handler of a hand-over frame: it lets `draw(in:)` go on, and for the frame
    /// test logs the GPU's time (with the wait's line, it shows each wait that hit the cap).
    nonisolated static func handoverDone(_ done: DispatchSemaphore, logs: Bool) -> @Sendable (any MTLCommandBuffer) -> Void {
        { buffer in
            done.signal()
            guard logs else { return }
            let gpu = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
            Task { @MainActor in K3DFrameLog.sink?(String(format: "handover frame gpu %.1f ms", gpu)) }
        }
    }

    nonisolated static func gpuLog(angle: Double, shadow: Bool) -> @Sendable (any MTLCommandBuffer) -> Void {
        { buffer in
            let gpu = (buffer.gpuEndTime - buffer.gpuStartTime) * 1000
            Task { @MainActor in K3DFrameLog.sink?(String(format: "gpu angle=%.1f shadow=%@ %.1f ms", angle, shadow ? "true" : "false", gpu)) }
        }
    }

    /// CLA-119: one frame of `size` points into `out` (one sample, `pixelScale` pixels per
    /// point). The scene is drawn at `supersample` times the pixels over the body's rect only,
    /// then filtered 2:1 into the same rect of `out`, on whole pixels. The rest is clear.
    private func render(
        _ buffer: any MTLCommandBuffer, pose: K3DPose, size: CGSize, center: CGPoint?, pixelScale: Double, into out: any MTLTexture
    ) -> Bool {
        let down = MTLRenderPassDescriptor()
        down.colorAttachments[0].texture = out
        down.colorAttachments[0].loadAction = .clear
        down.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        down.colorAttachments[0].storeAction = .store
        guard let center,
              let rect = Self.bodyRect(
                Self.apartRect(ex: pose.ex) ? apartBox : closedBox, pose: pose, size: size, center: center, pixelScale: pixelScale,
                depth: body.depth)
        else {
            buffer.makeRenderCommandEncoder(descriptor: down)?.endEncoding()
            return true
        }
        let k = Self.supersample, w = rect.w * k, h = rect.h * k
        guard let targets = sceneTargets(w, h) else { return false }
        let map = shadowPass(buffer, pose: pose)
        let scene = MTLRenderPassDescriptor()
        scene.colorAttachments[0].texture = targets.color
        scene.colorAttachments[0].resolveTexture = targets.resolved
        scene.colorAttachments[0].loadAction = .clear
        scene.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        scene.colorAttachments[0].storeAction = .multisampleResolve
        scene.depthAttachment.texture = targets.depth
        scene.depthAttachment.loadAction = .clear
        scene.depthAttachment.clearDepth = 1
        scene.depthAttachment.storeAction = .dontCare
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: scene) else { return false }
        // The rect's own camera: the same lens, cut to the rect, so the body is where it would be.
        encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(w), height: Double(h), znear: 0, zfar: 1))
        let points = CGSize(width: Double(rect.w) / pixelScale, height: Double(rect.h) / pixelScale)
        let shifted = CGPoint(x: center.x - Double(rect.x) / pixelScale, y: center.y - Double(rect.y) / pixelScale)
        encode(encoder, pose: pose, size: points, center: shifted, map: map)
        // CLA-196: the drop shadow, in this frame under the body.
        let target = SIMD2<Float>(Float(out.width), Float(out.height))
        let shadow = dropShadow.prepare(buffer, pose: pose, body: body, center: center, pixelScale: pixelScale, target: target)
        if let shadow, shadow.cut, let sink = K3DFrameLog.sink { sink(String(format: "shadow cut at the frame's edge angle=%.1f", pose.angle)) }
        guard let filter = buffer.makeRenderCommandEncoder(descriptor: down) else { return false }
        if let shadow { dropShadow.draw(shadow, in: filter, target: target) }
        filter.setViewport(MTLViewport(
            originX: Double(rect.x), originY: Double(rect.y), width: Double(rect.w), height: Double(rect.h), znear: 0, zfar: 1))
        filter.setRenderPipelineState(downPipeline)
        var scale = SIMD2<Float>(Float(w) / Float(targets.resolved.width), Float(h) / Float(targets.resolved.height))
        filter.setVertexBytes(&scale, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
        filter.setFragmentTexture(targets.resolved, index: 0)
        filter.setFragmentSamplerState(filterSampler, index: 0)
        var alpha: Float = pose.hidden ? 0 : 1
        filter.setFragmentBytes(&alpha, length: MemoryLayout<Float>.stride, index: 0)
        filter.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        filter.endEncoding()
        return true
    }

    /// CLA-150 PR 4: the lamp's map for this frame, drawn into `buffer` before the scene, or nil
    /// (closed, the real shadow off, or no memory for the map).
    private func shadowPass(_ buffer: any MTLCommandBuffer, pose: K3DPose) -> (any MTLTexture)? {
        guard realShadows, Self.passes(ex: Float(pose.ex)).shadow, let map = shadowTargets() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = map.color
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(1, 1, 1, 1)
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = map.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        let lamp = Self.lampCamera(lift: pose.lift)
        var uniforms = Uniforms(
            mv: Self.modelView(angle: pose.angle, lift: pose.lift, tilt: pose.tilt), pr: lamp.lvp, blk: pose.black ? 1 : 0, ex: Float(pose.ex))
        uniforms.shPass = 1
        uniforms.lvp = lamp.lvp
        uniforms.lp = SIMD4(lamp.lamp, lamp.far)
        encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(Self.shadowSize), height: Double(Self.shadowSize), znear: 0, zfar: 1))
        encoder.setRenderPipelineState(shadowPipeline)
        encoder.setDepthStencilState(depth)
        encoder.setCullMode(.none)
        bind(encoder, &uniforms, flat: flat, face: front, prints: nil, map: nil)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: indexCount, indexType: .uint32, indexBuffer: indices, indexBufferOffset: 0)
        encoder.endEncoding()
        return map.color
    }

    /// The lamp's map and its depth, made once and kept until the device is closed.
    private func shadowTargets() -> (color: any MTLTexture, depth: any MTLTexture)? {
        if let shadowMap { return shadowMap }
        let n = Self.shadowSize
        let color = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r32Float, width: n, height: n, mipmapped: false)
        color.usage = [.renderTarget, .shaderRead]
        color.storageMode = .private
        let depth = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: n, height: n, mipmapped: false)
        depth.usage = .renderTarget
        depth.storageMode = device.supportsFamily(.apple7) ? .memoryless : .private
        guard let c = device.makeTexture(descriptor: color), let d = device.makeTexture(descriptor: depth) else { return nil }
        shadowMap = (c, d)
        return shadowMap
    }

    /// Whether the lamp's map is made now. For tests.
    var hasShadowMap: Bool { shadowMap != nil }

    /// The 2x targets, made again only when they are too small. The MSAA color and the depth
    /// live in tile memory where the GPU can (Apple silicon); elsewhere they are private.
    private func sceneTargets(_ w: Int, _ h: Int) -> (color: any MTLTexture, resolved: any MTLTexture, depth: any MTLTexture)? {
        if let t = targets, t.resolved.width >= w, t.resolved.height >= h { return t }
        let tile = device.supportsFamily(.apple7)
        func target(_ format: MTLPixelFormat, samples: Int, read: Bool) -> (any MTLTexture)? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            descriptor.textureType = samples > 1 ? .type2DMultisample : .type2D
            descriptor.sampleCount = samples
            descriptor.usage = read ? [.renderTarget, .shaderRead] : .renderTarget
            descriptor.storageMode = read ? .private : (tile ? .memoryless : .private)
            return device.makeTexture(descriptor: descriptor)
        }
        guard let color = target(.bgra8Unorm, samples: Self.samples, read: false),
              let resolved = target(.bgra8Unorm, samples: 1, read: true),
              let depth = target(.depth32Float, samples: Self.samples, read: false)
        else { return nil }
        targets = (color, resolved, depth)
        return targets
    }

    /// Starts drawing the printed textures off the main actor, if they are not ready or on the
    /// way. Call it when a take-apart may start (the press-and-hold, or About opening); the first
    /// apart frame calls it too. The task ends when they are bound.
    @discardableResult func preparePrints() -> Task<Void, Never> {
        if let printsTask { return printsTask }
        let task = Task { [weak self] in
            let bytes = await Task.detached(priority: .userInitiated) { K3DPrints.all() }.value
            guard !Task.isCancelled, let self, let bytes else { return }
            self.prints = self.printTextures(bytes)
        }
        printsTask = task
        return task
    }

    /// CLA-105 D: the first frame with the parts apart costs time (the parts' shader path). One
    /// small frame off screen, at the start of the press-and-hold, takes that cost before the
    /// device opens. It does not count as apart, so it releases nothing. It is committed and not
    /// waited for, so the press goes on at once; once per renderer is enough.
    func warmApart() {
        guard !warmed else { return }
        let was = wasApart
        defer { wasApart = was }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 64, height: 64, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .private
        guard let target = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer(),
              render(buffer, pose: K3DPose(angle: 305, tilt: 20, ex: 0.1), size: CGSize(width: 64, height: 64),
                     center: CGPoint(x: 32, y: 32), pixelScale: 1, into: target)
        else { return }
        buffer.commit()
        warmed = true
        if !was { shadowMap = nil }  // the buffer keeps its own hold on the map until it is done
    }

    /// The warm-up frame was sent.
    private(set) var warmed = false

    /// Frees the printed textures: the device is closed again.
    func releasePrints() {
        printsTask?.cancel()
        printsTask = nil
        prints = nil
    }

    /// Draws the printed textures now, on the caller's thread. For the tests' design frames.
    func makePrintsNow() {
        guard prints == nil, let bytes = K3DPrints.all() else { return }
        printsTask?.cancel()
        printsTask = Task {}
        prints = printTextures(bytes)
    }

    /// The main actor's time for the last bind: the level-0 copies and the mipmap commands (the
    /// GPU makes the mipmaps after it). The tests print it to the CI log.
    private(set) var printsBindTime: Duration?

    private func printTextures(_ bytes: K3DPrints.Bytes) -> [any MTLTexture]? {
        let clock = ContinuousClock()
        let start = clock.now
        defer { printsBindTime = clock.now - start }
        let label = Self.texture(device, queue, bytes.label, width: K3DPrints.labelSize, height: K3DPrints.labelSize)
        let board = Self.texture(device, queue, bytes.board, width: K3DPrints.boardSize.w, height: K3DPrints.boardSize.h)
        let parts = Self.texture(device, queue, bytes.parts, width: K3DPrints.partsSize, height: K3DPrints.partsSize)
        guard let label, let board, let parts else { return nil }
        return [label, board, parts]
    }

    /// The prints for this frame: apart, they are bound once ready (and asked for if not on the
    /// way); closed again after a take-apart, they are released.
    private func printsFor(ex: Double) -> [any MTLTexture]? {
        if ex > 0 {
            wasApart = true
            if prints == nil { preparePrints() }
            return prints
        }
        if wasApart {
            wasApart = false
            releasePrints()
            shadowMap = nil
        }
        return nil
    }

    private func encode(_ encoder: any MTLRenderCommandEncoder, pose: K3DPose, size: CGSize, center: CGPoint, map: (any MTLTexture)?) {
        var uniforms = Uniforms(
            mv: Self.modelView(angle: pose.angle, lift: pose.lift, tilt: pose.tilt),
            pr: Self.projection(size: size, center: center, scale: pose.scale, depth: body.depth), blk: pose.black ? 1 : 0,
            ex: Float(pose.ex))
        let tint = pose.tint ?? body.tint
        uniforms.tint = SIMD4(Float(tint.x), Float(tint.y), Float(tint.z), 0)
        // The 2D layer shows in the body's own color: in the first half of a color spin the 3D
        // body is the old color, and shows the old color's picture. It fades as the parts move apart.
        let layer = self.layer(pose)
        uniforms.flat = layer?.weight ?? 0
        let prints = printsFor(ex: pose.ex)
        uniforms.prints = prints == nil ? 0 : 1
        if map != nil {
            let lamp = Self.lampCamera(lift: pose.lift)
            uniforms.shadow = 1
            uniforms.lvp = lamp.lvp
            uniforms.lp = SIMD4(lamp.lamp, lamp.far)
        }
        let passes = Self.passes(ex: uniforms.ex)
        encoder.setRenderPipelineState(pipeline)
        encoder.setDepthStencilState(depth)
        // As the mock: closed, only front faces draw. Metal's clip space has y up, as WebGL's, so
        // the mock's counterclockwise front faces are counterclockwise here too.
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(passes.cull ? .back : .none)
        bind(encoder, &uniforms, flat: layer?.texture ?? flat, face: layer?.front ?? front, prints: prints, map: map)
        let count = passes.all ? indexCount : closedIndexCount
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint32, indexBuffer: indices, indexBufferOffset: 0)
        if passes.glass {
            uniforms.pass = 1
            encoder.setRenderPipelineState(glassPipeline)
            encoder.setDepthStencilState(glassDepth)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: count, indexType: .uint32, indexBuffer: indices, indexBufferOffset: 0)
        }
        encoder.endEncoding()
    }

    /// The buffers, textures and samplers both the scene and the lamp's map pass read.
    /// `face`: the front texture whose LCD has the 2D layer's (`flat`) picture.
    private func bind(
        _ encoder: any MTLRenderCommandEncoder, _ uniforms: inout Uniforms, flat: any MTLTexture, face: any MTLTexture,
        prints: [any MTLTexture]?, map: (any MTLTexture)?
    ) {
        encoder.setVertexBuffer(vertices, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentTexture(face, index: 0)
        encoder.setFragmentTexture(back, index: 1)
        encoder.setFragmentSamplerState(linear, index: 0)
        encoder.setFragmentSamplerState(nearest, index: 1)
        encoder.setFragmentTexture(flat, index: 3)
        encoder.setFragmentSamplerState(flatSampler, index: 2)
        // Closed, no part reads the prints: the front texture stands in for them. The lamp's
        // map pass and a frame with no map do not read the map: the front stands in for it too.
        for index in 0..<3 { encoder.setFragmentTexture(prints?[index] ?? front, index: 4 + index) }
        encoder.setFragmentTexture(map ?? front, index: 7)
    }

    /// One frame drawn off screen, `size` points at `scale` pixels per point, the device
    /// centered: for tests. Its pixels are premultiplied BGRA rows from the top.
    /// CLA-196: `screenTint` and `oldTint` are the pictures' colors' tints (nil: the pose's).
    func image(
        _ pose: K3DPose, screen: CGImage?, old: CGImage? = nil, screenTint: SIMD3<Double>? = nil, oldTint: SIMD3<Double>? = nil,
        size: CGSize, scale: Int
    ) -> [UInt8]? {
        show(screen: screen, tint: screenTint ?? pose.tint)
        show(old: old, tint: oldTint ?? pose.tint)
        let w = Int(size.width) * scale, h = Int(size.height) * scale
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .managed
        guard let resolved = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer(),
              render(buffer, pose: pose, size: size, center: CGPoint(x: size.width / 2, y: size.height / 2),
                     pixelScale: Double(scale), into: resolved)
        else { return nil }
        guard let blit = buffer.makeBlitCommandEncoder() else { return nil }
        blit.synchronize(resource: resolved)
        blit.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        var out = [UInt8](repeating: 0, count: w * h * 4)
        resolved.getBytes(&out, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return out
    }

    /// The mock's M = Translate(0, 0, -2600 - lift) * RotX(tilt) * RotY(angle) (k3d_src3.js
    /// `draw`). The tilt is 0 except while the About drag holds the device (change 307).
    static func modelView(angle: Double, lift: Double, tilt: Double = 0) -> simd_float4x4 {
        let a = Float(angle * .pi / 180), ca = cos(a), sa = sin(a)
        let b = Float(tilt * .pi / 180), cb = cos(b), sb = sin(b)
        return simd_float4x4(columns: (
            SIMD4(ca, sb * sa, -cb * sa, 0), SIMD4(0, cb, sb, 0), SIMD4(sa, -sb * ca, cb * ca, 0),
            SIMD4(0, 0, -distance - Float(lift), 1)))
    }

    /// A perspective with the mock's camera, scaled so the flat front (34 pt nearer than the
    /// center) shows at 1 pt per pt, the size of the 2D device. The lens shifts so the device's
    /// center falls on `center`, which is not the view's center. Metal's depth runs 0 to 1.
    /// CLA-196: `depth` is the body's: its front is 1 pt per pt, as the 2D device (the nano's front
    /// is 10 pt nearer its center than the classic's).
    static func projection(size: CGSize, center: CGPoint, scale: Double = 1, depth: Double = K3DMesh.depth) -> simd_float4x4 {
        let w = Float(max(size.width, 1)), h = Float(max(size.height, 1))
        let d0 = distance - Float(depth / 2)
        let fx = 2 * d0 / w * Float(scale), fy = 2 * d0 / h * Float(scale)  // scales about the lens shift: the device's center
        let sx = (Float(center.x) - w / 2) / (w / 2), sy = -(Float(center.y) - h / 2) / (h / 2)
        let n = near, f = far
        return simd_float4x4(columns: (
            SIMD4(fx, 0, 0, 0), SIMD4(0, fy, 0, 0), SIMD4(-sx, -sy, f / (n - f), -1), SIMD4(0, 0, f * n / (n - f), 0)))
    }
}

/// CLA-196 (frame test on #575: the first Body spin 0.95 s late on CI): what a renderer needs
/// that takes time to make: the shaders and pipelines, the mesh and its buffers, the textures
/// and the samplers. `K3DRenderer.prepare` makes it off the main thread.
/// `@unchecked Sendable`: it holds only Metal device objects (device, queue, library-made
/// pipelines, depth states, buffers, textures, samplers), which Apple documents as safe to use
/// from any thread (only command encoders and command buffers are not), and plain values. It
/// is made once on one thread, then given to the main actor, which only reads it.
struct K3DRendererParts: @unchecked Sendable {
    let device: any MTLDevice, queue: any MTLCommandQueue
    let pipeline: any MTLRenderPipelineState, depth: any MTLDepthStencilState
    let glassPipeline: any MTLRenderPipelineState, glassDepth: any MTLDepthStencilState
    let downPipeline: any MTLRenderPipelineState, shadowPipeline: any MTLRenderPipelineState
    /// CLA-196: `K3DDropShadow`'s pipelines and sampler.
    let maskPipeline: any MTLRenderPipelineState, blurPipeline: any MTLRenderPipelineState, dropPipeline: any MTLRenderPipelineState
    let maskSampler: any MTLSamplerState
    let vertices: any MTLBuffer, indices: any MTLBuffer
    let closedBox: (min: SIMD3<Float>, max: SIMD3<Float>), apartBox: (min: SIMD3<Float>, max: SIMD3<Float>)
    let outerPoints: [SIMD3<Double>]
    let closedIndexCount: Int, indexCount: Int
    let frontBytes: [UInt8]
    let front: any MTLTexture, back: any MTLTexture, flat: any MTLTexture, oldFlat: any MTLTexture, oldFront: any MTLTexture
    let linear: any MTLSamplerState, nearest: any MTLSamplerState, filterSampler: any MTLSamplerState, flatSampler: any MTLSamplerState

    nonisolated init?(body: K3DBody, literalTint: SIMD3<Double>?) {
        typealias R = K3DRenderer
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? R.makeLibrary(device, body: body, literalTint: literalTint),
              let pipeline = try? R.makePipeline(library), let depth = R.makeDepth(device, write: true),
              let glassPipeline = try? R.makePipeline(library, blend: true), let glassDepth = R.makeDepth(device, write: false),
              let downPipeline = try? R.makeDownPipeline(library),
              let shadowPipeline = try? R.makeShadowPipeline(library),
              let drop = try? K3DDropShadow.makePipelines(library), let maskSampler = K3DDropShadow.maskSampler(device)
        else { return nil }
        (maskPipeline, blurPipeline, dropPipeline, self.maskSampler) = (drop.mask, drop.blur, drop.drop, maskSampler)
        let mesh = K3DMesh(body: body), size = body.textureSize
        guard let vertices = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * 4, options: []),
              let indices = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 4, options: []),
              let frontBytes = K3DTextures.rgba(named: body.front),
              let front = R.texture(device, queue, frontBytes, width: size.x, height: size.y),
              let back = R.texture(
                device, queue, body == .classic ? K3DTextures.back(version: K3DTextures.version) : K3DTextures.rgba(named: body.back),
                width: size.x, height: size.y),
              let linear = R.sampler(device, .linear), let nearest = R.sampler(device, .nearest),
              let filterSampler = R.filterSampler(device),
              let flat = R.texture(device, queue, [UInt8](repeating: 0, count: size.x * size.y * 4), width: size.x, height: size.y),
              let oldFlat = R.texture(device, queue, [UInt8](repeating: 0, count: size.x * size.y * 4), width: size.x, height: size.y),
              let oldFront = R.texture(device, queue, frontBytes, width: size.x, height: size.y),
              let flatSampler = R.flatSampler(device)
        else { return nil }
        (self.device, self.queue, self.pipeline, self.depth) = (device, queue, pipeline, depth)
        (self.glassPipeline, self.glassDepth, self.downPipeline, self.shadowPipeline) = (glassPipeline, glassDepth, downPipeline, shadowPipeline)
        (self.vertices, self.indices) = (vertices, indices)
        closedBox = R.box(mesh, apart: false)
        apartBox = R.box(mesh, apart: true)
        outerPoints = K3DShadow.outerPoints(mesh)
        (closedIndexCount, indexCount) = (mesh.closedIndexCount, mesh.indices.count)
        (self.frontBytes, self.front, self.back, self.flat, self.oldFlat, self.oldFront) = (frontBytes, front, back, flat, oldFlat, oldFront)
        (self.linear, self.nearest, self.filterSampler, self.flatSampler) = (linear, nearest, filterSampler, flatSampler)
    }
}

#endif
