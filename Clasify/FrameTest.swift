import AppKit
import ClasifyCore
import ClasifySkins
import QuartzCore
import SwiftUI

/// CLA-196 (the window frame test, Jason OK 01:17 JST 12-04): with the test flag `frametest.on`
/// (UserDefaults, read only, off by default; on the pre-1.0 removal list) the app opens on
/// Settings with the Body row selected and switches Body 5 times (ending on the Nano), then twice
/// more in quick pairs (the second pick at a spin's end), then turns
/// the color on the Color row, with the input the Return key and the wheel send: on the Nano,
/// then back on the Classic (Jason OK 13:14 JST 12-04: color turns on both bodies). Each body gets
/// a second pick after 90° (a follow-up spin runs) and a second pick in the spin's first frames
/// (before 2°); the Nano also a single pick. The Classic's run twice: with its window at the
/// screen's top, then lowered (`lowerWindow`). Last, a Pink Nano near the menu bar switches to
/// the Classic (`raiseWindow`).
/// It writes one line for each 3D frame and each room or window change to stdout, with the time
/// on the same clock as a screen capture's frames (`CACurrentMediaTime`). It writes no file: the
/// CI script reads stdout and captures the window itself (`scripts/frame-test`).
/// With the flag off, none of this runs.
@MainActor enum FrameTest {
    static let on = UserDefaults.standard.bool(forKey: "frametest.on")
    /// The skin's input (`K3DSpikeSkin.input`), set when the skin shows.
    static var input: ((Action) -> Void)?
    /// When the first switch comes, after the launch; then the time between switches.
    static let firstSwitch = 5.0, between = 2.2, bodySwitches = 5
    /// Color turns: the time between them, and when the second pick comes: after 90° of the
    /// Settings spin (0.15 s fade, then 90° at 0.25 s of its 0.5 s turn), or before its turn starts.
    static let colorBetween = 1.4, pairBetween = 1.8, afterMiddle = 0.5, beforeTurn = 0.12

