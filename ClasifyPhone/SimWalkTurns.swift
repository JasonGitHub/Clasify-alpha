#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import ClasifySkins
import SwiftUI
import UIKit

/// CLA-414: rows of the last step stayed over the new ones on a fast turn of the wheel. A made finger
/// (`WalkFinger`) turns the wheel in Songs of the large library, through UIKit and the wheel's own drag.
/// After every drawing the check compares the texts at each height with the list at rest: a row that did
/// not leave adds its texts.
/// Steps "turn …" fail when one drawing differs. The log line gives the time from the finger's
/// move to the wheel's click, which the store asks for with the step.
extension SimWalkRun {
    /// phone.yml ends the app 300 s after its start: this part begins only with time for it.
    static let turnsLatest = 230.0

    func turns() async {
        guard elapsed < Self.turnsLatest else {
            return PlayLog.shared.add("simwalk turn: NOT RUN, the walk took \(Int(elapsed)) s")
        }
        PlayLog.shared.add("simwalk turn: Reduce Motion \(UIAccessibility.isReduceMotionEnabled ? "on" : "off"), "
                           + "letters in lists \(s.features.letterLists ? "on" : "off")")
        SimWalkLibrary.own = nil
        step("turn library", await account(SimWalkLarge()))  // the other libraries' lists are too short for a fast turn
        SimWalkLibrary.large?.catalog.open()
        for (look, style) in [("dark", UIUserInterfaceStyle.dark), ("light", .light)] {
            Self.keyWindow?.overrideUserInterfaceStyle = style  // the app sends `.systemLook` itself
            for (name, degrees, frames, swipes) in [("quick", 18.0, 80, 1), ("swipes", 22, 8, 10)] {
                let opened = await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } })
                step("turn open \(look) \(name)", opened)
                await turn("\(look) \(name)", degrees: degrees, frames: frames, swipes: swipes, link: true)
                step("turn back \(look) \(name)", await backToMain())
            }
        }
        Self.keyWindow?.overrideUserInterfaceStyle = .unspecified
        step("turn library back", await account(nil))
    }

    /// The finger turns the wheel on the screen that shows: `degrees` for each of `frames` moves, then a
    /// lift, `swipes` times. `link`: the display link moves the finger, as the system gives touches with a
    /// frame; else a task does. True when each drawing had the list's rows, each in its place.
    @discardableResult func turn(_ name: String, degrees: Double, frames: Int, swipes: Int = 1, link: Bool = false) async -> Bool {
        _ = await until(10) { !self.s.top.loading }
        await wait(2)  // the slide and the scroll bar have ended
        let rest = Self.layers(), from = s.top.sel
        guard let window = Self.keyWindow, let wheel = Self.wheel(in: window) else {
            step("turn \(name) (no wheel)", false)
            return false
        }
        let box = wheel.convert(wheel.bounds, to: window), r = box.width * 0.36
        var angle = -20.0, moves: [Double] = [], missing: [String] = []
        func point() -> CGPoint { CGPoint(x: box.midX + r * cos(angle * .pi / 180), y: box.midY + r * sin(angle * .pi / 180)) }
        WheelAsMain.made = []
        let clicks = SimWalkSound.clickedAt.count, drawings = Drawings(rest: rest)
        // Check only: the finger's place comes from the clock, as a real finger's does. A frame that the
        // app misses does not slow it down, and each swipe starts at its own time.
        var ends: [Double] = [], begins: [Double] = [], letters: [String] = []
        if link {
            let period = frames + 6, start = ProcessInfo.processInfo.systemUptime
            var finger: WalkFinger?, swipe = -1, last = 0
            func go(to k: Int) {
                guard k > last else { return }
                // Missed frames come as several moves: one move of 180 degrees or more reads as a turn back.
                while last < k {
                    let frames = min(k - last, max(1, Int(120 / degrees)))
                    angle += degrees * Double(frames)
                    last += frames
                    moves.append(ProcessInfo.processInfo.systemUptime)
                    finger?.move(to: point())
                }
            }
            func end() {
                guard let up = finger else { return }
                go(to: frames - 1)
                if let move = moves.last { ends.append(move) }
                missing = up.missing
                up.lift()
                finger = nil
            }
            await Self.eachFrame {
                let frame = Int((ProcessInfo.processInfo.systemUptime - start) * 60 + 0.5), k = frame % period
                if let letter = self.s.listLetter ?? self.s.coverFlowLetter, letters.last != letter { letters.append(letter) }
                if frame / period != swipe { end() }
                guard frame / period < swipes else { return false }
                if k >= frames { end() } else if finger == nil {
                    (swipe, last) = (frame / period, 0)
                    begins.append(ProcessInfo.processInfo.systemUptime)
                    finger = WalkFinger(at: point(), in: window)
                } else { go(to: k) }
                return true
            }
        }
        for _ in 0..<(link ? 0 : swipes) {
            var finger: WalkFinger?, left = frames
            func move() {
                guard let finger else { finger = WalkFinger(at: point(), in: window); return }
                angle += degrees
                moves.append(ProcessInfo.processInfo.systemUptime)
                finger.move(to: point())
                left -= 1
            }
            if link {
                await Self.eachFrame { move(); return left > 0 }
            } else {
                while left > 0 { move(); await wait(1.0 / 60) }
            }
            finger?.lift()
            missing = finger?.missing ?? []
            await wait(0.05)
        }
        await wait(0.5)
        drawings.stop()
        // The first click after each move that has one before the next move.
        let clicked = SimWalkSound.clickedAt.dropFirst(clicks)
        let late = moves.indices.compactMap { i -> Double? in
            let next = i + 1 < moves.count ? moves[i + 1] : .infinity
            return clicked.first { $0 >= moves[i] && $0 < next }.map { ($0 - moves[i]) * 1000 }
        }.sorted()
        PlayLog.shared.add("simwalk turn \(name): sel \(from) to \(s.top.sel), \(drawings.count) drawings, at rest \(Self.count(rest)) layers, most \(drawings.most), "
                           + "move to click \(late.count) times, median \(Self.ms(late.isEmpty ? 0 : late[late.count / 2])) ms, "
                           + "longest \(Self.ms(late.last ?? 0)) ms, missing \(missing)")
        // Check only: the rows that the wheel's rule gives for the finger's own times, and for the times
        // the steps came. The list must have moved by the first.
        func rows(_ times: [Double]) -> Int { var speed = WheelSpeed(); return times.reduce(0) { $0 + speed.rows(at: $1) } }
        let made = WheelAsMain.made
        // From the finger's move to the wheel's own drag event, and each swipe's last move to the next one's first touch.
        let lag: [Double] = made.compactMap { (m: Double) -> Double? in
            guard let move = moves.last(where: { $0 <= m }) else { return nil }
            return (m - move) * 1000
        }.sorted()
        let swipeGaps: [String] = zip(ends, begins.dropFirst()).map { (end, begin) in Self.ms((begin - end) * 1000) }
        let stepGaps: [String] = zip(made, made.dropFirst()).map { (a, b) in Self.ms((b - a) * 1000) }
        PlayLog.shared.add("simwalk turn \(name): move to drag event median \(Self.ms(lag.isEmpty ? 0 : lag[lag.count / 2])) ms, longest \(Self.ms(lag.last ?? 0)) ms, "
                           + "swipe gaps \(swipeGaps.joined(separator: " ")), "
                           + "step gaps \(stepGaps.joined(separator: " "))")
        PlayLog.shared.add("simwalk turn \(name): steps \(made.count), clicks \(clicked.count), letters \(letters.joined()), rows moved \(s.top.sel - from), by the finger's times \(rows(made)), "
                           + "by the times they came \(rows(Array(clicked))), gaps over 0.11 s: finger \(zip(made, made.dropFirst()).count { $1 - $0 >= 0.11 }), "
                           + "came \(zip(clicked, clicked.dropFirst()).count { $1 - $0 >= 0.11 })")
        let ok = drawings.faults == 0 && drawings.count > 20 && s.top.sel > from + 25
        step("turn \(name) (\(drawings.faults) drawings with wrong rows)", ok)
        return ok
    }

    /// Looks at the layers after each drawing: Core Animation sends its changes just before the run
    /// loop sleeps (order 2,000,000), and this comes right after that. A row that stayed adds layers at
    /// a height that has its row already; a row that is missing leaves a height with too few.
    @MainActor private final class Drawings {
        private(set) var count = 0, faults = 0, most = 0
        private var observer: CFRunLoopObserver?

        init(rest: [Int: Int]) {
            observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 2_000_001) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let now = SimWalkRun.layers()
                    self.count += 1
                    self.most = max(self.most, SimWalkRun.count(now))
                    guard now != rest else { return }
                    self.faults += 1
                    if self.faults <= 3 {
                        let other = Set(now.keys).union(rest.keys).filter { now[$0] != rest[$0] }.sorted()
                        PlayLog.shared.add("simwalk turn: wrong rows " + other.map { "\($0):\(rest[$0] ?? 0)>\(now[$0] ?? 0)" }.joined(separator: " "))
                    }
                }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }

        func stop() {
            if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
            observer = nil
        }
    }

    /// Runs `step` in each frame's display link callback until it gives false.
    private static func eachFrame(_ step: @escaping () -> Bool) async {
        let target = LinkTarget(step)
        await withCheckedContinuation { done in
            target.done = { done.resume() }
            target.start()
        }
    }

    @MainActor private final class LinkTarget: NSObject {
        let step: () -> Bool
        var done: (() -> Void)?
        private var link: CADisplayLink?
        init(_ step: @escaping () -> Bool) { self.step = step }

        func start() {
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func tick() {
            guard !step() else { return }
            link?.invalidate()
            link = nil
            done?()
            done = nil
        }
    }

    static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    private static func ms(_ value: Double) -> String { String(format: "%.1f", value) }

    private static func wheel(in view: UIView) -> UIView? {
        if String(describing: type(of: view)) == "TouchCatcherView" { return view }
        for sub in view.subviews { if let found = wheel(in: sub) { return found } }
        return nil
    }

    private static func count(_ layers: [Int: Int]) -> Int { layers.values.reduce(0, +) }

    /// The texts in the window's upper half, counted by height (2 points a step). Not the selected
    /// row's bar and the row lines (their heights), and not the scroll bar (narrow).
    private static func layers() -> [Int: Int] {
        guard let window = keyWindow else { return [:] }
        var out: [Int: Int] = [:]
        func visit(_ layer: CALayer) {
            guard !layer.isHidden, layer.opacity > 0.01 else { return }
            if layer.contents != nil {
                let box = layer.convert(layer.bounds, to: window.layer)
                if (8..<32).contains(box.height), box.width > 12, box.midY < window.bounds.height / 2 { out[Int((box.midY / 2).rounded()), default: 0] += 1 }
            }
            layer.sublayers?.forEach(visit)
        }
        visit(window.layer)
        return out
    }
}
#endif
