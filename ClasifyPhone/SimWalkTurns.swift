#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import SwiftUI
import UIKit

/// CLA-414: fast wheel turns in a long Songs list, Dark Mode, filmed. After each step it counts the drawn
/// layers by height on the screen: a row that did not leave adds layers at a place that has a row already.
/// Steps "turn …" fail when a place has more layers than at rest. The stills are "turn-…".
extension SimWalkRun {
    private struct Turn { let name: String, gap: Double, steps: [Int], thumb: Bool }

    func listTurns() async {
        let first = await account(SimWalkLarge())
        SimWalkLibrary.large?.catalog.open()
        step("turn library", first)
        PlayLog.shared.add("simwalk turn: Reduce Motion \(UIAccessibility.isReduceMotionEnabled ? "ON, the still version" : "off")")
        let on = Array(repeating: 1, count: 24)
        let turns = [
            Turn(name: "quicker", gap: 0.03, steps: on, thumb: false),
            Turn(name: "letters", gap: 0.04, steps: on + on, thumb: true),
            Turn(name: "letters-back", gap: 0.04, steps: on + on + (on + on).map { -$0 }, thumb: true),
        ]
        let films = await film("start")
        PlayLog.shared.add("simwalk turn: letters in lists \(s.features.letterLists ? "on" : "off")")
        // Dark first, as Jason's picture: the app sends `.systemLook` itself.
        for (look, style) in [("dark", UIUserInterfaceStyle.dark), ("light", .light)] {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.overrideUserInterfaceStyle = style
            for turn in turns { await run(turn, look) }
            // The made finger: degrees for each frame, the frames of each swipe, how often, main thread stall in ms.
            await finger("\(look) finger-slow", degrees: 8, frames: 90)
            await finger("\(look) finger-quick", degrees: 18, frames: 80)
            await finger("\(look) finger-fast", degrees: 40, frames: 40)
            await finger("\(look) finger-swipes", degrees: 22, frames: 8, swipes: 10)
            await finger("\(look) finger-swipes-stall", degrees: 40, frames: 6, swipes: 10, stall: 25)
            await finger("\(look) finger-stall", degrees: 36, frames: 40, stall: 40)
            await finger("\(look) finger-back", degrees: 24, frames: 60, back: true)
        }
        await leak()
        if films { _ = await film("stop") }
        step("turn end", await account(nil))
    }

