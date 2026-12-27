import ClasifyCore
import CoreGraphics
import Foundation
import ImageIO
import QuartzCore

/// CLA-308 part 1 (the phone, `Features.coverFlowTiny`): the small copy of every Cover Flow cover
/// (`CoverFlowTiny.side` pixels), in memory. Made in the background from the cover files on
/// disk (read only: no use date is written) and from each cover that loads. Tiny on disk (Jason
/// decided 2026-12-19 15:34 JST): the copies are also kept in one file (`TinyCoverFile`), read at
/// launch. On a memory warning the copies go; the app reads the file and builds the rest again.
@MainActor
final class TinyCoverTier {
    private(set) var images: [String: CGImage] = [:]
    /// The decoded bytes of all copies.
    private(set) var bytes = 0
    private var building: Task<Void, Never>?
    /// Bumped by `drop`, so a build or a copy that was under way when the copies went is not kept.
    private(set) var generation = 0

    func image(_ key: String) -> CGImage? { images[key] }

    /// Counts the changes of the copies (a copy kept, copies dropped), not the ones read from the
    /// file: the file is written only when this moved since the last write (`TinyCoverWrites`).
    private(set) var version = 0

    /// Copies read from the file: kept where there is no copy yet. They are no change to write.
    func load(_ copies: [String: TinyImage]) -> Int {
        var count = 0
        for (key, tiny) in copies where images[key] == nil {
            images[key] = tiny.image
            bytes += tiny.image.bytesPerRow * tiny.image.height
            count += 1
        }
        return count
    }

    /// Only the copies of `keys` stay (a cover that changed has a new key: its old copy goes).
    func keepOnly(_ keys: Set<String>) {
        let gone = images.keys.filter { !keys.contains($0) }
        guard !gone.isEmpty else { return }
        for key in gone {
            if let image = images.removeValue(forKey: key) { bytes -= image.bytesPerRow * image.height }
        }
        version += 1
    }

    /// The copies of `keys`, in that order, for the file.
    func copies(for keys: [String]) -> [(key: String, image: TinyImage)] {
        keys.compactMap { key in images[key].map { (key, TinyImage(image: $0)) } }
    }

    var isBuilding: Bool { building != nil }

    /// Makes the copies of `items` (nearest first) from their files on disk, off the main actor
    /// at utility priority, on one thread. `added` runs on the main actor after each batch, so
    /// the skins draw the new copies. One play-log line at the end (`TinyCoverMeasure.line`).
    /// Runs on the main actor when a build ends (not when `drop` stopped it).
    var built: (@MainActor () -> Void)?

    /// `own` (#1453): the picture of a cover stored with a song, which has no file.
    func build(_ items: [CoverFlowTiny.Item], file: @escaping @Sendable (String) -> URL?,
               own: @escaping @MainActor @Sendable (String) async -> TinyImage? = { _ in nil },
               added: @escaping @MainActor @Sendable () -> Void) {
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
                let picture = data == nil ? await Self.first(item.sources.filter(LibraryCover.isOne), own) : nil
                if picture != nil { sources.small += 1 }
                readSeconds += CACurrentMediaTime() - readStart
                if data != nil || picture != nil {
                    files += 1
                    let start = CACurrentMediaTime()
                    let image = data.map { Self.thumbnail($0) } ?? picture.flatMap { Self.scaled($0.image) }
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

    nonisolated private static func first(_ ids: [String], _ own: @MainActor @Sendable (String) async -> TinyImage?) async -> TinyImage? {
        for id in ids { if let picture = await own(id) { return picture } }
        return nil
    }

    private func keep(_ batch: [(String, TinyImage)], generation: Int, renew: Bool = false, added: @MainActor @Sendable () -> Void) {
        guard generation == self.generation else { return }
        for (key, tiny) in batch where renew || images[key] == nil {
            if let old = images[key] { bytes -= old.bytesPerRow * old.height }
            images[key] = tiny.image
            bytes += tiny.image.bytesPerRow * tiny.image.height
            version += 1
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
    /// `renew` (#1453): a picture stored with a song can change and keep its ID, so its copy from the
    /// file is replaced when the loaded picture is another one.
    func add(_ key: String, from image: CGImage, renew: Bool = false, added: @escaping @MainActor @Sendable () -> Void) {
        let old = images[key].map { TinyImage(image: $0) }
        guard old == nil || renew else { return }
        let generation = self.generation
        let full = TinyImage(image: image)
        Task.detached(priority: .utility) { [weak self] in
            guard let tiny = Self.scaled(full.image) else { return }
            if let old {
                guard Self.pixels(of: tiny, key: key) != Self.pixels(of: old.image, key: key) else { return }
            }
            await self?.keep([(key, TinyImage(image: tiny))], generation: generation, renew: old != nil, added: added)
        }
    }

    /// iOS warned that memory runs low: all copies go. The app builds them again.
    func drop() {
        generation += 1
        building?.cancel()
        building = nil
        images = [:]
        bytes = 0
        version += 1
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
                                      bitmapInfo: bitmapInfo.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }

    /// The pixel format of `scaled` and of the file: 8-bit BGRA, premultiplied, sRGB.
    nonisolated static let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)

    /// A copy's pixels for the file, in `bitmapInfo`'s format at its own size (drawn again, so a
    /// copy decoded in another format is stored the same way). Nil if it is larger than a copy.
    nonisolated static func pixels(of image: CGImage, key: String) -> TinyCoverPack.Copy? {
        let w = image.width, h = image.height
        guard (1...CoverFlowTiny.side).contains(w), (1...CoverFlowTiny.side).contains(h),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: bitmapInfo.rawValue),
              let data = context.data
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return TinyCoverPack.Copy(key: key, width: w, height: h, bytesPerRow: w * 4, pixels: Data(bytes: data, count: w * 4 * h))
    }
}
