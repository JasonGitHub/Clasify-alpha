#if os(macOS)  // CLA-202: Mac only
import CoreGraphics
import QuartzCore
import SwiftUI

/// SPIKE (CLA-101): the 2D device's drop shadow, drawn under the 3D body while it turns or
/// rests on the back (card BL v3, shadow option 1, Jason 17:30 JST 11-14). It has the same
/// values and the same hidden shape as `PocketSkin`'s own shadow: a black copy of the body that
/// starts 20 pt lower, with a shadow of radius 20 that falls 20 pt. Here that copy is the 3D
/// body's outline at the pose, so the shadow gets narrow with the body. At angle 0 and no lift
/// the outline is the 2D body's own shape, so the shadow is the same as the 2D one.
///
/// The black copy itself never shows: everything inside the body's outline is cut away. The
/// body covers that area anyway.
///
/// CLA-119 (build 249: a light line just outside the 3D device): the cut is the body's real
/// outline (`cut`, the hull of the mesh's outer points at the pose, tilt included), and the
/// shadow still shows `cutInset` inside it, under the body's edge. A cut exactly on the edge
/// left a thin ring where neither the body's soft edge nor the shadow covered the desktop.
struct K3DShadow: View {
    let angle: Double, lift: Double
    var tilt = 0.0
    let black: Bool
    /// CLA-119: the poses of the frames just before this one (`trail(_:at:)`). The cut is
    /// never wider than any of them.
    var trail: [Trail] = []
    /// CLA-196: the body the renderer draws, the Body setting's.
    var shape = K3DBody.classic

    /// How far inside the body's outline the cut runs, in points. The body hides the shadow there.
    static let cutInset: CGFloat = 1.5

    /// CLA-105 (Jason's take-apart picture, 17:45 JST 11-16: a sharp line in the desktop between
    /// the parts): the shadow and its cut are the closed body's, so between the spread parts the
    /// cut showed as a clear hole with a shadow rim. The shadow's opacity for a take-apart `ex`:
    /// 1 when closed (exactly today's shadow), smoothly to 0 at `ex` 0.15, and 0 when open, as in
    /// the mock's take-apart. The close runs it back.
    static func fade(ex: Double) -> Double {
        1 - K3DRenderer.smooth(ex / 0.15)
    }

    /// A pose of an earlier frame, with its size on screen relative to this frame's.
    struct Trail: Equatable {
        var angle: Double, lift: Double, tilt = 0.0
        var scale = 1.0
    }

    /// CLA-119 (build 275, 60 fps: still a 24-32 px gap beside the body as it gets wider, none
    /// as it gets narrower): the Metal frame still shows up to about one frame after this cut.
    /// So the cut is also kept inside the body of the two frames before (one more for a dropped
    /// frame): a body that is late still covers the cut's edge. Where the body gets narrower,
    /// the cut is this frame's, as before; the shadow under the wider body is hidden by it.
    /// Only while the body is fully opaque: under a fading body (the arrivals) the shadow would
    /// show through, so the cut stays this frame's alone there, as before.
    static func trail(_ flip: K3DFlip, at date: Date) -> [Trail] {
        let look = flip.look(at: date)
        guard look.opacity >= 1 else { return [] }
        // CLA-196 (card DB.1 A): a Body spin draws another body from 90°, so a pose from before
        // that swap is not this body's and is left out.
        let side = flip.beforeMiddle(at: date)
        return [1.0, 2.0].compactMap { frames in
            let then = date.addingTimeInterval(-frames / 60)
            if flip.fromBody != nil && flip.beforeMiddle(at: then) != side { return nil }
            let pose = flip.pose(at: then)
            return Trail(angle: pose.angle, lift: pose.lift, tilt: flip.tilt(at: then), scale: flip.look(at: then).scale / look.scale)
        }
    }

    /// The cut at a pose, inside the cuts of `trail` too. A trail pose that is this pose (at
    /// rest, or a drag that holds still) changes nothing: the cut is exactly the pose's own.
    static func cut(angle: Double, lift: Double, tilt: Double = 0, trail: [Trail], shape: K3DBody = .classic) -> Path {
        let size = shape.size
        let now = Trail(angle: angle, lift: lift, tilt: tilt)
        let points = trail.reduce(cutHull(angle: angle, lift: lift, tilt: tilt, shape: shape)) { points, then in
            if then == now { return points }
            // The shadow is scaled about the device's center with this frame's size.
            let other = cutHull(angle: then.angle, lift: then.lift, tilt: then.tilt, shape: shape).map {
                CGPoint(x: size.width / 2 + ($0.x - size.width / 2) * then.scale, y: size.height / 2 + ($0.y - size.height / 2) * then.scale)
            }
            return clip(points, by: other)
        }
        return polygon(points)
    }

