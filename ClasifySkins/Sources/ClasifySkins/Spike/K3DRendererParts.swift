#if os(macOS)  // CLA-202: Mac only (the 3D device).
import ClasifyCore
import MetalKit
import QuartzCore
import SwiftUI
import simd
import Synchronization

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
