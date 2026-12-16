#if os(macOS)  // CLA-202: Mac only
import CoreGraphics
import Metal
import SwiftUI
import simd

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
///
/// CLA-196: the app draws this shadow in the body's own frame (`K3DDropShadow`), from the same
/// outline and cut. This view is the reference the tests compare it and the 2D device with.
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
/// showed the body of one pose over the shadow of another): `K3DShadow`, drawn by the renderer
/// into the body's own frame, under the body. The body and its shadow are one picture, so they
/// always show the same pose. The shape is `K3DShadow`'s: the body's outline 20 pt lower
/// (`PocketSkin.shadowDrop`), blurred, 20 pt down, cut away inside the body's outline but for
/// `K3DShadow.cutInset` under its edge. The blur runs on the GPU at low resolution: the mask
/// holds `maskSigma` pixels per `sigma`.
@MainActor final class K3DDropShadow {
    /// The Gaussian blur of SwiftUI's `.shadow(radius: 20)`, in points: measured on the 2D
    /// device's shadow in the frame test (side and bottom edge: 19 and 19.5 pt).
    nonisolated static let sigma = 19.5
    /// SwiftUI's shadow drop (`.shadow(y: 20)`), in points.
    nonisolated static let offset = 20.0
    /// The blur in the mask's pixels: the mask's resolution follows the blur.
    nonisolated static let maskSigma: Float = 8

    /// `k3dDropFragment`'s uniforms.
    struct Uniforms {
        var rect: SIMD4<Float>, color: SIMD4<Float>, cutBox: SIMD4<Float>
        /// A box well inside the cut, where the shadow is hidden with no test of the edges.
        var inner: SIMD4<Float>
        var toUV: SIMD2<Float>, inset: Float, count: UInt32
    }

    /// `k3dBlurFragment`'s uniforms.
    private struct Blur { var step: SIMD2<Int32>, size: SIMD2<Int32>, sigma: Float }

    /// The shadow of one frame, ready to draw: its mask is blurred in the frame's command buffer.
    struct Prepared {
        var uniforms: Uniforms
        let edges: any MTLBuffer, mask: any MTLTexture
        /// The shadow reaches past the frame's edge (the frame test logs it).
        let cut: Bool
    }

    private let device: any MTLDevice
    private let maskPipeline: any MTLRenderPipelineState, blurPipeline: any MTLRenderPipelineState
    private let dropPipeline: any MTLRenderPipelineState, sampler: any MTLSamplerState
    /// The mask and the blur's middle step, kept while big enough.
    private var textures: (a: any MTLTexture, b: any MTLTexture)?

    init(_ parts: K3DRendererParts) {
        device = parts.device
        (maskPipeline, blurPipeline, dropPipeline, sampler) = (parts.maskPipeline, parts.blurPipeline, parts.dropPipeline, parts.maskSampler)
    }