    /// Room round the device, so the shadow and its cut have the whole area to draw on.
    static let room: CGFloat = 120

    var body: some View {
        let size = shape.size, r = Self.room
        let copy = Self.outline(angle: angle, lift: lift, tilt: tilt, drop: PocketSkin.shadowDrop, shape: shape)
        let cut = Self.cut(angle: angle, lift: lift, tilt: tilt, trail: trail, shape: shape).offsetBy(dx: r, dy: r)
        // CLA-119 (#263 frames: a black line on the right and bottom edge): the copy is the
        // section hull, up to about 1 pt wider than the mesh's real outline, and the band below
        // shows 1.5 pt outside the outline. So the copy itself is drawn out of the frame, and
        // only its shadow falls here: its opaque fill never shows past the body. Its shadow is
        // the same as before, so it still hands over from the 2D device's with no step.
        let away = size.width + 2 * r + 100
        copy.offsetBy(dx: r, dy: r)
            .fill(Color.black)
            .offset(x: away)
            .shadow(color: PocketSkin.shadowColor(black ? 1 : 0), radius: 20, x: -away, y: 20)
            .mask {
                ZStack {
                    Path { p in
                        p.addRect(CGRect(x: 0, y: 0, width: size.width + 2 * r, height: size.height + 2 * r))
                        p.addPath(cut)
                    }
                    .fill(style: FillStyle(eoFill: true))
                    // The band under the body's edge: the shadow runs on under it.
                    cut.stroke(lineWidth: 2 * Self.cutInset)
                }
            }
            .frame(width: size.width + 2 * r, height: size.height + 2 * r)
            .padding(-r)
            .allowsHitTesting(false)
    }

    /// The body's outline on screen at a pose, in points in the 2D device's frame (366 x 613,
    /// from the top left), with its top `drop` points lower. It is the hull of three sections of
    /// the body: the flat front, the end of the straight aluminium wall (70% of the depth back),
    /// and the flat back, which the steel curves in to by 14 pt. Each section is the 2D body's
    /// own rounded rectangle, projected with the renderer's camera.
    static func outline(angle: Double, lift: Double, tilt: Double = 0, drop: CGFloat, shape: K3DBody = .classic) -> Path {
        polygon(outlineHull(angle: angle, lift: lift, tilt: tilt, drop: drop, body: shape))
    }

    /// `outline`'s points, counterclockwise on screen.
    /// CLA-196: `body` is the body the renderer draws (the Body setting's), centered on the 2D device.
    /// The classic gives the numbers as before: 366 x 613, depth 68, corner 34, back in 14.
    static func outlineHull(
        angle: Double, lift: Double, tilt: Double = 0, drop: CGFloat, body: K3DBody = .classic
    ) -> [CGPoint] {
        let size = body.size
        let t = body.depth, w = CGFloat(body.width), h = CGFloat(body.height)
        let left = (size.width - w) / 2, top = (size.height - h) / 2
        let back = CGFloat(14 * body.backIn / K3DBody.classic.backIn)
        let sections: [(z: Double, inset: CGFloat)] = [(t / 2, 0), (t / 2 - 0.7 * t, 0), (-t / 2, back)]
        var points: [CGPoint] = []
        for section in sections {
            let i = section.inset
            let rect = CGRect(x: left + i, y: top + i + drop, width: w - 2 * i, height: h - drop - 2 * i)
            for p in Self.points(RoundedRectangle(cornerRadius: max(CGFloat(body.radius) - i, 0)).path(in: rect)) {
                points.append(project(p, z: section.z, angle: angle, lift: lift, tilt: tilt, shape: body))
            }
        }
        return Self.hull(points)
    }

    /// CLA-119: the closed body's real outline on screen at a pose, in the 2D device's frame: the
    /// hull of the mesh's shell and plate points through the renderer's camera. The body is
    /// convex, so this is its silhouette.
    /// The renderer's mesh is read, so the mesh is not built twice; with no renderer there is no
    /// 3D body, and the cut is the section hull.
    static func cut(angle: Double, lift: Double, tilt: Double = 0, shape: K3DBody = .classic) -> Path {
        polygon(cutHull(angle: angle, lift: lift, tilt: tilt, shape: shape))
    }

    /// `cut`'s points, counterclockwise on screen.
    static func cutHull(angle: Double, lift: Double, tilt: Double = 0, shape: K3DBody = .classic) -> [CGPoint] {
        guard let points = K3DRenderer.renderer(for: shape)?.outerPoints else {
            return outlineHull(angle: angle, lift: lift, tilt: tilt, drop: 0, body: shape)
        }
        return hull(points.map { projectBody($0, angle: angle, lift: lift, tilt: tilt, shape: shape) })
    }

