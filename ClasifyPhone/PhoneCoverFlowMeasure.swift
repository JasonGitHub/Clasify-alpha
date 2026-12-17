import ClasifyCore
import Foundation
import ImageIO
import QuartzCore

/// CLA-308, CLA-364 (log only, CTO 12-17): the display link for the Cover Flow glide line
/// (`CoverFlowGlide`). It runs only while the strip glides: the probe starts it at a glide's
/// first frame, and it stops itself at the first tick after the strip rests (or after
/// `CoverFlowGlide.idle` with no frame). It asks for at
/// most 60 Hz, the rate of the screen moves in the play log, so it does not raise the screen's rate
/// while it measures.
@MainActor
final class PhoneGlideTicks: NSObject {
    let probe = CoverFlowGlideProbe()
    private var link: CADisplayLink?

    override init() {
        super.init()
        probe.onGlideStart = { [weak self] in self?.start() }
    }

    private func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        guard probe.tick(at: link.timestamp, period: link.targetTimestamp - link.timestamp) else {
            link.invalidate()
            self.link = nil
            return
        }
    }
}

/// CLA-308 plan-2 (log only, CTO 12-17): once after launch, how long a small picture of every
/// Cover Flow item takes to make from the cover files on disk, at 96 and 128 px, and its memory
/// (`TinyCoverMeasure`). It reads the files directly (the store's use dates are not written), off
/// the main actor at utility priority, on one thread, and drops each picture at once: nothing is
/// kept or drawn.
enum PhoneTinyCoverMeasure {
    /// Each item's two cover files: the small one, else the large one.
    struct Item: Sendable {
        let small: URL?
        let large: URL?
    }

    /// Runs the measure and writes its play log line.
    static func run(_ items: [Item]) {
        Task.detached(priority: .utility) {
            PlayLog.shared.add(measure(items))
        }
    }

    /// Each file is read once, timed apart; both sizes are made from the same bytes, each size's
    /// decode timed on its own. All on this one thread.
    private static func measure(_ items: [Item]) -> String {
        var sources = TinyCoverMeasure.Sources()
        let sides = TinyCoverMeasure.sides
        var readSeconds = 0.0, files = 0
        var decodeSeconds = [Double](repeating: 0, count: sides.count)
        var made = [Int](repeating: 0, count: sides.count)
        var bytes = [Int](repeating: 0, count: sides.count)
        for item in items {
            let readStart = CACurrentMediaTime()
            let small = item.small.flatMap { try? Data(contentsOf: $0) }
            let data = small ?? item.large.flatMap { try? Data(contentsOf: $0) }
            readSeconds += CACurrentMediaTime() - readStart
            if small != nil { sources.small += 1 } else if data != nil { sources.large += 1 } else { sources.missing += 1 }
            guard let data else { continue }
            files += 1
            var failed = false
            for (index, side) in sides.enumerated() {
                let start = CACurrentMediaTime()
                let image = thumbnail(data, side: side)
                decodeSeconds[index] += CACurrentMediaTime() - start
                guard let image else {
                    failed = true
                    continue
                }
                made[index] += 1
                bytes[index] += image.bytesPerRow * image.height
            }
            if failed { sources.failed += 1 }
        }
        let sizes = sides.indices.map {
            TinyCoverMeasure.Size(side: sides[$0], made: made[$0], seconds: decodeSeconds[$0], bytes: bytes[$0])
        }
        return TinyCoverMeasure.line(items: items.count, reads: .init(files: files, seconds: readSeconds), sizes: sizes, from: sources)
    }

    /// The picture at most `side` pixels on its longer side, decoded now (on this thread).
    private static func thumbnail(_ data: Data, side: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
