import ClasifyCore
import ClasifySkins
import Foundation
import QuartzCore
import UIKit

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
    /// Move-120 (log only, a test): way B's UIKit update link, only while a B move runs.
    private var update: UIUpdateLink?
    /// Move-120: the moving screen's drawn place at the last tick of the running move.
    private var lastPlace: CGPoint?
    /// Move-120 probe (C): the clock marker's drawn place at the last tick of the running C move.
    private var lastClock: CGPoint?
    /// First run 120: the app's one link, for the first run's log lines (`PhoneDevice.logFirstRun`).
    static weak var current: PhoneFrameRate?
    /// Move-120 plan 3 (a test build, CTO 12-19): the move clock. The skin gets it only while the
    /// Click lab switch "Clock moves (test)" is on (`PhoneModel.clockMoves`); each link tick sets its time.
    let driver = MoveDriver()
    /// Move-120 plan 3: the watch that ends a clocked move with no tick for `MoveDriver.stall`.
    private var watch: Task<Void, Never>?

    init(fastFrames: Bool) {
        requests = FrameRateRequests(enabled: fastFrames, now: { CACurrentMediaTime() })
        super.init()
        probe.asked = requests.request.glideAsked
        probe.onGlideStart = { [weak self] in self?.start() }
        requests.onMoveStart = { [weak self] in
            self?.start()
            self?.followKind()  // move-120: way B starts with the move, not a tick later
        }
        driver.onBegin = { [weak self] in self?.clockBegan() }
        Self.current = self
    }

    /// Move-120 plan 3: a clocked move began: the link runs for it, and the watch ends it at its
    /// end place if no tick comes for `MoveDriver.stall` (link held, app away, main thread late).
    private func clockBegan() {
        start()
        guard watch == nil else { return }
        watch = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard let self else { return }
                if !self.driver.check(at: CACurrentMediaTime()) { break }
            }
            self?.watch = nil
        }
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
        driver.tick(at: link.targetTimestamp)  // move-120 plan 3: the frame this tick prepares
        countDrawnStep()
        stepClock()
        let gliding = probe.tick(at: link.timestamp, period: period)
        let moving = requests.tick(at: link.timestamp, period: period, gliding: false)
        followKind()
        if !gliding && !moving && !driver.running { stop() }
    }

    private func stop() {
        link?.invalidate()
        link = nil
        stopUpdate()
        lastPlace = nil
        lastClock = nil
    }

    /// Move-120 probe (plan 2, S2/S3): during a C move, count a tick at which the clock marker
    /// is drawn at a new place, then move it again (`MoveClock`, no animation).
    private func stepClock() {
        guard requests.moveKind == .c, let place = ClockMarkerView.current?.drawnPlace() else {
            lastClock = nil
            return
        }
        if let lastClock, lastClock != place { requests.ourStep() }
        lastClock = place
        MoveClock.shared.step += 1  // a plain state change: no animation is in effect here
    }

    /// Move-120: a tick at which the moving screen's drawn place (`MoveMarkerView`, read from
    /// its presentation layer) is not where it was at the last tick counts as a drawn step.
    private func countDrawnStep() {
        guard requests.moveKind != nil, let place = MoveMarkerView.newest?.drawnPlace() else {
            lastPlace = nil
            return
        }
        if let lastPlace, lastPlace != place { requests.drawnStep() }
        lastPlace = place
    }

    /// Move-120: way B's update link runs exactly while a B move asks, and never in Low Power
    /// Mode (the same rules as way A: app in front, screen lit, switch on, under the cap).
    private func followKind() {
        if requests.moveKind == .b && !ProcessInfo.processInfo.isLowPowerModeEnabled {
            startUpdate()
        } else {
            stopUpdate()
        }
    }

    private func startUpdate() {
        guard update == nil, let window = MoveMarkerView.newest?.window ?? Self.keyWindow else { return }
        let update = UIUpdateLink(view: window, actionTarget: self, selector: #selector(updateTick(_:_:)))
        update.preferredFrameRateRange = CAFrameRateRange(minimum: Float(FrameRateRequest.minimum),
                                                          maximum: Float(FrameRateRequest.maximum),
                                                          preferred: Float(FrameRateRequest.preferred))
        update.requiresContinuousUpdates = true
        update.isEnabled = true
        self.update = update
    }

    private func stopUpdate() {
        update?.isEnabled = false
        update = nil
    }

    /// Way B asks for the UI update cycle at 120. Move-120 probe (S1): each callback is counted,
    /// so the line shows whether B ran and how often.
    @objc private func updateTick(_ link: UIUpdateLink, _ info: UIUpdateInfo) { requests.updateTick() }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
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