    /// Settings, with the Body row selected, over the main menu.
    static func state() -> AppState {
        var s = AppState()
        s.settings = ClasifyCore.Settings(from: UserDefaults.standard)
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).firstIndex(of: .body) ?? 0
        return s
    }

    /// Starts the log and the switches.
    static func start() {
        K3DFrameLog.sink = { log($0) }
        startHeartbeat()
        watchRunLoop()
        // Reduce Motion or no Metal makes a Body switch plain (no spin): the log says which.
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        log("start body.on=\(UserDefaults.standard.string(forKey: "body.on") ?? "-") reduceMotion=\(reduce) canDraw=\(K3DFlip.canDraw)")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(firstSwitch))
            guard let input else { return log("error no input") }
            // CLA-299 (log only): a pick, with how long the store's send took on the main thread.
            @MainActor func select() {
                let start = CACurrentMediaTime()
                K3DFrameLog.sentAt = start
                input(.select)
                log("sendTime action=select ms=\(String(format: "%.1f", (CACurrentMediaTime() - start) * 1000))")
            }
            var n = 0
            @MainActor func next(_ kind: String) {
                n += 1
                log("switch \(n) \(kind)")
            }
            for _ in 1...bodySwitches {
                next("body")
                select()
                try? await Task.sleep(for: .seconds(between))
            }
            // Jason's recording 23:15 JST 12-04 (beta 585): Body pressed again just after a Body
            // spin ended. Two quick pairs: the second pick 50 ms after the first spin's end, then
            // 80 ms before it (in its end fade). Each pair goes there and back: still on the Nano.
            let spin = K3DFlip.spinSettings + 2 * K3DFlip.spinFade
            for second in [spin + 0.05, spin - 0.08] {
                next("body")
                select()
                try? await Task.sleep(for: .seconds(second))
                next("body")
                select()
                try? await Task.sleep(for: .seconds(between))
            }
            /// A second pick after 90° (a follow-up spin runs), then one before 2°.
            @MainActor func pairs() async {
                for (kind, second) in [("chain", afterMiddle), ("double", beforeTurn)] {
                    next(kind)
                    select()
                    try? await Task.sleep(for: .seconds(second))
                    select()
                    try? await Task.sleep(for: .seconds(pairBetween))
                }
            }
            // The Nano: one single pick, then the pairs.
            input(.wheel(1))  // the Color row, under Body
            try? await Task.sleep(for: .seconds(0.5))
            next("color")
            select()
            try? await Task.sleep(for: .seconds(colorBetween))
            await pairs()
            // One more Body switch, to the Classic. Its pairs run with the window at the screen's
            // top (3 pt of room above it: the spin shrinks to fit), then with the window lowered.
            input(.wheel(-1))  // the Body row
            try? await Task.sleep(for: .seconds(0.5))
            next("body")
            select()
            try? await Task.sleep(for: .seconds(between))
            input(.wheel(1))
            try? await Task.sleep(for: .seconds(0.5))
            await pairs()
            lowerWindow()
            try? await Task.sleep(for: .seconds(0.5))
            await pairs()
            // Jason's recording 23:15 JST 12-04: the first Body switch after launch, a Pink Nano
            // near the menu bar to the Classic. Body to the Nano, its color to Pink (not logged:
            // Black, Silver, Pink), the window to the screen's top, then Body to the Classic.
            input(.wheel(-1))
            try? await Task.sleep(for: .seconds(0.5))
            next("body")
            select()
            try? await Task.sleep(for: .seconds(between))
            input(.wheel(1))
            try? await Task.sleep(for: .seconds(0.5))
            for _ in 1...2 {
                select()
                try? await Task.sleep(for: .seconds(colorBetween))
            }
            input(.wheel(-1))
            try? await Task.sleep(for: .seconds(0.5))
            raiseWindow()
            try? await Task.sleep(for: .seconds(0.5))
            next("top")
            select()
            try? await Task.sleep(for: .seconds(between))
            log("done")
        }
    }

    /// The Classic's window on the runner's 768 pt screen sits at the screen's top, with 3 pt of
    /// room above it for a spin (`K3DRoom.fit`, the spin shrinks: `K3DRoom.spinFit`). For the
    /// full-room case the window goes down 40 pt, so it has about 43 pt of room above, more than
    /// the Classic grows near 90° (15 pt): no shrink. Its device stays on screen.
    private static func lowerWindow() {
        guard let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.level == .normal && $0.isVisible }) else {
            return log("error no window to lower")
        }
        var frame = window.frame
        frame.origin.y -= 40
        // Logged before the move: the capture's first frame after it must come after this time.
        log("moveWindow window=\(text(frame))")
        timed("FrameTest.lowerWindow") { window.setFrame(frame, display: true) }
    }

    /// The Nano's window up to 37.5 pt under the top of the screen's visible area, as in Jason's
    /// recording. The Classic is 95 pt taller: keeping the center, its window's top goes 47.5 pt
    /// up, and macOS keeps a window under the menu bar, so it pushes the window 10 pt down.
    private static func raiseWindow() {
        guard let window = NSApp.windows.first(where: { !($0 is NSPanel) && $0.level == .normal && $0.isVisible }),
              let top = window.screen?.visibleFrame.maxY else { return log("error no window to raise") }
        var frame = window.frame
        frame.origin.y = top - 37.5 - frame.height
        log("moveWindow window=\(text(frame))")
        timed("FrameTest.raiseWindow") { window.setFrame(frame, display: true) }
    }

    // CLA-299 (log only, CTO 07:26 JST 12-16): lines that say where the main thread was during a
    // stall (frametest run 4 of the fix series: nothing logged for ~460 ms after a window grew).
    // The analyzer reads none of them: their words avoid every word it looks for.

    /// Runs a window size or place change and logs when it started, how long it took, and the
    /// call it is in. With the flag off it only runs the change.
    static func timed(_ call: String, _ change: () -> Void) {
        guard on else { return change() }
        let start = CACurrentMediaTime()
        change()
        log("setFrameTime call=\(call) start=\(String(format: "%.4f", start)) ms=\(String(format: "%.1f", (CACurrentMediaTime() - start) * 1000))")
    }

    /// The main thread's heartbeat: a 25 ms timer that logs only a gap over 75 ms (the main
    /// thread was busy or blocked), with when the gap started and how long it was. CTO 08:12 JST
    /// 12-16: 25 / 75 sees every block of ~100 ms (50 / 150 missed the 92 and 129 ms draw gaps).
    static let heartbeat = 0.025, heartbeatLate = 0.075
    private static var lastHeart = 0.0

    private static func startHeartbeat() {
        lastHeart = CACurrentMediaTime()
        let timer = Timer(timeInterval: heartbeat, repeats: true) { _ in
            MainActor.assumeIsolated { FrameTest.heartbeatFired() }
        }
        RunLoop.main.add(timer, forMode: .common)  // also while a window resizes or a menu tracks
    }

    private static func heartbeatFired() {
        let now = CACurrentMediaTime()
        defer { lastHeart = now }
        guard now - lastHeart > heartbeatLate else { return }
        log("mainGap from=\(String(format: "%.4f", lastHeart)) ms=\(String(format: "%.0f", (now - lastHeart) * 1000))")
    }

    // CLA-405 (log only, CTO 20:40 JST 12-26): what the main thread did in a turn's gap of over
    // 100 ms ("mainDid"), from the steps of its run loop and its CPU time. The analyzer does not
    // read the line.
    private static var phases = K3DMainPhases()

    private static func watchRunLoop() {
        // Before every other observer: a step begins. After every other one: the drawing and Core
        // Animation's commit, which are observers too, are over.
        observe(order: .min) { step in
            switch step {
            case .beforeWaiting, .exit: .display
            case .afterWaiting: .woke
            case .entry, .beforeSources: .sources
            default: nil
            }
        }
        observe(order: .max) { step in
            switch step {
            case .beforeWaiting: .asleep
            case .exit: .event
            default: nil
            }
        }
        K3DFrameLog.longGap = { from, to in log(phases.line(from: from, to: to, cpu: cpuTime())) }
    }

    private static func observe(order: CFIndex, _ phase: @escaping (CFRunLoopActivity) -> K3DMainPhases.Phase?) {
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.allActivities.rawValue, true, order) { _, step in
            // An observer of the main run loop runs on the main thread.
            MainActor.assumeIsolated {
                if let phase = phase(step) { phases.enter(phase, at: CACurrentMediaTime(), cpu: cpuTime()) }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    /// The CPU time of the thread that asks (the main thread here), in seconds.
    private static func cpuTime() -> Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9 }

    /// One line on stdout, only with the flag on.
    static func log(_ line: @autoclosure () -> String) {
        guard on else { return }
        let text = "FRAMETEST t=\(String(format: "%.4f", CACurrentMediaTime())) \(line())\n"
        FileHandle.standardOutput.write(Data(text.utf8))
    }

    /// A date on the log's clock (`CACurrentMediaTime`).
    static func media(_ date: Date) -> String { String(format: "%.4f", CACurrentMediaTime() + date.timeIntervalSinceNow) }

    static func text(_ r: EdgeInsets) -> String { "\(f(r.top)),\(f(r.leading)),\(f(r.bottom)),\(f(r.trailing))" }
    static func text(_ s: CGSize) -> String { "\(f(s.width))x\(f(s.height))" }
    static func text(_ r: NSRect) -> String { "\(f(r.minX)),\(f(r.minY)),\(f(r.width))x\(f(r.height))" }
    private static func f(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
}
