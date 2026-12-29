#if SIM_WALK || (DEBUG && targetEnvironment(simulator))
import ClasifyCore
import ClasifySkins
import SwiftUI
import UIKit

/// CLA-414: fast wheel turns in a long Songs list, Dark Mode, filmed. After each step it counts the drawn
/// layers by height on the screen: a row that did not leave adds layers at a place that has a row already.
/// Steps "turn …" fail when a place has more layers than at rest. The stills are "turn-…".
extension SimWalkRun {
    func listTurns() async {
        let first = await account(SimWalkLarge())
        SimWalkLibrary.large?.catalog.open()
        step("turn library", first)
        PlayLog.shared.add("simwalk turn: Reduce Motion \(UIAccessibility.isReduceMotionEnabled ? "ON, the still version" : "off")")
        let films = await film("start")
        PlayLog.shared.add("simwalk turn: letters in lists \(s.features.letterLists ? "on" : "off")")
        // One arm of the drag at a time (`WheelArm`), the same two turns in each, in Dark.
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.overrideUserInterfaceStyle = .dark
        for arm in WheelArm.allCases {
            WheelArm.now = arm
            await finger("\(arm.rawValue) quick", degrees: 18, frames: 80)
            await finger("\(arm.rawValue) swipes", degrees: 22, frames: 8, swipes: 10)
        }
        WheelArm.now = .built
        if films { _ = await film("stop") }
        step("turn end", await account(nil))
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
