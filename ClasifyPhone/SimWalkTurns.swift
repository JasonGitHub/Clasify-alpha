#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import UIKit

/// #1510: fast wheel turns in a long Songs list, Dark Mode, filmed. After each step it counts the drawn
/// layers by height on the screen: a row that did not leave adds layers at a place that has a row already.
/// Steps "turn …" fail when a place has more layers than at rest. The stills are "turn-…".
extension SimWalkRun {
    private struct Turn { let name: String, gap: Double, steps: [Int], thumb: Bool }

    func listTurns() async {
        let first = await account(SimWalkLarge())
        SimWalkLibrary.large?.catalog.open()
        // The window is dark, as with the iPhone's Dark Mode: the app sends `.systemLook` itself.
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.overrideUserInterfaceStyle = .dark
        step("turn library", first)
        PlayLog.shared.add("simwalk turn: Reduce Motion \(UIAccessibility.isReduceMotionEnabled ? "ON, the still version" : "off")")
        let on = Array(repeating: 1, count: 24)
        let turns = [
            Turn(name: "slow", gap: 0.12, steps: on, thumb: false),
            Turn(name: "quick", gap: 0.05, steps: on, thumb: false),
            Turn(name: "quicker", gap: 0.03, steps: on, thumb: false),
            Turn(name: "and-back", gap: 0.04, steps: on + [-1, -1, 1, 1], thumb: false),
            Turn(name: "letters", gap: 0.04, steps: on + on, thumb: true),
            Turn(name: "letters-back", gap: 0.04, steps: on + on + (on + on).map { -$0 }, thumb: true),
        ]
        let films = await film("start")
        for turn in turns { await run(turn) }
        if films { _ = await film("stop") }
        step("turn end", await account(nil))
    }

    private func run(_ turn: Turn) async {
        step("turn open \(turn.name)", await open({ $0 == .songs }, { if case .tracks = $0 { true } else { false } }))
        _ = await until(10) { !self.s.top.loading && self.s.rows(for: self.s.top).count >= SimWalkLarge.own.count }
        await wait(2)  // the slide, the shapes and the scroll bar have ended
        let rest = Self.layers()
        PlayLog.shared.add("simwalk turn \(turn.name): at rest \(Self.text(rest))")
        var most: [Int: Int] = [:], faults = 0
        for (i, d) in turn.steps.enumerated() {
            if turn.thumb, s.lettersFollowThumb { send(.wheelThumb(.moved)) }
            send(.wheel(d))
            await wait(turn.gap)
            let now = Self.layers()
            for (y, n) in now { most[y] = max(most[y] ?? 0, n) }
            if now.values.reduce(0, +) > rest.values.reduce(0, +) + 6 {
                faults += 1
                if faults <= 6 { PlayLog.shared.add("simwalk turn \(turn.name): step \(i) sel \(s.top.sel) off \(s.top.off) \(Self.text(now))") }
            }
        }
        PlayLog.shared.add("simwalk turn \(turn.name): sel \(s.top.sel) off \(s.top.off), most \(Self.text(most))")
        await wait(0.1)
        PlayLog.shared.add("simwalk turn \(turn.name): 0.1 s after \(Self.text(Self.layers()))")
        await wait(2)
        let end = Self.layers()
        PlayLog.shared.add("simwalk turn \(turn.name): 2 s after \(Self.text(end))")
        await shot("turn-" + turn.name)
        // The steps with more layers than at rest are in the log; only rows that stay fail the step.
        step("turn \(turn.name) (\(faults) steps with more layers)", end.values.reduce(0, +) <= rest.values.reduce(0, +) + 6)
        _ = await backToMain()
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
