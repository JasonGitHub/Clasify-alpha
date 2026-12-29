#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import SwiftUI
import UIKit

/// CLA-414: rows of the last step stayed over the new ones on a fast turn of the wheel. A made finger
/// (`WalkFinger`) turns the wheel in Songs, through UIKit and the wheel's own drag. After every drawing
/// the check counts the layers of the list: a row that did not leave adds its layers. Steps "turn …" fail
/// when one drawing has more layers than the list at rest. The log line gives the time from the finger's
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
        for (look, style) in [("dark", UIUserInterfaceStyle.dark), ("light", .light)] {
            Self.keyWindow?.overrideUserInterfaceStyle = style  // the app sends `.systemLook` itself
            for (name, degrees, frames, swipes) in [("quick", 18.0, 80, 1), ("swipes", 22, 8, 10)] {
                let opened = await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } })
                step("turn open \(look) \(name)", opened)
                await turn("\(look) \(name)", degrees: degrees, frames: frames, swipes: swipes)
                step("turn back \(look) \(name)", await backToMain())
            }
        }
        Self.keyWindow?.overrideUserInterfaceStyle = .unspecified
        await wait(0.5)
    }

    /// The finger turns the wheel on the screen that shows: `degrees` for each of `frames` moves, then a
    /// lift, `swipes` times. True when no drawing had more layers than the list at rest.
    @discardableResult func turn(_ name: String, degrees: Double, frames: Int, swipes: Int = 1) async -> Bool {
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
        let clicks = SimWalkSound.clickedAt.count, drawings = Drawings(rest: rest)
        for _ in 0..<swipes {
            let finger = WalkFinger(at: point(), in: window)
            await wait(0.03)
            for _ in 0..<frames {
                angle += degrees
                moves.append(ProcessInfo.processInfo.systemUptime)
                finger.move(to: point())
                await wait(1.0 / 60)
            }
            finger.lift()
            missing = finger.missing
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
        PlayLog.shared.add("simwalk turn \(name): sel \(from) to \(s.top.sel), \(drawings.count) drawings, at rest \(rest) layers, most \(drawings.most), "
                           + "move to click \(late.count) times, median \(Self.ms(late.isEmpty ? 0 : late[late.count / 2])) ms, "
                           + "longest \(Self.ms(late.last ?? 0)) ms, missing \(missing)")
        let ok = drawings.faults == 0 && drawings.count > 20 && s.top.sel > from + 5
        step("turn \(name) (\(drawings.faults) drawings with more rows)", ok)
        return ok
    }

    /// Counts the layers after each drawing: Core Animation sends its changes just before the run
    /// loop sleeps (order 2,000,000), and this looks right after that.
    @MainActor private final class Drawings {
        private(set) var count = 0, faults = 0, most = 0
        private var observer: CFRunLoopObserver?

        init(rest: Int) {
            observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 2_000_001) { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let now = SimWalkRun.layers()
                    self.count += 1
                    self.most = max(self.most, now)
                    if now > rest + 1 { self.faults += 1 }  // + 1: the scroll bar
                }
            }
            CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        }

        func stop() {
            if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
            observer = nil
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

    /// The layers that draw something in the window's upper half: the rows' texts, marks and lines.
    private static func layers() -> Int {
        guard let window = keyWindow else { return 0 }
        var n = 0
        func visit(_ layer: CALayer) {
            guard !layer.isHidden, layer.opacity > 0.01 else { return }
            if layer.contents != nil || layer.backgroundColor != nil || (layer.sublayers ?? []).isEmpty {
                let box = layer.convert(layer.bounds, to: window.layer)
                if box.height < 80, box.midY < window.bounds.height / 2 { n += 1 }
            }
            layer.sublayers?.forEach(visit)
        }
        visit(window.layer)
        return n
    }
}
#endif
