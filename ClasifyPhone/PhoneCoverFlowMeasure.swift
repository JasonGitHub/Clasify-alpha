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
    /// Smooth moves C2: the link runs; cover arrivals wait for its next tick (`onFrame`).
    var linkRuns: Bool { link != nil }
    /// Smooth moves C2: each link tick, and the link's end (the cover loader's `flushArrivals`).
    var onFrame: (@MainActor () -> Void)?
    /// Move-120: each marker's drawn place at the last tick of the running move.
    private var lastPlaces: [ObjectIdentifier: CGPoint] = [:]
    /// First run 120: the app's one link, for the first run's log lines (`PhoneDevice.logFirstRun`).
    static weak var current: PhoneFrameRate?
    /// Move-120 plan 3: the move clock the push, the pop and the doors take their place from
    /// (`PhoneModel.moveDriver`); each link tick sets its time.
    let driver = MoveDriver()
    /// Move-120 plan 3: the watch that ends a clocked move with no tick for `MoveDriver.stall`.
    private var watch: Task<Void, Never>?

    init(fastFrames: Bool) {
        requests = FrameRateRequests(enabled: fastFrames, now: { CACurrentMediaTime() })
        super.init()
        probe.asked = requests.request.glideAsked
        probe.onGlideStart = { [weak self] in
            self?.start()
            self?.timeWork(at: CACurrentMediaTime())  // smooth moves PR 1 (log only)
        }
        requests.onMoveStart = { [weak self] in
            self?.start()
            self?.timeWork(at: CACurrentMediaTime())
        }
        // Smooth moves PR 1: the gaps line. Gap fields (CTO 12-20, log only): with the thermal state.
        probe.note = { MainWork.shared.note(from: $0, to: $1, top: 3) + " thermal " + PhoneThermal.word(ProcessInfo.processInfo.thermalState) }
        driver.onBegin = { [weak self] in self?.clockBegan() }
        Self.current = self
        // 60 Hz fault (build 140): the strip moves on the clock only above 60 Hz, so read the
        // screen now and again when Low Power Mode turns on or off.
        stripWay()
        power = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stripWay() }
        }
    }

    /// Root fix proof (CTO 12-19): the hidden Click lab row "Strip on clock at 60 Hz", off by
    /// default. Remove before 1.0.
    static let clock60Key = LabSwitches.clock60Key

    /// The Low Power Mode watch (`stripWay`).
    private var power: (any NSObjectProtocol)?
    /// 60 Hz fault: the link's frame time at its last tick, with the fast range asked (`stripWay`).
    private var period: Double?

    /// 60 Hz fault (build 140): `MoveDriver.stripClock` from the screen's top rate and Low Power Mode.
    /// With no screen yet (the app starts before its scene) it keeps the way it has.
    func stripWay() {
        // Root fix proof: the hidden Click lab switch keeps the strip on the clock at 60 Hz.
        let force = PhoneModel.labs.clock60(stored: UserDefaults.standard.bool(forKey: Self.clock60Key))  // off in the store build
        probe.clock60 = force
        guard let screen = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.screen }).first
        else { return }
        let on = Features.stripOnClock(screenMax: screen.maximumFramesPerSecond,
                                       lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, period: period,
                                       force: force)
        if driver.stripClock != on { driver.stripClock = on }
    }

    /// Move-120 plan 3: a clocked move began: the link runs for it, and the watch ends it at its
    /// end place if no tick comes for `MoveDriver.stall` (link held, app away, main thread late).
    private func clockBegan() {
        start()
        timeWork(at: CACurrentMediaTime())  // smooth moves PR 1 (log only)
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
        // 60 Hz fault: heat or Low Power Mode hold the screen at 60 (frame time over 1/90 s).
        if requests.request.enabled, (period < 1.0 / 90) != (self.period.map { $0 < 1.0 / 90 }) {
            self.period = period
            stripWay()
        }
        // CLA-385 (log only): the link's own work, a span in the move lines' slow steps.
        let (gliding, moving) = MainWork.shared.measure("move:link") {
            onFrame?()  // smooth moves C2: the covers that arrived since the last tick, in this frame
            driver.tick(at: link.targetTimestamp, period: period)  // move-120 plan 3: the frame this tick prepares
            countDrawnStep(at: link.timestamp)
            let gliding = probe.tick(at: link.timestamp, period: period)
            return (gliding, requests.tick(at: link.timestamp, period: period, gliding: false))
        }
        timeWork(at: link.timestamp)  // smooth moves PR 1 (log only)
        if !gliding && !moving && !driver.running { stop() }
    }

    /// Smooth moves PR 1 (log only): `MainWork` times the main thread while a screen move, a move
    /// clock hold or a Cover Flow glide runs, and `MainWork.linger` after. The link's ticks, a
    /// move's or glide's start and the app's beat call it, so it also turns off with no link.
    func timeWork(at now: Double) {
        MainWork.shared.active(driver.running || probe.moving(at: now) || requests.moveAsks, now: now)
    }

    private func stop() {
        link?.invalidate()
        link = nil
        lastPlaces = [:]
        onFrame?()  // smooth moves C2: no arrival waits for a tick that will not come
    }

    /// Move-120: a tick at which a marker (`MoveMarkerView`, read from its presentation layer)
    /// is not where it was at the last tick counts as one drawn step of the running move.
    private func countDrawnStep(at time: Double) {
        guard requests.moveAsks else {
            lastPlaces = [:]
            return
        }
        var places: [ObjectIdentifier: CGPoint] = [:]
        var moved = false
        for marker in MoveMarkerView.all.allObjects {
            guard let place = marker.drawnPlace() else { continue }
            let id = ObjectIdentifier(marker)
            if let last = lastPlaces[id], last != place { moved = true }
            places[id] = place
        }
        if moved { requests.drawnStep(at: time) }
        lastPlaces = places
    }

    /// True while the app is not in front or the screen is dark (Screen On): no request and no
    /// link, also for a move or a glide that begins then. False: back in front and lit. While
    /// held the glide line gets no display ticks.
    func hold(_ held: Bool) {
        requests.setHeld(held)
        if !held { stripWay() }  // 60 Hz fault: the scene is there now
        if held {
            stop()
        } else if probe.moving(at: CACurrentMediaTime()) || requests.request.fastOn(at: CACurrentMediaTime())
                    || requests.request.innerOn(at: CACurrentMediaTime()) {
            // Codex on #977: a glide that went on while held gets its link back; first run 120: so
            // does the first run; #1241: and the album screen's move.
            start()
        }
    }
}

/// Gap fields (CTO 12-20, log only): the device's thermal state in one word for the gaps line.
enum PhoneThermal {
    static func word(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }
}