    /// Draws the mask of `pose`'s shadow and blurs it, into `buffer`. `center`: the body's center
    /// in the frame, in points from the top left; `pixelScale`: the frame's pixels per point.
    /// Nil when no shadow shows (`pose.shadow` off, or the device apart).
    func prepare(
        _ buffer: any MTLCommandBuffer, pose: K3DPose, body: K3DBody, center: CGPoint, pixelScale: Double, target: SIMD2<Float>
    ) -> Prepared? {
        let fade = K3DShadow.fade(ex: pose.ex)
        guard pose.shadow, fade > 0 else { return nil }
        let size = SIMD2(Double(body.size.width), Double(body.size.height)), s = pose.scale, px = pixelScale
        // A point of the 2D device's frame in the frame's pixels: scaled about the device's center.
        func frame(_ p: CGPoint, down: Double) -> SIMD2<Double> {
            SIMD2((Double(center.x) + (Double(p.x) - size.x / 2) * s) * px, (Double(center.y) + (Double(p.y) + down - size.y / 2) * s) * px)
        }
        let copy = K3DShadow.outlineHull(angle: pose.angle, lift: pose.lift, tilt: pose.tilt, drop: PocketSkin.shadowDrop, body: body)
            .map { frame($0, down: Self.offset) }
        let cut = K3DShadow.cutHull(angle: pose.angle, lift: pose.lift, tilt: pose.tilt, shape: body).map { frame($0, down: 0) }
        guard copy.count > 2 else { return nil }
        let sigma = Self.sigma * s * px, k = Double(Self.maskSigma) / sigma  // k: mask pixels per frame pixel
        let lo = copy.reduce(SIMD2(Double.infinity, .infinity)) { simd_min($0, $1) }
        let hi = copy.reduce(SIMD2(-Double.infinity, -.infinity)) { simd_max($0, $1) }
        let room = (3.5 * sigma).rounded(.up), origin = (lo - room).rounded(.down)
        let used = SIMD2<Int>(Int(((hi.x + room - origin.x) * k).rounded(.up)), Int(((hi.y + room - origin.y) * k).rounded(.up)))
        guard let pair = maskTextures(used), let points = maskPoints(copy.map { ($0 - origin) * k }) else { return nil }
        let (a, b) = pair
        let full = SIMD2<Float>(Float(a.width), Float(a.height))
        // The copy, filled.
        let fill = MTLRenderPassDescriptor()
        fill.colorAttachments[0].texture = a
        fill.colorAttachments[0].loadAction = .clear
        fill.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
        fill.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: fill) else { return nil }
        encoder.setRenderPipelineState(maskPipeline)
        encoder.setVertexBuffer(points, offset: 0, index: 0)
        var fullSize = full
        encoder.setVertexBytes(&fullSize, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: (copy.count - 2) * 3)
        encoder.endEncoding()
        // The blur: across into `b`, then down into `a`.
        for (step, from, to) in [(SIMD2<Int32>(1, 0), a, b), (SIMD2<Int32>(0, 1), b, a)] {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = to
            // Kept: outside the used pixels `a` stays the fill pass's 0, which the frame's
            // linear sampler reads at the mask's edge.
            pass.colorAttachments[0].loadAction = .load
            pass.colorAttachments[0].storeAction = .store
            guard let blur = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
            blur.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(used.x), height: Double(used.y), znear: 0, zfar: 1))
            blur.setRenderPipelineState(blurPipeline)
            var one = SIMD2<Float>(1, 1)
            blur.setVertexBytes(&one, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
            var u = Blur(step: step, size: SIMD2(Int32(used.x), Int32(used.y)), sigma: Self.maskSigma)
            blur.setFragmentBytes(&u, length: MemoryLayout<Blur>.stride, index: 0)
            blur.setFragmentTexture(from, index: 0)
            blur.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            blur.endEncoding()
        }
        let edges = Self.edges(cut)
        guard let edgeBuffer = device.makeBuffer(
            bytes: edges.isEmpty ? [SIMD4<Float>.zero] : edges, length: max(1, edges.count) * MemoryLayout<SIMD4<Float>>.stride)
        else { return nil }
        let cutLo = cut.reduce(SIMD2(Double.infinity, .infinity)) { simd_min($0, $1) } - 1
        let cutHi = cut.reduce(SIMD2(-Double.infinity, -.infinity)) { simd_max($0, $1) } + 1
        let color = Self.color(black: pose.shadowBlack ?? (pose.black ? 1 : 0))
        // CLA-299 step 2 (#875 rest pictures: no dark line at the bottom corners, the ground in
        // the edge pixels): with the body hidden, the opaque 2D device lies over the shadow, as
        // over `PocketSkin`'s own. Its outline is not the mesh's, so the shadow is not cut: it
        // runs on under the whole device, as SwiftUI's does.
        let inset = pose.hidden ? 1e6 : Double(K3DShadow.cutInset) * s * px
        let extent = SIMD2(Double(used.x), Double(used.y)) / k
        let uniforms = Uniforms(
            rect: SIMD4(Float(origin.x), Float(origin.y), Float(extent.x), Float(extent.y)),
            color: SIMD4(color.x, color.y, color.z, color.w * Float(fade)),
            cutBox: SIMD4(Float(cutLo.x), Float(cutLo.y), Float(cutHi.x), Float(cutHi.y)),
            inner: Self.inner(edges, lo: cutLo, hi: cutHi, inset: inset + 1),
            toUV: SIMD2(Float(k) / full.x, Float(k) / full.y), inset: Float(inset), count: UInt32(edges.count))
        // Where the shadow is still seen (2 sigma past the copy: under 1% of its strength).
        let seen = (lo - 2 * sigma, hi + 2 * sigma)
        let cutOff = seen.0.x < 0 || seen.0.y < 0 || seen.1.x > Double(target.x) || seen.1.y > Double(target.y)
        return Prepared(uniforms: uniforms, edges: edgeBuffer, mask: a, cut: cutOff)
    }

    /// Draws the prepared shadow into the frame's pass, over its whole viewport (`target` pixels).
    func draw(_ shadow: Prepared, in encoder: any MTLRenderCommandEncoder, target: SIMD2<Float>) {
        encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(target.x), height: Double(target.y), znear: 0, zfar: 1))
        encoder.setRenderPipelineState(dropPipeline)
        var rect = shadow.uniforms.rect, size = target, uniforms = shadow.uniforms
        encoder.setVertexBytes(&rect, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.setVertexBytes(&size, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentBuffer(shadow.edges, offset: 0, index: 1)
        encoder.setFragmentTexture(shadow.mask, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    /// The convex polygon as a fan of triangles, in a buffer.
    private func maskPoints(_ polygon: [SIMD2<Double>]) -> (any MTLBuffer)? {
        var out: [SIMD2<Float>] = []
        for i in 1..<(polygon.count - 1) {
            for p in [polygon[0], polygon[i], polygon[i + 1]] { out.append(SIMD2(Float(p.x), Float(p.y))) }
        }
        return device.makeBuffer(bytes: out, length: out.count * MemoryLayout<SIMD2<Float>>.stride)
    }

    /// The convex polygon's edges: a point on each and its inward normal, either winding.
    nonisolated static func edges(_ polygon: [SIMD2<Double>]) -> [SIMD4<Float>] {
        guard polygon.count > 2 else { return [] }
        let middle = polygon.reduce(SIMD2<Double>.zero, +) / Double(polygon.count)
        return polygon.indices.compactMap { i in
            let a = polygon[i], b = polygon[(i + 1) % polygon.count], t = b - a
            let length = simd_length(t)
            guard length > 1e-6 else { return nil }
            var n = SIMD2(-t.y, t.x) / length
            if simd_dot(middle - a, n) < 0 { n = -n }
            return SIMD4(Float(a.x), Float(a.y), Float(n.x), Float(n.y))
        }
    }

    /// The largest box about the middle of `lo`...`hi` with its corners more than `inset` inside
    /// every edge (an empty box when there is none).
    nonisolated static func inner(_ edges: [SIMD4<Float>], lo: SIMD2<Double>, hi: SIMD2<Double>, inset: Double) -> SIMD4<Float> {
        let middle = (lo + hi) / 2, half = (hi - lo) / 2
        func fits(_ f: Double) -> Bool {
            [SIMD2(-1.0, -1.0), SIMD2(1, -1), SIMD2(-1, 1), SIMD2(1, 1)].allSatisfy { corner in
                let p = SIMD2<Float>(middle + corner * half * f)
                return edges.allSatisfy { simd_dot(p - SIMD2($0.x, $0.y), SIMD2($0.z, $0.w)) > Float(inset) }
            }
        }
        guard !edges.isEmpty, fits(0) else { return SIMD4(1, 1, 0, 0) }
        var (good, bad) = (0.0, 1.0)
        for _ in 0..<12 {
            let f = (good + bad) / 2
            if fits(f) { good = f } else { bad = f }
        }
        let a = middle - half * good, b = middle + half * good
        return SIMD4(Float(a.x), Float(a.y), Float(b.x), Float(b.y))
    }

    /// `PocketSkin.shadowColor` at `black`, 0 Silver to 1 Black: #1e1e1e at 30% for Silver, black
    /// at 45% for Black (sRGB, not premultiplied).
    nonisolated static func color(black: Double) -> SIMD4<Float> {
        let b = Float(min(1, max(0, black))), gray = 30 / 255 * (1 - b)
        return SIMD4(gray, gray, gray, 0.3 + 0.15 * b)
    }

    /// The mask's two textures, made again only when they are too small.
    private func maskTextures(_ used: SIMD2<Int>) -> (any MTLTexture, any MTLTexture)? {
        guard used.x > 0, used.y > 0, used.x < 4096, used.y < 4096 else { return nil }
        if let t = textures, t.a.width >= used.x, t.a.height >= used.y { return t }
        let w = max(used.x, textures?.a.width ?? 0), h = max(used.y, textures?.a.height ?? 0)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r16Float, width: w, height: h, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard let a = device.makeTexture(descriptor: descriptor), let b = device.makeTexture(descriptor: descriptor) else { return nil }
        textures = (a, b)
        return (a, b)
    }

    /// The pipelines: the mask, the blur (both into the mask's one channel) and the shadow in the
    /// frame, blended under nothing (it is drawn first) and premultiplied, as the body over it.
    nonisolated static func makePipelines(_ library: any MTLLibrary) throws
        -> (mask: any MTLRenderPipelineState, blur: any MTLRenderPipelineState, drop: any MTLRenderPipelineState) {
        func make(_ vertex: String, _ fragment: String, _ format: MTLPixelFormat) throws -> any MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = format
            return try library.device.makeRenderPipelineState(descriptor: descriptor)
        }
        return (try make("k3dMaskVertex", "k3dMaskFragment", .r16Float), try make("k3dDownVertex", "k3dBlurFragment", .r16Float),
                try make("k3dDropVertex", "k3dDropFragment", .bgra8Unorm))
    }

    /// The mask's sampler: linear, 0 outside the mask.
    nonisolated static func maskSampler(_ device: any MTLDevice) -> (any MTLSamplerState)? {
        let descriptor = MTLSamplerDescriptor()
        descriptor.minFilter = .linear
        descriptor.magFilter = .linear
        descriptor.sAddressMode = .clampToZero
        descriptor.tAddressMode = .clampToZero
        return device.makeSamplerState(descriptor: descriptor)
    }
}
#endif
