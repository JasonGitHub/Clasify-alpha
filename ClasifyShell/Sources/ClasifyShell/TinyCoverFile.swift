import ClasifyCore
import CoreGraphics
import Foundation

/// Tiny on disk (Jason decided 2026-12-19 15:34 JST): the iPhone's small Cover Flow copies in one
/// file in the Caches folder (`TinyCoverPack.name`, layout there), beside the cover files. Read at
/// launch, mapped: only the index is read then, and each copy's pixels come in when it is first
/// drawn (no decode, no copy). Written in pieces to a new file that then takes the old one's
/// place, removed at a sign-out. If iOS empties the Caches folder, the copies are built again as before. An actor,
/// so the work runs off the main actor and one write ends before the next. Each call gives its
/// play-log line: counts, sizes and times only.
public actor TinyCoverFile {
    public nonisolated let url: URL

    public init(url: URL) { self.url = url }

    /// The file in the app's Caches folder, or nil when there is none.
    public static func inCaches() -> TinyCoverFile? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return TinyCoverFile(url: caches.appendingPathComponent(TinyCoverPack.name))
    }

    /// The copies by key, or nil when there is no file or it is not whole (then it is as absent).
    func read() -> (copies: [String: TinyCoverTier.TinyImage]?, line: String) {
        let started = ContinuousClock.now
        guard let mapped = try? NSData(contentsOf: url, options: .alwaysMapped) else { return (nil, "small copies file: none") }
        let bytes = UnsafeRawBufferPointer(start: mapped.bytes, count: mapped.length)
        guard let entries = TinyCoverPack.index(bytes), let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            return (nil, "small copies file: did not decode, " + Self.mb(mapped.length))
        }
        var copies: [String: TinyCoverTier.TinyImage] = [:]
        copies.reserveCapacity(entries.count)
        for entry in entries {
            // Each copy's pixels stay in the mapped file; its provider keeps the mapping alive.
            let info = Unmanaged.passRetained(mapped).toOpaque()
            guard let provider = CGDataProvider(dataInfo: info, data: mapped.bytes + entry.offset, size: entry.length,
                                                releaseData: { info, _, _ in
                                                    if let info { Unmanaged<NSData>.fromOpaque(info).release() }
                                                }) else {
                Unmanaged<NSData>.fromOpaque(info).release()
                continue
            }
            guard let image = CGImage(width: entry.width, height: entry.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: entry.bytesPerRow, space: space, bitmapInfo: TinyCoverTier.bitmapInfo,
                                      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { continue }
            copies[entry.key] = TinyCoverTier.TinyImage(image: image)
        }
        return (copies, "small copies file: read \(copies.count) copies, " + Self.mb(mapped.length) + ", \(PlayLog.ms(since: started)) ms")
    }

    /// Writes `images` (in order, at most `TinyCoverPack.maxCopies`) as raw pixels. CTO on #1070:
    /// streamed (`TinyCoverPack.stream`): the index, then one copy's pixels at a time, drawn just
    /// before they go to a temporary file beside the old one; then the temporary file takes the
    /// old one's place in one step (`rename`). So only one copy (64 KB) is in memory beside the
    /// copies themselves, also when the app goes to the background. The old file stays if the
    /// write fails.
    func write(_ images: [(key: String, image: TinyCoverTier.TinyImage)]) -> String {
        let started = ContinuousClock.now
        let byKey = Dictionary(images.map { ($0.key, $0.image.image) }, uniquingKeysWith: { first, _ in first })
        // `pixels(of:)` draws each copy at its own size, 4 bytes a pixel.
        let heads = TinyCoverPack.kept(images.map {
            TinyCoverPack.Head(key: $0.key, width: $0.image.image.width, height: $0.image.image.height,
                               bytesPerRow: $0.image.image.width * 4)
        })
        let temp = url.appendingPathExtension("part")
        do {
            guard FileManager.default.createFile(atPath: temp.path, contents: nil) else { return "small copies file: write failed" }
            let handle = try FileHandle(forWritingTo: temp)
            let bytes: Int
            do {
                bytes = try TinyCoverPack.stream(heads, pixels: { head in
                    autoreleasepool { byKey[head.key].flatMap { TinyCoverTier.pixels(of: $0, key: head.key)?.pixels } }
                }, write: { try handle.write(contentsOf: $0) })
                try handle.close()
            } catch {
                try? handle.close()
                throw error
            }
            guard rename(temp.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
            return "small copies file: wrote \(heads.count) copies, " + Self.mb(bytes) + ", \(PlayLog.ms(since: started)) ms"
        } catch {
            try? FileManager.default.removeItem(at: temp)
            return "small copies file: write failed"
        }
    }

    public func remove() -> String {
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: url.appendingPathExtension("part"))  // a write cut short
        return "small copies file: removed at sign-out"
    }

    static func mb(_ bytes: Int) -> String { String(format: "%.1f MB", Double(bytes) / 1_000_000) }
}