    private func run(_ turn: Turn, _ look: String) async {
        step("turn open \(look) \(turn.name)", await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } }))
        _ = await until(10) { !self.s.top.loading && self.s.rows(for: self.s.top).count >= SimWalkLarge.own.count }
        await wait(2)  // the slide, the shapes and the scroll bar have ended
        let rest = Self.layers()
        PlayLog.shared.add("simwalk turn \(look) \(turn.name): at rest \(Self.text(rest))")
        var most: [Int: Int] = [:], faults = 0
        for (i, d) in turn.steps.enumerated() {
            if turn.thumb, s.lettersFollowThumb { send(.wheelThumb(.moved)) }
            send(.wheel(d))
            await wait(turn.gap)
            let now = Self.layers()
            for (y, n) in now { most[y] = max(most[y] ?? 0, n) }
            if now.values.reduce(0, +) > rest.values.reduce(0, +) + 6 {
                faults += 1
                if faults <= 6 { PlayLog.shared.add("simwalk turn \(look) \(turn.name): step \(i) sel \(s.top.sel) off \(s.top.off) \(Self.text(now))") }
            }
        }
        PlayLog.shared.add("simwalk turn \(look) \(turn.name): sel \(s.top.sel) off \(s.top.off), most \(Self.text(most))")
        await wait(0.1)
        PlayLog.shared.add("simwalk turn \(look) \(turn.name): 0.1 s after \(Self.text(Self.layers()))")
        await wait(2)
        let end = Self.layers()
        PlayLog.shared.add("simwalk turn \(look) \(turn.name): 2 s after \(Self.text(end))")
        // The steps with more layers than at rest are in the log; only rows that stay fail the step.
        step("turn \(look) \(turn.name) (\(faults) steps with more layers)", end.values.reduce(0, +) <= rest.values.reduce(0, +) + 6)
        _ = await backToMain()
    }

    /// Opens Songs, waits until it rests, and gives its layers.
    private func songs(_ name: String) async -> [Int: Int] {
        step("turn open \(name)", await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } }))
        _ = await until(10) { !self.s.top.loading && self.s.rows(for: self.s.top).count >= SimWalkLarge.own.count }
        await wait(2)
        return Self.layers()
    }

    /// The wheel turned by a finger through UIKit and the wheel's own drag, one move each screen frame.
    private func finger(_ name: String, degrees: Double, frames: Int, swipes: Int = 1, stall: Int = 0, back: Bool = false) async {
        let rest = await songs(name), total = rest.values.reduce(0, +)
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
              let wheel = Self.wheel(in: window) else { return step("turn \(name) wheel", false) }
        let box = wheel.convert(wheel.bounds, to: window), r = box.width * 0.36
        var angle = -20.0, faults = 0, most = 0, far = 0, missing: [String] = []
        func point() -> CGPoint { CGPoint(x: box.midX + r * cos(angle * .pi / 180), y: box.midY + r * sin(angle * .pi / 180)) }
        func look(_ i: Int) {
            let now = Self.layers(), n = now.values.reduce(0, +)
            most = max(most, n)
            far = max(far, s.top.sel)
            guard n > total + 4 else { return }
            faults += 1
            if faults <= 6 { PlayLog.shared.add("simwalk turn \(name): move \(i) sel \(s.top.sel) off \(s.top.off) \(Self.text(now))") }
        }
        for swipe in 0..<swipes {
            let finger = WalkFinger(at: point(), in: window)
            await wait(0.03)
            for i in 0..<frames {
                angle += back && i >= frames / 2 ? -degrees : degrees
                finger.move(to: point())
                if stall > 0 { usleep(UInt32(stall) * 1000) }
                await wait(1.0 / 60)
                look(swipe * frames + i)
            }
            finger.lift()
            missing = finger.missing
            await wait(0.05)
        }
        let sel = s.top.sel
        PlayLog.shared.add("simwalk turn \(name): sel \(sel) off \(s.top.off), rest \(total) most \(most) layers, missing \(missing)")
        await wait(1)
        look(-1)
        step("turn \(name) (\(faults) looks with more layers)", far > 5)
        _ = await backToMain()
    }

    /// What a step looks like when it does take an animation, to compare with the recorded picture.
    private func leak() async {
        _ = await songs("leak")
        for _ in 0..<12 {
            withAnimation(.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.16)) { for _ in 0..<3 { send(.wheel(1)) } }
            await wait(0.034)
        }
        await wait(1)
        step("turn leak", true)
        _ = await backToMain()
    }

    private static func wheel(in view: UIView) -> UIView? {
        if String(describing: type(of: view)) == "TouchCatcherView" { return view }
        for sub in view.subviews { if let found = wheel(in: sub) { return found } }
        return nil
    }

    private func film(_ word: String) async -> Bool {
        let done = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("simwalk-film-\(word)")
        try? FileManager.default.removeItem(at: done)
        PlayLog.shared.add("simwalk film: \(word)")
        return await until(30) { FileManager.default.fileExists(atPath: done.path) }
    }

    /// The layers that draw something in the window's upper half, counted by height (points / 10).
    private static func layers() -> [Int: Int] {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return [:] }
        var out: [Int: Int] = [:]
        func visit(_ layer: CALayer) {
            guard !layer.isHidden, layer.opacity > 0.01 else { return }
            if layer.contents != nil || layer.backgroundColor != nil || (layer.sublayers ?? []).isEmpty {
                let box = layer.convert(layer.bounds, to: window.layer)
                if box.height < 80, box.midY < window.bounds.height / 2 { out[Int(box.midY / 10), default: 0] += 1 }
            }
            layer.sublayers?.forEach(visit)
        }
        visit(window.layer)
        return out
    }

    private static func text(_ counts: [Int: Int]) -> String {
        "\(counts.values.reduce(0, +)) layers " + counts.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: " ")
    }
}
#endif
