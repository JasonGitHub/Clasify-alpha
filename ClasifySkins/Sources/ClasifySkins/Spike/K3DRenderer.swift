#if os(macOS)  // CLA-202: Mac only (the 3D device).
import ClasifyCore
import MetalKit
import QuartzCore
import SwiftUI
import simd
import Synchronization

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