    /// The part of the convex polygon `subject` inside the convex polygon `clip` (Sutherland-Hodgman).
    /// Both are convex hulls, so the result is too. Either winding.
    static func clip(_ subject: [CGPoint], by clip: [CGPoint]) -> [CGPoint] {
        guard clip.count > 2 else { return subject }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat { (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x) }
        var area: CGFloat = 0
        for i in clip.indices { area += cross(.zero, clip[i], clip[(i + 1) % clip.count]) }
        let sign: CGFloat = area < 0 ? -1 : 1
        var out = subject
        for i in clip.indices {
            let a = clip[i], b = clip[(i + 1) % clip.count]
            let points = out
            out = []
            guard let last = points.last else { break }
            var previous = last
            for point in points {
                let inside = sign * cross(a, b, point) >= 0, wasInside = sign * cross(a, b, previous) >= 0
                if inside != wasInside {
                    // Where the edge from `previous` to `point` crosses the line through a and b.
                    let d = cross(a, b, previous) - cross(a, b, point)
                    let u = d == 0 ? 0 : cross(a, b, previous) / d
                    out.append(CGPoint(x: previous.x + (point.x - previous.x) * u, y: previous.y + (point.y - previous.y) * u))
                }
                if inside { out.append(point) }
                previous = point
            }
        }
        return out
    }

    /// The closed mesh's shell and plate points (parts 0 and 1), in the body's points, each once.
    nonisolated static func outerPoints(_ mesh: K3DMesh) -> [SIMD3<Double>] {
        var seen = Set<SIMD3<Int>>(), out: [SIMD3<Double>] = []
        for i in 0..<mesh.closedVertexCount {
            let e = i * K3DMesh.stride
            guard mesh.vertices[e + 12] < 1.5 else { continue }
            let p = SIMD3(Double(mesh.vertices[e]), Double(mesh.vertices[e + 1]), Double(mesh.vertices[e + 2]))
            if seen.insert(SIMD3(Int((p.x * 4).rounded()), Int((p.y * 4).rounded()), Int((p.z * 4).rounded()))).inserted { out.append(p) }
        }
        return out
    }

    static func polygon(_ hull: [CGPoint]) -> Path {
        Path { path in
            guard let first = hull.first else { return }
            path.move(to: first)
            for p in hull.dropFirst() { path.addLine(to: p) }
            path.closeSubpath()
        }
    }

    /// A point of the 2D frame, at depth `z` in the body (the front is +34), on screen. The
    /// renderer's camera (`K3DRenderer.modelView`): the body turns about its vertical axis,
    /// tilts about its horizontal axis, is pushed back by `lift`, and the eye is 2600 pt from
    /// its center. The flat front at rest shows at 1 pt per pt.
    static func project(_ p: CGPoint, z: Double, angle: Double, lift: Double, tilt: Double = 0, shape: K3DBody = .classic) -> CGPoint {
        let size = shape.size
        return projectBody(
            SIMD3(Double(p.x) - size.width / 2, size.height / 2 - Double(p.y), z), angle: angle, lift: lift, tilt: tilt, shape: shape)
    }

    /// A point in the body's own points (x right, y up, z out of the front, from its center) on
    /// screen, in the 2D device's frame.
    static func projectBody(_ v: SIMD3<Double>, angle: Double, lift: Double, tilt: Double = 0, shape: K3DBody = .classic) -> CGPoint {
        let size = shape.size
        let x = v.x, y = v.y, z = v.z
        let a = angle * .pi / 180, b = tilt * .pi / 180
        let xe = cos(a) * x + sin(a) * z
        let z1 = -sin(a) * x + cos(a) * z
        let ye = cos(b) * y - sin(b) * z1
        let ze = sin(b) * y + cos(b) * z1 - Double(K3DRenderer.distance) - lift
        let s = (Double(K3DRenderer.distance) - shape.depth / 2) / -ze  // CLA-196: as `K3DRenderer.projection`
        return CGPoint(x: size.width / 2 + xe * s, y: size.height / 2 - ye * s)
    }

    /// The path's points, with its curves cut into lines of at most 0.01 pt error.
    static func points(_ path: Path) -> [CGPoint] {
        var out: [CGPoint] = []
        path.cgPath.flattened(threshold: 0.01).applyWithBlock { element in
            let e = element.pointee
            if e.type == .moveToPoint || e.type == .addLineToPoint { out.append(e.points[0]) }
        }
        return out
    }

