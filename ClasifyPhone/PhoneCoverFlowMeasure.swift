import ClasifyCore
import Foundation
import ImageIO
import QuartzCore

/// CLA-308, CLA-364: the app's one display link. It runs only while the Cover Flow strip glides
/// (the probe starts it at a glide's first frame; it stops at the first tick after the strip rests,
/// or after `CoverFlowGlide.idle` with no frame) or while a screen move holds the 120 Hz request
/// (`FrameRateRequests`, begun and ended by the skin's `MoveProbe`). It feeds the glide line its
/// ticks and the move line its frame periods, so the link that asks is the one that measures.
/// With `Features.fastFrames` (the phone) it asks for 80-120 Hz, Apple's range for high-impact
/// animations; the display follows the highest request in the app, and Low Power Mode or heat still
/// hold 60. With the switch off it asks for at most 60, as the CLA-308 measure did.
@MainActor
final class PhoneFrameRate: NSObject {
    let probe = CoverFlowGlideProbe()
    let requests: FrameRateRequests
    private var link: CADisplayLink?

    init(fastFrames: Bool) {
        requests = FrameRateRequests(enabled: fastFrames, now: { CACurrentMediaTime() })
        super.init()
        probe.asked = requests.request.glideAsked
        probe.onGlideStart = { [weak self] in self?.start() }
        requests.onMoveStart = { [weak self] in self?.start() }
    }

    private func start() {
        // Codex on #977: away from the front or dark, nothing starts the link again.
        guard link == nil, !requests.request.held else { return }
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.preferredFrameRateRange = requests.request.enabled
            ? CAFrameRateRange(minimum: Float(FrameRateRequest.minimum), maximum: Float(FrameRateRequest.maximum),
                               preferred: Float(FrameRateRequest.preferred))
            : CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func step(_ link: CADisplayLink) {
        guard !requests.request.held else { return stop() }
        let period = link.targetTimestamp - link.timestamp
        let gliding = probe.tick(at: link.timestamp, period: period)
        let moving = requests.tick(at: link.timestamp, period: period, gliding: false)
        if !gliding && !moving { stop() }
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    /// True while the app is not in front or the screen is dark (Screen On): no request and no
    /// link, also for a move or a glide that begins then. False: back in front and lit. While
    /// held the glide line gets no display ticks.
    func hold(_ held: Bool) {
        requests.setHeld(held)
        if held {
            stop()
        } else if probe.moving(at: CACurrentMediaTime()) {
            start()  // Codex on #977: a glide that went on while held gets its link back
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
