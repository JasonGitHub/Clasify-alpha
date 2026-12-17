import ClasifyCore
import CoreGraphics
import Foundation
import ImageIO
import QuartzCore

/// CLA-308 part 1 (the phone, `Features.coverFlowTiny`): the small copy of every Cover Flow cover
/// (`CoverFlowTiny.side` pixels), in memory only. Made in the background from the cover files on
/// disk (read only: no use date is written) and from each cover that loads. Nothing goes to disk.
/// On a memory warning the copies go; the app builds them again a moment later.
@MainActor
final class TinyCoverTier {
    private(set) var images: [String: CGImage] = [:]
    /// The decoded bytes of all copies.
    private(set) var bytes = 0
    private var building: Task<Void, Never>?
    /// Bumped by `drop`, so a build or a copy that was under way when the copies went is not kept.
    private var generation = 0

    func image(_ key: String) -> CGImage? { images[key] }

    var isBuilding: Bool { building != nil }

    /// Makes the copies of `items` (nearest first) from their files on disk, off the main actor
    /// at utility priority, on one thread. `added` runs on the main actor after each batch, so
    /// the skins draw the new copies. One play-log line at the end (`TinyCoverMeasure.line`).
    /// Runs on the main actor when a build ends (not when `drop` stopped it).
    var built: (@MainActor () -> Void)?

    func build(_ items: [CoverFlowTiny.Item], file: @escaping @Sendable (String) -> URL?, added: @escaping @MainActor @Sendable () -> Void) {
        guard building == nil, !items.isEmpty else { return }
        let generation = self.generation
        building = Task.detached(priority: .utility) { [weak self] in
            var sources = TinyCoverMeasure.Sources()
            var readSeconds = 0.0, decodeSeconds = 0.0, files = 0, made = 0, madeBytes = 0
            var batch: [(String, TinyImage)] = []
            for (index, item) in items.enumerated() {
                if Task.isCancelled { break }
                let readStart = CACurrentMediaTime()
                var data: Data?
                for (n, id) in item.sources.enumerated() {
                    if let url = file(id), let d = try? Data(contentsOf: url) {
                        data = d
                        if n == 0 { sources.small += 1 } else { sources.large += 1 }
                        break
                    }
                }
                readSeconds += CACurrentMediaTime() - readStart
                if let data {
                    files += 1
                    let start = CACurrentMediaTime()
                    let image = Self.thumbnail(data)
                    decodeSeconds += CACurrentMediaTime() - start
                    if let image {
                        made += 1
                        madeBytes += image.bytesPerRow * image.height
                        batch.append((item.key, TinyImage(image: image)))
                    } else {
                        sources.failed += 1
                    }
                } else {
                    sources.missing += 1
                }
                if batch.count >= 24 || index == items.count - 1, !batch.isEmpty {
                    let ready = batch
                    batch = []
                    await self?.keep(ready, generation: generation, added: added)
                }
            }
            let line = TinyCoverMeasure.line(
                items: items.count, reads: .init(files: files, seconds: readSeconds),
                sizes: [.init(side: CoverFlowTiny.side, made: made, seconds: decodeSeconds, bytes: madeBytes)], from: sources)
            await self?.ended(line: line, generation: generation)
        }
    }

    private func keep(_ batch: [(String, TinyImage)], generation: Int, added: @MainActor @Sendable () -> Void) {
        guard generation == self.generation else { return }
        for (key, tiny) in batch where images[key] == nil {
            images[key] = tiny.image
            bytes += tiny.image.bytesPerRow * tiny.image.height
        }
        added()
    }

    private func ended(line: String, generation: Int) {
        guard generation == self.generation else { return }
        building = nil
        PlayLog.shared.add(line + "; kept \(images.count) copies, " + String(format: "%.1f MB", Double(bytes) / 1_000_000))
        built?()
    }

    /// A cover that loaded and has no copy yet gets one, made from the loaded image off the main actor.
    func add(_ key: String, from image: CGImage, added: @escaping @MainActor @Sendable () -> Void) {
        guard images[key] == nil else { return }
        let generation = self.generation
        let full = TinyImage(image: image)
        Task.detached(priority: .utility) { [weak self] in
            guard let tiny = Self.scaled(full.image) else { return }
            await self?.keep([(key, TinyImage(image: tiny))], generation: generation, added: added)
        }
    }

    /// iOS warned that memory runs low: all copies go. The app builds them again.
    func drop() {
        generation += 1
        building?.cancel()
        building = nil
        images = [:]
        bytes = 0
    }

    /// A decoded image. CGImage is immutable, so it is safe to hand between actors; the wrapper
    /// only says so to the compiler (as `ArtworkLoader.Decoded`).
    struct TinyImage: @unchecked Sendable { let image: CGImage }

    /// The picture at most `CoverFlowTiny.side` pixels on its longer side, decoded now.
    nonisolated static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: CoverFlowTiny.side,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// `image` scaled to at most `CoverFlowTiny.side` pixels on its longer side, smoothly.
    nonisolated static func scaled(_ image: CGImage) -> CGImage? {
        let longer = max(image.width, image.height)
        guard longer > 0 else { return nil }
        let f = min(1, Double(CoverFlowTiny.side) / Double(longer))
        let w = max(1, Int((Double(image.width) * f).rounded())), h = max(1, Int((Double(image.height) * f).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }
}