    /// The convex hull, counterclockwise on screen (monotone chain).
    static func hull(_ points: [CGPoint]) -> [CGPoint] {
        let sorted = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
        guard sorted.count > 2 else { return sorted }
        func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        var lower: [CGPoint] = [], upper: [CGPoint] = []
        for p in sorted {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        for p in sorted.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        return Array(lower.dropLast() + upper.dropLast())
    }
}

/// CLA-196 (frame test on main 545879a, Jason OK 12:44 JST 12-04: in 4 of 8 spins one frame
/// showed the body of one pose over the shadow of a later one, so the shadow was gone): the
/// shadow of `K3DShadow`, as a Core Animation layer under the Metal layer. `K3DLayerView` sets it
/// for each frame it draws, in the same transaction as that frame's `present()`, so the body and
/// its shadow come on screen in one commit. The SwiftUI view stays for the tests that compare it.
/// The shape, the cut and the band are `K3DShadow`'s; the layer's own shadow draws the blur.
final class K3DShadowLayer: CALayer {
    /// What the shadow shows: the pose, the body and how it shows.
    struct Spec: Equatable {
        var angle = 0.0, lift = 0.0, tilt = 0.0
        var black = false
        var trail: [K3DShadow.Trail] = []
        var shape = K3DBody.classic
        var scale = 1.0
        /// `K3DShadow.fade(ex:)`, and whether the 3D body shows (the 2D device is not opaque).
        var fade = 1.0, shows = false
        /// Hidden: the 2D device draws its own shadow.
        var hidden: Bool { !shows || fade <= 0 }
    }

    /// The SwiftUI shadow's blur radius and drop, in points (`PocketSkin`: `.shadow(radius: 20, y: 20)`).
    /// CLA-196: `blur` is the layer's `shadowRadius` that gives the same shadow (measured in
    /// `K3DShadowLayerTests`).
    nonisolated static let blur: CGFloat = 20, offset: CGFloat = 20

    private let fill = CAShapeLayer(), band = CAShapeLayer()
    private(set) var spec: Spec?

    override init() {
        super.init()
        let mask = CALayer()
        fill.fillRule = .evenOdd
        fill.fillColor = CGColor(gray: 0, alpha: 1)
        band.fillColor = nil
        band.strokeColor = CGColor(gray: 0, alpha: 1)
        mask.addSublayer(fill)
        mask.addSublayer(band)
        self.mask = mask
        shadowOpacity = 1
        shadowRadius = Self.blur
        isHidden = true
    }

    /// Core Animation's copy for the presentation layer.
    override init(layer: Any) { super.init(layer: layer) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Sets the shadow for `spec`, centered on `center` (in this layer's superlayer, y up), at
    /// `pixels` per point. With no animation: the caller's transaction shows it with its frame.
    @MainActor func set(_ spec: Spec, center: CGPoint, pixels: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        position = center
        isHidden = spec.hidden
        guard spec != self.spec else { return }
        self.spec = spec
        let size = spec.shape.size, r = K3DShadow.room
        let box = CGRect(x: 0, y: 0, width: size.width + 2 * r, height: size.height + 2 * r)
        // `K3DShadow`'s paths are y down from the top left of the room; this layer is y up.
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: r, ty: box.height - r)
        let copy = K3DShadow.outline(angle: spec.angle, lift: spec.lift, tilt: spec.tilt, drop: PocketSkin.shadowDrop, shape: spec.shape)
        let cut = K3DShadow.cut(angle: spec.angle, lift: spec.lift, tilt: spec.tilt, trail: spec.trail, shape: spec.shape)
        bounds = box
        transform = CATransform3DMakeScale(CGFloat(spec.scale), CGFloat(spec.scale), 1)
        opacity = Float(spec.fade)
        contentsScale = pixels
        shadowPath = copy.cgPath.copy(using: &flip)
        shadowOffset = CGSize(width: 0, height: -Self.offset)  // down
        shadowColor = Self.color(black: spec.black)
        let cutPath = cut.cgPath.copy(using: &flip) ?? CGMutablePath()
        let room = CGMutablePath()
        room.addRect(box)
        room.addPath(cutPath)
        mask?.frame = box
        for layer in [fill, band] {
            layer.frame = box
            layer.contentsScale = pixels
        }
        fill.path = room
        band.path = cutPath
        band.lineWidth = 2 * K3DShadow.cutInset
    }

    /// `PocketSkin.shadowColor`: #1e1e1e at 30% for Silver, black at 45% for Black.
    static func color(black: Bool) -> CGColor {
        let gray = black ? 0 : CGFloat(0x1e) / 255
        return CGColor(srgbRed: gray, green: gray, blue: gray, alpha: black ? 0.45 : 0.3)
    }
}
#endif
