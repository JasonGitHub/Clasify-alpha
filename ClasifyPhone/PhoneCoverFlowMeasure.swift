import ClasifyCore
import Foundation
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
    /// First run 120: the app's one link, for the first run's log lines (`PhoneDevice.logFirstRun`).
    static weak var current: PhoneFrameRate?

    init(fastFrames: Bool) {
        requests = FrameRateRequests(enabled: fastFrames, now: { CACurrentMediaTime() })
        super.init()
        probe.asked = requests.request.glideAsked
        probe.onGlideStart = { [weak self] in self?.start() }
        requests.onMoveStart = { [weak self] in self?.start() }
        Self.current = self
    }

    /// First run 120 (Jason "2 yes figure it out", 12-18): the first run asks until `until`
    /// (`AppState.firstRunFastUntil`, on the state's clock, read at `now` on it); nil asks no more.
    /// The link starts when the request asks; it stops by itself at the first tick after `until`.
    func firstRun(until: Double?, now: Double) {
        let media = CACurrentMediaTime()
        if requests.fast(until: until.map { media + ($0 - now) }) { start() }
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
        } else if probe.moving(at: CACurrentMediaTime()) || requests.request.fastOn(at: CACurrentMediaTime()) {
            start()  // Codex on #977: a glide that went on while held gets its link back; first run 120: so does the first run
        }
    }
}
